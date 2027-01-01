import SwiftUI
import AVFoundation
import ServiceManagement

struct Profile: Identifiable {
    var id: String { name }
    let name: String, preamp: Double, bands: [EQBand]

    /// Parses AutoEQ / Equalizer APO "ParametricEQ.txt" files.
    init?(name: String, text: String) {
        var pre = 0.0, out: [EQBand] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let w = line.split(separator: " ").map(String.init)
            func after(_ k: String) -> Double? { w.firstIndex(of: k).flatMap { $0 + 1 < w.count ? Double(w[$0 + 1]) : nil } }
            if line.hasPrefix("Preamp:") { pre = after("Preamp:") ?? 0; continue }
            guard line.hasPrefix("Filter"), w.contains("ON"), let f = after("Fc"), let g = after("Gain") else { continue }
            let type: Int32
            if w.contains("PK") { type = 0 } else if w.contains("LSC") || w.contains("LS") { type = 1 }
            else if w.contains("HSC") || w.contains("HS") { type = 2 } else { continue }
            guard f > 0, f < 24000, abs(g) <= 30 else { continue }
            out.append(EQBand(type: type, freq: f, gain: g, q: after("Q") ?? 0.707))
        }
        guard !out.isEmpty else { return nil }
        self.name = name; preamp = min(pre, 0); bands = out
    }
}

/// Live levels, with held peaks and latched clip lights, indexed by router source (0-25).
final class Meters: ObservableObject {
    @Published var now = [Float](repeating: 0, count: 26)
    @Published var peak = [Float](repeating: 0, count: 26)
    func level(_ s: Int) -> Float { s < 0 ? 0 : now[s] }
    func feed(input: [Float], mix: [Float], daw: [Float]) {
        let v = daw + input + mix
        now = zip(now, v).map { max($1, $0 * 0.85) }
        let p = zip(peak, v).map { max($0, $1) }
        if p != peak { peak = p }
    }
    func reset(_ s: [Int]) { for i in s where i >= 0 { peak[i] = 0 } }
    func resetAll() { peak = [Float](repeating: 0, count: 26) }
}

final class Model: ObservableObject {
    static let shared = Model()
    static let preview = CommandLine.arguments.contains("--snapshot")   // draws the window without touching the Scarlett
    @Published var s = Settings()
    @Published var selected = 0           // mix being edited
    @Published var pfl: Int?              // strip being auditioned
    @Published var listen: Int?           // mix being auditioned while its button is held
    @Published var connected = false
    @Published var locked = true
    @Published var rate = 0.0
    @Published var message: String?
    @Published var profiles: [Profile] = []
    @Published var presets: [String] = []
    @Published var engineError: String?
    @Published var live: Set<Int> = []    // input channels playing through plug-ins right now
    let meters = Meters()
    @Published var panel: Int?            // input whose plug-in panel is open
    let plugins = PluginHost()

    private struct Key: Hashable { let unit: Int, value: Int }
    private let usb = DispatchQueue(label: "scarlett.usb")
    private let lock = NSLock()
    private var pending: [Key: Int] = [:]
    private var sent: [Key: Int] = [:]    // what the Scarlett was last told; it can't report this itself
    private var timer: Timer?, tick = 0
    private var lastFrames: UInt64 = 0, stalls = 0
    private var undoStack: [Settings] = [], redoStack: [Settings] = [], saved = Settings()
    private let dir: URL = {
        let fm = FileManager.default, base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let new = base.appendingPathComponent("cat-control"), old = base.appendingPathComponent("Scarlett Control")   // the name before 4.3
        if !fm.fileExists(atPath: new.path) && fm.fileExists(atPath: old.path) {
            if Model.preview { return old }
            do { try fm.moveItem(at: old, to: new) } catch { return old }
        }
        return new
    }()
    private var file: URL { dir.appendingPathComponent("settings.json") }
    private var defaultsFile: URL { dir.appendingPathComponent("my-defaults.json") }
    private var presetDir: URL { dir.appendingPathComponent("Presets") }

    private func read(_ u: URL) -> Settings? { (try? Data(contentsOf: u)).flatMap(Settings.load) }
    @discardableResult private func write(_ v: Settings, _ u: URL) -> Bool {
        guard !Self.preview else { return false }
        var v = v
        for c in 0..<4 { for i in v.inserts[c].indices { let id = v.inserts[c][i].id; v.inserts[c][i].state = plugins.hosted[id]?.state() ?? plugins.states[id] } }
        guard let d = try? JSONEncoder().encode(v) else { return false }
        return (try? d.write(to: u, options: .atomic)) != nil
    }

    private init() {
        for d in ["Profiles", "Presets"] { try? FileManager.default.createDirectory(at: dir.appendingPathComponent(d), withIntermediateDirectories: true) }
        if let v = read(file) { s = unpack(v); if read(defaultsFile) == nil { write(v, defaultsFile) } }
        saved = s
        loadProfiles(); applyProfile(); loadPresets()
        if Self.preview { connected = true; rate = 48000; return }
        rate = dev_rate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 15, repeats: true) { [weak self] _ in self?.poll() }
        RunLoop.main.add(timer!, forMode: .common)
        plugins.onWindowClose = { [weak self] in self.map { $0.write($0.s, $0.file) } }
        plugins.start()
        if s.synced && s.eqOn { askThenStart() }
        DispatchQueue.main.async { self.syncPlugins() }
    }
    /// Moves plug-in settings out of a loaded file and into the plug-ins.
    private func unpack(_ v: Settings) -> Settings {
        var v = v
        for c in 0..<4 { for i in v.inserts[c].indices {
            let id = v.inserts[c][i].id
            if let d = v.inserts[c][i].state { plugins.states[id] = d; plugins.hosted[id]?.setState(d) }
            v.inserts[c][i].state = nil
        } }
        return v
    }

    // MARK: Talking to the hardware

    /// The EQ output only plays the EQ return while the EQ is really running, so a failure is never silent.
    private var eqLive: Bool { s.eqOn && eng_running() }
    var needEngine: Bool { s.eqOn || !runnable.isEmpty }
    /// Router source for a strip: its input, or the processed return while its plug-ins are running.
    func stripSource(_ i: Int) -> Int { live.contains(i) ? 4 + i : Settings.stripSource[i] }
    /// Router sources to meter for a strip: two when it carries stereo.
    func stripSources(_ i: Int) -> [Int] {
        s.links[i / 2] ? [stripSource(i), stripSource(i + 1)] : i < 4 && s.wide(i) && live.contains(i) ? [4 + i, Settings.wideReturn[i]] : [stripSource(i)]
    }
    /// Runs on the main thread once everything pushed so far has reached the Scarlett.
    func afterSend(_ f: @escaping () -> Void) { usb.async { DispatchQueue.main.async(execute: f) } }

    /// What an output should play before EQ, including PFL and Listen.
    private func program(_ o: Int, _ plug: Set<Int>) -> Int {
        var src = s.route[o]
        if o / 2 == s.pflPair {
            if let m = listen { src = 18 + (s.stereo[m / 2] ? m / 2 * 2 + o % 2 : m) }
            else if let p = pfl { let i = s.links[p / 2] ? p / 2 * 2 + o % 2 : p; src = !plug.contains(i) ? Settings.stripSource[i] : s.wide(i) && o % 2 == 1 ? Settings.wideReturn[i] : 4 + i }
        }
        return s.eqOn && (src == Settings.eqReturn || src == Settings.eqReturn + 1) ? -1 : src
    }

    private func desired(eq: Bool, loop: Bool, plug: Set<Int>) -> [Key: Int] {
        var h: [Key: Int] = [:]
        func db(_ v: Double?) -> Int { guard let v, v > -100 else { return -128 * 256 }; return Int(v.rounded()) * 256 }
        for i in 0..<2 {
            h[Key(unit: 0x01, value: 0x0901 + i)] = s.hiZ[i] ? 1 : 0
            h[Key(unit: 0x01, value: 0x0b01 + i)] = s.pad[i] ? 1 : 0
            h[Key(unit: 0x01, value: 0x0803 + i)] = s.hiGain[i] ? 1 : 0
        }
        h[Key(unit: 0x0a, value: 0x0200)] = 0; h[Key(unit: 0x0a, value: 0x0100)] = 0
        for o in 0..<6 {
            let v = s.volume(o)
            h[Key(unit: 0x0a, value: 0x0201 + o)] = db(v)
            h[Key(unit: 0x0a, value: 0x0101 + o)] = v == nil ? 1 : 0
            h[Key(unit: 0x33, value: o)] = eq && o / 2 == s.eqTarget ? Settings.eqReturn + o % 2 : program(o, plug)
            h[Key(unit: 0x34, value: o)] = loop && o >= 4 ? program(s.eqTarget * 2 + o - 4, plug) : o < 4 && s.plugged(o / 2) ? 12 + o : s.capture[o]
        }
        h[Key(unit: 0x28, value: 0x0100)] = s.clock
        for i in 0..<18 {
            h[Key(unit: 0x32, value: 0x0600 + i)] = plug.contains(i) ? 4 + i : Settings.stripSource[i]
            for b in 0..<8 { h[Key(unit: 0x3c, value: (i << 3) + b)] = db(s.gain(bus: b, strip: i, live: plug)) }
        }
        return h
    }
    /// Sends whatever differs from what the Scarlett was last told.
    func push() {
        push(desired(eq: eqLive, loop: s.eqOn, plug: eng_running() ? live : []))
        if s.synced && !Self.preview && eng_running() {
            Guardian.update(desired(eq: false, loop: false, plug: []).filter { [0x32, 0x33].contains($0.key.unit) }
                .map { "\($0.key.unit),\($0.key.value),\($0.value)" }.sorted().joined(separator: ";"))
        }
    }
    private func push(_ want: [Key: Int]) {
        guard s.synced, !Self.preview else { return }
        lock.lock()
        for (k, v) in want where sent[k] != v { pending[k] = v; sent[k] = v }
        lock.unlock()
        usb.async { [weak self] in self?.drain() }
    }
    private func drain() {
        lock.lock(); let batch = pending; pending = [:]; lock.unlock()
        for (k, v) in batch.sorted(by: { ($0.key.unit, $0.key.value) < ($1.key.unit, $1.key.value) }) {
            let ok = k.unit == 0x28 ? scar_set8(Int32(k.unit), Int32(k.value), Int32(v)) : scar_set16(Int32(k.unit), Int32(k.value), Int32(v))
            if !ok { lock.lock(); sent[k] = nil; lock.unlock() }
        }
    }
    func resend() { lock.lock(); sent = [:]; lock.unlock(); push() }

    // MARK: Editing

    /// Applies a finished change: sends it, saves it and makes it undoable.
    func commit() {
        push()
        if s != saved {
            undoStack.append(saved); if undoStack.count > 100 { undoStack.removeFirst() }
            redoStack = []; saved = s
        }
        write(s, file)
    }
    func edit(_ f: (inout Settings) -> Void) { f(&s); commit() }
    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    func undo() { if let v = undoStack.popLast() { redoStack.append(s); adopt(v) } }
    func redo() { if let v = redoStack.popLast() { undoStack.append(s); adopt(v) } }
    private func adopt(_ v: Settings) {
        let eq = s.eqOn
        s = v; s.synced = true; saved = s
        selected = s.mixIndex(selected); pfl = nil
        applyProfile()
        if s.eqOn != eq { switchEQ() } else { push() }
        syncPlugins()
        write(s, file)
    }
    func takeControl() { s.synced = true; resend(); commit(); syncPlugins() }

    func setStrip<T>(_ i: Int, _ k: WritableKeyPath<Strip, T>, _ v: T) {
        s.mixes[selected].strips[i][keyPath: k] = v
        if s.links[i / 2] { s.mixes[selected].strips[i ^ 1][keyPath: k] = v }
        push()
    }
    /// Linking takes the left channel's settings. Unlinking pans hard left/right, so nothing changes by ear.
    func setLink(_ p: Int, _ on: Bool) {
        plugins.remember()
        edit { s in
            let a = p * 2, b = a + 1
            for m in 0..<8 {
                if on { s.mixes[m].strips[a].pan = 0; s.mixes[m].strips[b] = s.mixes[m].strips[a] }
                else { s.mixes[m].strips[a].pan = -1; s.mixes[m].strips[b].pan = 1 }
            }
            s.links[p] = on
            if p < 2 && !s.inserts.allSatisfy(\.isEmpty) {   // the plug-ins stay on the first input, with stereo output
                if on && s.inserts[a].isEmpty { s.inserts[a] = s.inserts[b] }
                s.inserts[b] = []; s.monoOut[a] = false; s.monoOut[b] = false
                if !on && s.wide(a) { s.centre(a) }
            }
        }
        if p < 2 { syncPlugins() }
        if let q = pfl, q / 2 == p { pfl = nil; push() }
    }
    enum PluginMode: String, CaseIterable { case stereo = "Stereo input", wide = "Mono input, stereo output", mono = "Mono" }
    func pluginMode(_ ch: Int) -> PluginMode { s.links[ch / 2] ? .stereo : s.monoOut[ch] ? .mono : .wide }
    func setPluginMode(_ ch: Int, _ v: PluginMode) {
        guard v != pluginMode(ch) else { return }
        if v == .stereo { setLink(ch / 2, true); panel = ch / 2 * 2; return }
        if s.links[ch / 2] { setLink(ch / 2, false); panel = ch }
        changePlugins { $0.monoOut[ch] = v == .mono; $0.centre(ch) }
    }
    func setStereo(_ m: Int, _ on: Bool) {
        let e = m / 2 * 2
        edit { s in
            if !on { let n = s.mixes[e].name; s.mixes[e + 1] = s.mixes[e]; if !n.isEmpty { s.mixes[e].name = n + " L"; s.mixes[e + 1].name = n + " R" } }
            else if s.mixes[e].name.hasSuffix(" L") { s.mixes[e].name.removeLast(2) }
            s.stereo[m / 2] = on
        }
        selected = s.mixIndex(selected)
    }
    /// Copies faders, pans, mutes and solos; the destination keeps its name.
    func copyMix(to m: Int) { edit { s in let n = s.mixes[m].name; s.mixes[m] = s.mixes[selected]; s.mixes[m].name = n } }
    func togglePFL(_ i: Int) { pfl = pfl == i ? nil : i; push() }
    func setListen(_ m: Int?) { if listen != m { listen = m; push() } }

    /// Outputs a mix currently feeds, and switching them. Stereo mixes go to pairs, mono mixes to single outputs.
    func feeds(_ m: Int, _ o: Int) -> Bool { s.stereo[m / 2] ? s.route[o] == 18 + m && s.route[o + 1] == 19 + m : s.route[o] == 18 + m }
    func setFeed(_ m: Int, _ o: Int, _ on: Bool) {
        edit { s in s.route[o] = on ? 18 + m : -1; if s.stereo[m / 2] { s.route[o + 1] = on ? 19 + m : -1 } }
    }
    enum RoutingPreset: String, CaseIterable { case clear = "Clear", daw = "DAW Tracking", zero = "Zero Latency Tracking", mixing = "Mixing" }
    func apply(_ p: RoutingPreset) {
        edit { s in
            switch p {
            case .clear: s.route = Array(repeating: -1, count: 6)
            case .daw: s.route = [0, 1, 0, 1, 0, 1]
            case .zero: s.route = [18, 19, 18, 19, 18, 19]
            case .mixing: s.route = [0, 1, 2, 3, 4, 5]
            }
        }
    }
    enum MonitorPreset: String, CaseIterable { case off = "Off", mono = "Mono (Output 3 only)", stereo = "Stereo (Outputs 1/2 only)", all = "All outputs on" }
    func apply(_ p: MonitorPreset) {
        edit { s in
            let c = OutState.controlled, m = OutState.muted
            switch p {
            case .off: s.out = [m, m, m, m]
            case .mono: s.out = [m, m, c, m]; s.mon.mono = true
            case .stereo: s.out = [c, c, m, m]; s.mon.mono = false
            case .all: s.out = [c, c, c, c]; s.mon.mono = false
            }
        }
    }

    // MARK: Presets

    func loadPresets() {
        presets = ((try? FileManager.default.contentsOfDirectory(at: presetDir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" }.map { $0.deletingPathExtension().lastPathComponent }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
    private func presetURL(_ n: String) -> URL { presetDir.appendingPathComponent(n.replacingOccurrences(of: "/", with: "-") + ".json") }
    func savePreset(_ n: String) {
        let n = n.trimmingCharacters(in: CharacterSet(charactersIn: ". ")); guard !n.isEmpty else { return }
        if !write(s, presetURL(n)) { message = "Couldn't save that preset." }
        loadPresets()
    }
    func openPreset(_ u: URL) {
        guard var v = read(u) else { message = "That file isn't a Cat Control preset."; return }
        undoStack.append(saved); redoStack = []
        if v.insertStore == nil { v.inserts = s.inserts }   // saved before plug-ins existed: keep the current ones
        adopt(unpack(v))
    }
    func openPreset(named n: String) { openPreset(presetURL(n)) }
    func trashPreset(_ n: String) { try? FileManager.default.trashItem(at: presetURL(n), resultingItemURL: nil); loadPresets() }
    func importPreset() {
        let p = NSOpenPanel(); p.allowedContentTypes = [.json]
        if p.runModal() == .OK, let u = p.url { openPreset(u) }
    }
    func exportPreset() {
        let p = NSSavePanel(); p.allowedContentTypes = [.json]; p.nameFieldStringValue = "Scarlett preset.json"
        if p.runModal() == .OK, let u = p.url, !write(s, u) { message = "Couldn't save the file." }
    }
    func saveDefaults() { write(s, defaultsFile) }
    func restoreDefaults() { openPreset(defaultsFile) }

    /// Stores the settings inside the Scarlett, without the EQ routing, which needs this app.
    func saveToHardware() {
        push(desired(eq: false, loop: false, plug: []))
        usb.async { [self] in
            drain(); usleep(100_000)
            let ok = scar_save()
            usleep(300_000)
            DispatchQueue.main.async {
                self.push()
                self.message = ok ? "Sent. The Scarlett should now start up with these settings." : "The Scarlett refused the save."
            }
        }
    }
    func setRate(_ r: Double) { if !dev_set_rate(r) { message = "The sample rate didn't change. Quit other audio apps and try again." } }

    // MARK: Headphone EQ

    var profile: Profile? { profiles.first { $0.name == s.profile } ?? profiles.first }

    func loadProfiles() {
        if Self.preview {   // screenshots never show a real profile
            profiles = [Profile(name: "Example headphones", text: "Preamp: -3 dB\nFilter 1: ON PK Fc 200 Hz Gain -3 dB Q 1\nFilter 2: ON PK Fc 3000 Hz Gain 3 dB Q 1")!]
            return
        }
        var found: [String: Profile] = [:]
        for d in [Bundle.main.resourceURL, dir.appendingPathComponent("Profiles")].compactMap({ $0 }) {
            for f in (try? FileManager.default.contentsOfDirectory(at: d, includingPropertiesForKeys: nil)) ?? [] where f.pathExtension == "txt" {
                let n = f.deletingPathExtension().lastPathComponent
                if let t = try? String(contentsOf: f, encoding: .utf8), let p = Profile(name: n, text: t) { found[n] = p }
            }
        }
        profiles = found.values.sorted { $0.name < $1.name }
    }
    func importProfile() {
        let p = NSOpenPanel(); p.allowedContentTypes = [.plainText]
        p.message = "Choose an AutoEQ ParametricEQ .txt file"
        guard p.runModal() == .OK, let u = p.url else { return }
        let n = u.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: " ParametricEq", with: "", options: .caseInsensitive)
        guard let t = try? String(contentsOf: u, encoding: .utf8), Profile(name: n, text: t) != nil else {
            message = "That file has no EQ filters I can read."; return
        }
        try? t.write(to: dir.appendingPathComponent("Profiles/\(n).txt"), atomically: true, encoding: .utf8)
        loadProfiles(); s.profile = n; applyProfile(); commit()
    }
    func applyProfile() {
        guard let p = profile else { return }
        eng_set_eq(p.preamp, p.bands, Int32(p.bands.count)); eng_set_bypass(comparing)
    }
    /// Held down to hear the headphones without the EQ. Never saved.
    @Published var comparing = false { didSet { eng_set_bypass(comparing) } }
    func setEQ(_ on: Bool) { comparing = false; s.eqOn = on; switchEQ(); commit() }
    private func switchEQ() {
        if s.eqOn {
            if eng_running() { eng_set_eq_on(true); push() } else { askThenStart() }
            return
        }
        push(); engineError = nil
        afterSend { if !self.s.eqOn { eng_set_eq_on(false); if !self.needEngine { eng_stop() } } }   // once the outputs have been switched away
    }
    /// The EQ and plug-ins listen to the Scarlett's loopback, which macOS treats as a microphone.
    func askThenStart() {
        AVCaptureDevice.requestAccess(for: .audio) { ok in
            DispatchQueue.main.async { [self] in
                guard ok else {
                    s.eqOn = false; commit()
                    engineError = "The EQ and plug-ins need permission: System Settings › Privacy & Security › Microphone › Cat Control."
                    return
                }
                startEngine()
            }
        }
    }
    func startEngine() {
        guard needEngine else { return }
        push(desired(eq: false, loop: s.eqOn, plug: []))
        let r = dev_rate()
        if r > 0 && r != plugins.rate { eng_stop(); plugins.prepareAll(r) }
        eng_set_eq_on(s.eqOn); eng_set_buffer(Int32(s.buffer)); publishChains()
        let e = eng_start(); live = e == 0 ? runnable : []; lastFrames = 0; stalls = 0
        engineError = e == 0 ? nil : e == -1 ? "Scarlett not found in macOS audio." : e == -3 ? "The EQ and plug-ins work at 44.1 and 48 kHz. You're hearing the direct signal."
            : "macOS wouldn't start the audio engine (error \(e)). You're hearing the direct signal."
        push()
    }
    /// Leaves every output playing its source directly when the app closes.
    func shutdown() {
        pfl = nil; listen = nil
        push(desired(eq: false, loop: false, plug: []))
        usb.sync { drain() }
        eng_stop(); write(s, file); plugins.finish(); Guardian.bye()
    }

    // MARK: Polling

    private func poll() {
        tick += 1
        let slow = tick % 15 == 0
        usb.async { [self] in
            if !connected && !slow { return }
            var a = [Float](repeating: 0, count: 6), m = [Float](repeating: 0, count: 8), p = [Float](repeating: 0, count: 12)
            let ok = scar_open() && scar_meters(&a, &m, &p)
            if !ok { scar_close() }
            let lk = ok && slow ? scar_sync() : -1
            DispatchQueue.main.async { [self] in
                if ok != connected { connected = ok; if ok { resend() } }
                if lk >= 0 && locked != (lk == 1) { locked = lk == 1 }
                meters.feed(input: a, mix: m, daw: p)
            }
        }
        guard slow else { return }
        let r = dev_rate(); if r != rate { rate = r }
        let d = Int(eng_dropouts()); if d != plugins.drops { plugins.drops = d }
        if tick % 450 == 0 && plugins.anyWindow { write(s, file) }   // keep knob changes made in open plug-in windows
        if needEngine && connected && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized {
            var f: UInt64 = 0, i: Float = 0, o: Float = 0, er = 0.0, b: Int32 = 0
            eng_status(&f, &i, &o, &er, &b)
            stalls = f == lastFrames ? stalls + 1 : 0   // restart after sleep, unplug or a sample-rate change
            lastFrames = f
            if !eng_running() || stalls >= 2 || !eng_device_ok() { startEngine() }
        }
    }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            UserDefaults.standard.set(!newValue, forKey: "loginOff")
            do { if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
            catch { message = "Couldn't change the login setting: \(error.localizedDescription)" }
        }
    }
}
