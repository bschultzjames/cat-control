import SwiftUI
import AVFoundation

struct PluginInfo: Identifiable { let type: UInt32, sub: UInt32, man: UInt32, name: String, maker: String; var id: String { "\(type)-\(sub)-\(man)" } }

/// Loaded plug-ins and their windows. Main thread only.
final class PluginHost: NSObject, ObservableObject, NSWindowDelegate {
    @Published var available: [(maker: String, items: [PluginInfo])] = []
    @Published var problem: [UUID: String] = [:]
    @Published var loading: UUID?
    @Published var drops = 0
    var hosted: [UUID: Plugin] = [:]
    var states: [UUID: Data] = [:]
    var rate = 48000.0
    var onWindowClose: () -> Void = {}
    private var windows: [UUID: NSWindow] = [:], controllers: [UUID: NSViewController] = [:]
    private let ud = UserDefaults.standard

    // A plug-in that takes the app down while opening is skipped from then on, until the user retries it.
    private var risky: [String] {
        get { ud.stringArray(forKey: "openingPlugins") ?? [] }
        set { ud.set(newValue, forKey: "openingPlugins"); CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication) }
    }
    var blocked: Set<String> {
        get { Set(ud.stringArray(forKey: "blockedPlugins") ?? []) }
        set { ud.set(Array(newValue), forKey: "blockedPlugins") }
    }
    func start() {
        if !risky.isEmpty { blocked.formUnion(risky); risky = [] }
        DispatchQueue.global(qos: .utility).async {
            var by: [String: [PluginInfo]] = [:]
            for c in AVAudioUnitComponentManager.shared().components(passingTest: { c, _ in
                [kAudioUnitType_Effect, kAudioUnitType_MusicEffect].contains(c.audioComponentDescription.componentType) }) {
                guard c.availableArchitectures.contains(where: { $0.intValue == NSBundleExecutableArchitectureARM64 }) else { continue }  // Intel-only ones are too slow to play through
                let d = c.audioComponentDescription
                by[c.manufacturerName, default: []].append(PluginInfo(type: d.componentType, sub: d.componentSubType, man: d.componentManufacturer, name: c.name, maker: c.manufacturerName))
            }
            let l = by.map { (maker: $0.key, items: $0.value.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) }
                .sorted { $0.maker.localizedStandardCompare($1.maker) == .orderedAscending }
            DispatchQueue.main.async { self.available = l }
        }
    }
    func guarded(_ key: String) {
        risky.append(key)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { if let i = self.risky.firstIndex(of: key) { self.risky.remove(at: i) } }
    }
    func finish() { risky = [] }

    func load(_ i: Insert, done: @escaping () -> Void) {
        if blocked.contains(i.key) { problem[i.id] = "Skipped: the app closed while opening it"; done(); return }
        loading = i.id; guarded(i.key)
        Plugin.loadType(i.type, subtype: i.sub, manufacturer: i.man) { p, err in
            self.loading = nil
            if let p {
                if p.prepare(atRate: self.rate) { if let d = self.states[i.id] { p.setState(d) }; self.hosted[i.id] = p }
                else { p.close(); self.problem[i.id] = "Doesn't accept a mono or stereo input" }
            } else { self.problem[i.id] = "Plug-in \(err ?? "couldn't open")" }
            done()
        }
    }
    func prepareAll(_ r: Double) {
        rate = r
        for (id, p) in hosted where !p.prepare(atRate: r) { retire(id); problem[id] = "Doesn't work at this sample rate" }
    }
    func remember() { for (id, p) in hosted { if let d = p.state() { states[id] = d } } }
    func retire(_ id: UUID) {
        guard let p = hosted[id] else { return }
        if let d = p.state() { states[id] = d }
        closeWindow(id); p.close(); hosted[id] = nil
    }

    func show(_ i: Insert, on channel: String) {
        if let w = windows[i.id] { w.makeKeyAndOrderFront(nil); return }
        guard let p = hosted[i.id] else { return }
        guarded(i.key)
        p.makeView { v, vc in
            guard self.hosted[i.id] === p, self.windows[i.id] == nil else { return }
            if v.frame.width < 50 || v.frame.height < 50 {
                let f = vc?.preferredContentSize ?? v.fittingSize
                v.setFrameSize(f.width >= 50 && f.height >= 50 ? f : NSSize(width: 640, height: 420))
            }
            let box = NSView(frame: NSRect(origin: .zero, size: v.frame.size))
            v.setFrameOrigin(.zero); box.addSubview(v)
            let w = NSWindow(contentRect: box.frame, styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
            w.title = "\(i.name) on \(channel)"; w.isReleasedWhenClosed = false; w.contentView = box; w.delegate = self
            v.postsFrameChangedNotifications = true
            NotificationCenter.default.addObserver(self, selector: #selector(self.resized(_:)), name: NSView.frameDidChangeNotification, object: v)
            self.windows[i.id] = w; self.controllers[i.id] = vc
            w.center(); w.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        }
    }
    @objc private func resized(_ n: Notification) {
        guard let v = n.object as? NSView, let w = v.window, w.contentView?.frame.size != v.frame.size, v.frame.width > 50 else { return }
        w.setContentSize(v.frame.size)
    }
    var anyWindow: Bool { !windows.isEmpty }
    private func closeWindow(_ id: UUID) { windows[id]?.close() }
    func windowWillClose(_ n: Notification) {
        guard let w = n.object as? NSWindow, let id = windows.first(where: { $0.value === w })?.key else { return }
        w.contentView?.subviews.forEach { NotificationCenter.default.removeObserver(self, name: NSView.frameDidChangeNotification, object: $0); $0.removeFromSuperview() }
        windows[id] = nil; controllers[id] = nil
        onWindowClose()
    }
}

/// A helper process that puts the inputs and headphones back on their direct paths if the app dies without cleaning up.
enum Guardian {
    private static var pipe: Pipe?, last = ""
    static func update(_ lines: String) {
        guard lines != last else { return }
        if pipe == nil {
            signal(SIGPIPE, SIG_IGN)
            let p = Process(), i = Pipe()
            p.executableURL = Bundle.main.executableURL; p.arguments = ["--guard"]; p.standardInput = i
            guard (try? p.run()) != nil else { return }
            pipe = i
        }
        last = lines; send(lines)
    }
    static func bye() { if pipe != nil { send("bye") } }
    private static func send(_ s: String) { try? pipe?.fileHandleForWriting.write(contentsOf: Data((s + "\n").utf8)) }

    static func run() -> Never {
        for s in [SIGTERM, SIGINT, SIGHUP] { signal(s, SIG_IGN) }
        let parent = getppid(), lock = NSLock()
        var plan = "", ended = false
        Thread.detachNewThread {
            while let l = readLine() { if l == "bye" { exit(0) }; lock.lock(); plan = l; lock.unlock() }
            lock.lock(); ended = true; lock.unlock()
        }
        while true {
            usleep(150_000)
            lock.lock(); let over = ended || getppid() != parent, now = plan; lock.unlock()
            guard over else { continue }
            if scar_open() {
                for c in now.split(separator: ";") {
                    let v = c.split(separator: ",").compactMap { Int32($0) }
                    if v.count == 3 { _ = scar_set16(v[0], v[1], v[2]) }
                }
            }
            exit(0)
        }
    }
}

extension Model {
    /// Chains that can run now, by input channel. A linked pair runs one stereo chain on its left channel.
    private func chains() -> [PlugChain] {
        (0..<4).map { ch in
            var c = PlugChain()
            guard s.chainLeader(ch) == ch else { return c }
            c.stereo = s.links[ch / 2]
            c.outL = Int32(4 + ch); c.outR = Int32(c.stereo ? 5 + ch : s.wide(ch) ? Settings.wideReturn[ch] : -1)
            let ps = s.inserts[ch].filter { !$0.off }.compactMap { plugins.hosted[$0.id] }.prefix(4)
            withUnsafeMutableBytes(of: &c.plug) { b in
                let q = b.bindMemory(to: UnsafeMutablePointer<PlugRT>?.self)
                for (i, p) in ps.enumerated() { q[i] = p.rt() }
            }
            c.count = Int32(ps.count)
            return c
        }
    }
    /// Input channels whose processed signal can replace the direct one.
    var runnable: Set<Int> { let c = chains(); return Set((0..<4).filter { c[s.chainLeader($0)].count > 0 }) }

    /// Brings the running chains in line with the settings. Channels losing their plug-ins go direct first.
    func syncPlugins() {
        guard !Self.preview, s.synced else { return }
        live.formIntersection(runnable); push()
        afterSend { [self] in
            publishChains()
            let used = Set(s.inserts.joined().map(\.id))
            for id in plugins.hosted.keys where !used.contains(id) { plugins.retire(id) }
            if !needEngine { eng_stop(); engineError = nil }
            else if !eng_running() { askThenStart() }
            else { live = runnable; push() }
            loadNext()
        }
    }
    func publishChains() { eng_set_chains(chains()) }
    private func loadNext() {
        guard plugins.loading == nil, let i = s.inserts.joined().first(where: { plugins.hosted[$0.id] == nil && plugins.problem[$0.id] == nil }) else { return }
        plugins.load(i) { DispatchQueue.main.async { self.syncPlugins() } }
    }
    func addPlugin(_ p: PluginInfo, to ch: Int) {
        guard s.inserts[ch].count < 4 else { return }
        edit { if !$0.links[ch / 2] && !$0.monoOut[ch] && $0.inserts[ch].isEmpty { $0.centre(ch) }
            $0.inserts[ch].append(Insert(type: p.type, sub: p.sub, man: p.man, name: p.name)) }; syncPlugins()
    }
    func changePlugins(_ f: (inout Settings) -> Void) { plugins.remember(); edit(f); syncPlugins() }
    func retryPlugin(_ i: Insert) { plugins.blocked.remove(i.key); plugins.problem[i.id] = nil; syncPlugins() }
    func setBuffer(_ n: Int) { edit { $0.buffer = n }; if eng_running() { startEngine() } }
    /// Rough round trip for a channel with plug-ins, in ms.
    func delay(_ ch: Int) -> Double {
        let r = rate > 0 ? rate : 48000
        return Double(2 * s.buffer + 167) / r * 1000 + s.inserts[ch].filter { !$0.off }.compactMap { plugins.hosted[$0.id]?.latency() }.reduce(0, +) * 1000
    }
}

// MARK: Views

struct PluginButton: View {
    @EnvironmentObject var m: Model
    @ObservedObject var host = Model.shared.plugins
    let ch: Int
    var body: some View {
        let l = m.s.inserts[ch], on = l.filter { !$0.off }
        let bad = on.contains { host.problem[$0.id] != nil }
        Button { m.panel = m.panel == ch ? nil : ch } label: {
            Text(l.isEmpty ? "+ Plug-in" : l[0].name + (l.count > 1 ? " +\(l.count - 1)" : "")).font(.system(size: 11, weight: .bold)).lineLimit(1).truncationMode(.middle)
                .padding(.horizontal, 5).frame(maxWidth: .infinity).frame(height: 22)
                .background(bad ? .yellow : m.live.contains(ch) ? .green : key, in: RoundedRectangle(cornerRadius: 4))
                .foregroundStyle(bad || m.live.contains(ch) ? .black : .white)
        }.buttonStyle(.plain).help(l.isEmpty ? "Add AU plug-ins to \(m.s.name(ch))" : l.map(\.name).joined(separator: ", ")).accessibilityLabel("\(m.s.name(ch)) plug-ins")
        .popover(isPresented: Binding(get: { m.panel == ch }, set: { if !$0 && m.panel == ch { m.panel = nil } }), arrowEdge: .trailing) { PluginPanel(ch: ch).environmentObject(m).preferredColorScheme(.dark) }
    }
}

struct PluginPanel: View {
    @EnvironmentObject var m: Model
    @ObservedObject var host = Model.shared.plugins
    let ch: Int
    var body: some View {
        let l = m.s.inserts[ch]
        VStack(alignment: .leading, spacing: 10) {
            Text("Plug-ins on \(m.s.name(ch))").font(.headline)
            Picker("Channels", selection: Binding(get: { m.pluginMode(ch) }, set: { m.setPluginMode(ch, $0) })) {
                ForEach(Model.PluginMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.radioGroup)
            Text(m.pluginMode(ch) == .stereo ? "If a plug-in has its own input switch, set it to Stereo." : "If a plug-in has its own input switch, set it to Mono.").font(.caption).foregroundStyle(.secondary)
            ForEach(Array(l.enumerated()), id: \.element.id) { n, i in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Toggle(i.name, isOn: Binding(get: { !i.off }, set: { v in m.changePlugins { $0.inserts[ch][n].off = !v } })).toggleStyle(.switch).controlSize(.mini).labelsHidden().help("Turn this plug-in on or off")
                        Text(i.name).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(i.off ? .secondary : .primary)
                        if host.loading == i.id { ProgressView().controlSize(.small) }
                        else if host.problem[i.id] != nil { Button("Retry") { m.retryPlugin(i) } }
                        else { Button("Open") { host.show(i, on: m.s.name(ch)) } }
                        Button { m.changePlugins { $0.inserts[ch].swapAt(n, n - 1) } } label: { Image(systemName: "chevron.up") }.disabled(n == 0).help("Move earlier").accessibilityLabel("Move \(i.name) earlier")
                        Button { m.changePlugins { $0.inserts[ch].removeAll { $0.id == i.id } } } label: { Image(systemName: "xmark") }.help("Remove").accessibilityLabel("Remove \(i.name)")
                    }
                    if let p = host.problem[i.id] { Text(p).font(.caption).foregroundStyle(.yellow) }
                }.padding(8).background(panel, in: RoundedRectangle(cornerRadius: 6))
            }
            if l.count < 4 {
                Menu(host.available.isEmpty ? "Finding plug-ins…" : "Add plug-in") {
                    ForEach(host.available, id: \.maker) { g in Menu(g.maker) { ForEach(g.items) { p in Button(p.name) { m.addPlugin(p, to: ch) } } } }
                }.disabled(host.available.isEmpty)
            }
            if !l.isEmpty {
                Divider()
                HStack {
                    Picker("Buffer", selection: Binding(get: { m.s.buffer }, set: { m.setBuffer($0) })) { ForEach([32, 64, 128, 256], id: \.self) { Text("\($0)").tag($0) } }.fixedSize()
                    Spacer()
                    Text(String(format: "About %.0f ms delay", m.delay(ch))).foregroundStyle(.secondary)
                }
                if host.drops > 0 { Text("\(host.drops) audio dropouts. A larger buffer helps.").font(.caption).foregroundStyle(.yellow) }
                if let e = m.engineError { Text(e).font(.caption).foregroundStyle(.yellow).fixedSize(horizontal: false, vertical: true) }
            }
            Text("Your DAW still records the dry signal.").font(.caption).foregroundStyle(.secondary)
        }.padding(14).frame(width: 360)
    }
}
