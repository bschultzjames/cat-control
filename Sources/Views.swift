import SwiftUI

let accent = Color(red: 0.93, green: 0.27, blue: 0.25)
let desk = Color(white: 0.105), panel = Color(white: 0.17), well = Color(white: 0.07), key = Color(white: 0.27)

func dbText(_ v: Double) -> String { v <= -100 ? "−∞" : v == 0 ? "0" : String(format: "%+.0f", v).replacingOccurrences(of: "-", with: "−") }
/// Shared taper for faders and knobs: more travel near the top.
func faderPos(_ v: Double, _ top: Double) -> Double { v <= -60 ? 0 : pow((v + 60) / (top + 60), 1.6) }
func level(at p: Double, _ top: Double) -> Double { p <= 0.004 ? -128 : (-60 + (top + 60) * pow(min(p, 1), 1 / 1.6)).rounded() }
func nudge(_ v: Double, _ d: Double, _ top: Double) -> Double { v <= -60 && d < 0 ? -128 : min(top, max(-60, v) + d) }

// MARK: Controls

struct MeterBar: View {
    let value: Float
    var body: some View {
        GeometryReader { g in
            let d = value > 0.00001 ? 20 * log10(Double(value)) : -100
            ZStack(alignment: .bottom) {
                well
                LinearGradient(stops: [.init(color: .green, location: 0), .init(color: .green, location: 0.72), .init(color: .yellow, location: 0.86), .init(color: accent, location: 1)], startPoint: .bottom, endPoint: .top)
                    .mask(alignment: .bottom) { Rectangle().frame(height: g.size.height * max(0, min(1, (d + 60) / 60))) }
            }
        }.frame(width: 7).clipShape(RoundedRectangle(cornerRadius: 2)).accessibilityHidden(true)
    }
}

struct Fader: View {
    @Binding var value: Double
    let label: String
    var narrow = false
    var done: () -> Void
    let top = 6.0
    var body: some View {
        GeometryReader { g in
            let h = g.size.height - 34
            ZStack(alignment: .bottom) {
                Capsule().fill(well).frame(width: 5).frame(maxHeight: .infinity)
                ForEach([6.0, 0, -6, -12, -20, -30, -45], id: \.self) { t in
                    HStack(spacing: 3) {
                        Text(dbText(t).replacingOccurrences(of: "−", with: "").replacingOccurrences(of: "+", with: "")).font(.system(size: 9)).foregroundStyle(t == 0 ? .primary : .secondary).frame(width: 14, alignment: .trailing)
                        Rectangle().fill(.white.opacity(t == 0 ? 0.6 : 0.2)).frame(width: narrow ? 22 : 34, height: 1)
                        Spacer().frame(width: narrow ? 11 : 14)
                    }.frame(height: 12).offset(y: -(h * faderPos(t, top) + 11))
                }
                RoundedRectangle(cornerRadius: 4).fill(LinearGradient(colors: [Color(white: 0.62), Color(white: 0.36), Color(white: 0.55)], startPoint: .top, endPoint: .bottom))
                    .frame(width: narrow ? 23 : 28, height: 34).overlay(Rectangle().fill(.white).frame(height: 2)).shadow(radius: 2, y: 2)
                    .offset(y: -h * faderPos(value, top))
            }
            .frame(maxWidth: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 1).onChanged { value = level(at: 1 - (Double($0.location.y) - 17) / h, top) }.onEnded { _ in done() })
            .onTapGesture(count: 2) { value = 0; done() }
        }
        .frame(width: narrow ? 53 : 70).help("Drag to set the level. Double-click for 0 dB.")
        .accessibilityElement().accessibilityLabel(label).accessibilityValue("\(dbText(value)) decibels")
        .accessibilityAdjustableAction { value = nudge(value, $0 == .increment ? 1 : -1, top); done() }
    }
}

struct Knob: View {
    let p: Double, from: Double, size: Double, color: Color, label: String, value: String, tip: String
    var set: (Double) -> Void, reset: () -> Void, done: () -> Void
    @State private var start: Double?
    private func arc(_ a: Double, _ b: Double) -> some Shape { Circle().trim(from: min(a, b) * 0.75, to: max(a, b) * 0.75).rotation(.degrees(135)) }
    var body: some View {
        ZStack {
            arc(0, 1).stroke(well, style: .init(lineWidth: size * 0.09, lineCap: .round))
            arc(from, p).stroke(color, style: .init(lineWidth: size * 0.09, lineCap: .round))
            Circle().fill(LinearGradient(colors: [Color(white: 0.42), Color(white: 0.2)], startPoint: .top, endPoint: .bottom)).padding(size * 0.13).shadow(radius: 2, y: 1)
            Capsule().fill(.white).frame(width: max(2, size * 0.04), height: size * 0.17).offset(y: -size * 0.25).rotationEffect(.degrees(-135 + 270 * p))
        }
        .frame(width: size, height: size).contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 1).onChanged { g in
            let s = start ?? p; start = s
            set(max(0, min(1, s + (g.translation.width - g.translation.height) / 180)))
        }.onEnded { _ in start = nil; done() })
        .onTapGesture(count: 2) { reset(); done() }
        .help(tip).accessibilityElement().accessibilityLabel(label).accessibilityValue(value)
        .accessibilityAdjustableAction { set(max(0, min(1, p + ($0 == .increment ? 0.02 : -0.02)))); done() }
    }
}

struct Key: View {
    let text: String, help: String; var color = accent; var width: CGFloat? = nil
    let on: Bool; let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(text).font(.system(size: 11, weight: .bold)).lineLimit(1).fixedSize().padding(.horizontal, 3).frame(minWidth: width, minHeight: 22).frame(maxWidth: width == nil ? .infinity : nil)
                .background(on ? color : key, in: RoundedRectangle(cornerRadius: 4)).foregroundStyle(on ? .black : .white).contentShape(Rectangle())
        }.buttonStyle(.plain).help(help).accessibilityLabel(help).accessibilityValue(on ? "On" : "Off")
    }
}

/// The usual stereo symbol: two interlocked circles when linked, one circle when split into mono channels.
struct LinkSymbol: View {
    let linked: Bool
    var body: some View {
        HStack(spacing: -4.5) { ForEach(0..<(linked ? 2 : 1), id: \.self) { _ in Circle().strokeBorder(lineWidth: 1.6).frame(width: 12, height: 12) } }
    }
}
struct LinkButton: View {
    let linked: Bool, what: String; var width: CGFloat? = 40
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            LinkSymbol(linked: linked).frame(width: width, height: 22).background(linked ? blue : key, in: RoundedRectangle(cornerRadius: 4))
                .foregroundStyle(linked ? .black : .white).contentShape(Rectangle())
        }.buttonStyle(.plain).help(linked ? "\(what): stereo. Click to split into two mono channels." : "\(what): mono. Click to link as a stereo pair.")
        .accessibilityLabel(linked ? "Split \(what) into mono channels" : "Link \(what) as stereo").accessibilityValue(linked ? "Stereo" : "Mono")
    }
}

// MARK: Shared pieces

let blue = Color(red: 0.45, green: 0.72, blue: 1)

/// Meters for one or two sources with a clip light and the highest level reached. Click to reset.
struct MeterStack: View {
    @EnvironmentObject var meters: Meters
    let sources: [Int]
    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 2) {
                ForEach(Array(sources.enumerated()), id: \.offset) { _, s in
                    VStack(spacing: 2) {
                        RoundedRectangle(cornerRadius: 1).fill(s >= 0 && meters.peak[s] >= 0.999 ? accent : well).frame(width: 7, height: 5)
                        MeterBar(value: meters.level(s))
                    }
                }
            }
        }
        .contentShape(Rectangle()).onTapGesture { meters.reset(sources) }
        .help("Highest level: \(PeakText.text(meters, sources)). Click to reset the peak and clip light.")
    }
}
struct PeakText: View {
    @EnvironmentObject var meters: Meters
    let sources: [Int]
    static func text(_ m: Meters, _ s: [Int]) -> String {
        let v = s.filter { $0 >= 0 }.map { m.peak[$0] }.max() ?? 0
        return v > 0.0001 ? String(format: "%.1f", 20 * log10(Double(v))).replacingOccurrences(of: "-", with: "−") : "−∞"
    }
    var body: some View {
        let clip = sources.contains { $0 >= 0 && meters.peak[$0] >= 0.999 }
        Text(Self.text(meters, sources)).foregroundStyle(clip ? accent : .secondary).onTapGesture { meters.reset(sources) }.help("Highest level reached, dBFS. Click to reset.")
    }
}

struct NameTag: View {
    let name: String, custom: String, color: Color
    let rename: (String) -> Void
    @State private var editing = false
    @State private var text = ""
    var body: some View {
        Text(name).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 3)
            .frame(maxWidth: .infinity, minHeight: 24).background(color, in: RoundedRectangle(cornerRadius: 4))
            .onTapGesture(count: 2) { text = custom; editing = true }.help("Double-click to rename")
            .contextMenu { Button("Rename…") { text = custom; editing = true } }
            .alert("Rename \(name)", isPresented: $editing) {
                TextField("Name", text: $text)
                Button("Rename") { rename(String(text.trimmingCharacters(in: .whitespaces).prefix(20))) }
                Button("Cancel", role: .cancel) {}
            } message: { Text("Leave it empty to use the standard name.") }
    }
}

/// Every source for one physical output or recording channel, grouped as in MixControl.
struct SourceMenu: View {
    @EnvironmentObject var m: Model
    let label: String, current: Int
    let choose: (Int) -> Void
    private func item(_ s: Int) -> some View {
        Toggle(m.s.sourceName(s), isOn: Binding(get: { current == s }, set: { _ in choose(s) }))
    }
    var body: some View {
        Menu(m.s.sourceName(current)) {
            item(-1)
            Menu("Mixes") { ForEach(18..<26, id: \.self) { b in item(b) } }
            Menu("DAW") { ForEach(0..<12, id: \.self) { item($0) } }
            Menu("Inputs") { ForEach(12..<18, id: \.self) { item($0) } }
        }.accessibilityLabel("\(label) source")
    }
}
/// Stereo shortcut: sets left and right together.
struct PairMenu: View {
    @EnvironmentObject var m: Model
    let label: String, l: Int, r: Int
    let choose: (Int, Int) -> Void
    private func item(_ a: Int) -> some View {
        let b = a < 0 ? -1 : a + 1
        return Toggle(m.s.pairName(a, b), isOn: Binding(get: { l == a && r == b }, set: { _ in choose(a, b) }))
    }
    var body: some View {
        Menu(m.s.pairName(l, r)) {
            item(-1)
            Section("Mixes") { ForEach([18, 20, 22, 24], id: \.self) { item($0) } }
            Section("DAW") { ForEach([0, 2, 4, 6, 8, 10], id: \.self) { item($0) } }
            Section("Inputs") { ForEach([12, 14, 16], id: \.self) { item($0) } }
        }.accessibilityLabel("\(label) source")
    }
}

// MARK: Window

struct ContentView: View {
    @EnvironmentObject var m: Model
    @AppStorage("showAll") private var showAll = false
    @AppStorage("page") private var page = 0
    @State private var confirmSave = false
    @State private var naming = false
    @State private var text = ""
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                DeviceStatus()
                Spacer()
                Picker("Page", selection: $page) { Text("Mixer").tag(0); Text("Routing").tag(1) }.pickerStyle(.segmented).labelsHidden().frame(width: 190)
                Spacer()
                Button { m.undo() } label: { Image(systemName: "arrow.uturn.backward") }.disabled(!m.canUndo).help("Undo").accessibilityLabel("Undo")
                Button { m.redo() } label: { Image(systemName: "arrow.uturn.forward") }.disabled(!m.canRedo).help("Redo").accessibilityLabel("Redo")
                Menu("Presets") {
                    ForEach(m.presets, id: \.self) { n in Button(n) { m.openPreset(named: n) } }
                    if !m.presets.isEmpty { Divider() }
                    Button("Save as preset…") { text = ""; naming = true }
                    if !m.presets.isEmpty { Menu("Move to Trash") { ForEach(m.presets, id: \.self) { n in Button(n) { m.trashPreset(n) } } } }
                    Divider()
                    Button("Restore my defaults") { m.restoreDefaults() }
                    Button("Save current settings as my defaults") { m.saveDefaults() }
                    Divider()
                    Button("Open preset file…") { m.importPreset() }
                    Button("Export preset file…") { m.exportPreset() }
                    Divider()
                    Button("Resend settings to the Scarlett") { m.resend() }
                    Button("Save to Scarlett…") { confirmSave = true }
                }.fixedSize()
            }.padding(.horizontal, 14).padding(.vertical, 10).disabled(!m.s.synced)
            if m.s.synced {
                HStack(alignment: .top, spacing: 12) {
                    if page == 0 { MixArea(showAll: $showAll) } else { RoutingView() }
                    ScrollView(showsIndicators: false) { VStack(spacing: 10) { MonitorPanel(); ForEach(0..<3, id: \.self) { OutputCard(p: $0) }; AmpCatPanel() } }.frame(width: 330)
                }.padding([.horizontal, .bottom], 12).disabled(!m.connected).opacity(m.connected ? 1 : 0.5)
            } else { Welcome().frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .frame(minWidth: 980, minHeight: 775).background(desk).tint(accent)
        .alert(m.message ?? "", isPresented: Binding(get: { m.message != nil }, set: { if !$0 { m.message = nil } })) { Button("OK") {} }
        .alert("Save as preset", isPresented: $naming) {
            TextField("Name", text: $text); Button("Save") { m.savePreset(text) }; Button("Cancel", role: .cancel) {}
        } message: { Text("Using an existing name replaces that preset.") }
        .confirmationDialog("Save these settings inside the Scarlett?", isPresented: $confirmSave) {
            Button("Save") { m.saveToHardware() }
        } message: { Text("This replaces the settings it uses when it powers on without the app. The EQ isn't stored.") }
    }
}

struct DeviceStatus: View {
    @EnvironmentObject var m: Model
    @State private var newRate: Double?
    private func khz(_ r: Double) -> String { String(format: "%g kHz", r / 1000) }
    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(!m.connected ? .gray : m.locked ? .green : accent).frame(width: 9, height: 9)
            Text(!m.connected ? "Scarlett 6i6 not found" : m.locked ? "Scarlett 6i6" : "No sync lock").fontWeight(.medium).fixedSize()
            Menu(m.rate > 0 ? khz(m.rate) : "Rate") {
                ForEach([44100.0, 48000, 88200, 96000], id: \.self) { r in Toggle(khz(r), isOn: Binding(get: { m.rate == r }, set: { _ in if r != m.rate { newRate = r } })) }
            }.fixedSize().help("Sample rate")
            Menu(m.s.clock == 1 ? "Internal sync" : "S/PDIF sync") {
                ForEach([1, 2], id: \.self) { c in Toggle(c == 1 ? "Internal" : "S/PDIF", isOn: Binding(get: { m.s.clock == c }, set: { _ in m.edit { $0.clock = c } })) }
            }.fixedSize().help("Sync source")
        }
        .confirmationDialog("Change the sample rate to \(khz(newRate ?? 0))?", isPresented: Binding(get: { newRate != nil }, set: { if !$0 { newRate = nil } })) {
            Button("Change") { if let r = newRate { m.setRate(r) } }
        } message: { Text("Quit Logic and other audio apps first. Playback will stop for a moment.") }
    }
}

struct Welcome: View {
    @EnvironmentObject var m: Model
    var body: some View {
        VStack(spacing: 14) {
            Text("Take control of your Scarlett").font(.title2.bold())
            Text("This model can't report its current volumes or routing, so the app starts from a known setup: your Mac's audio on every output at −20 dB, with inputs 1–4 recording as normal. This replaces its current settings until it's power-cycled.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary).frame(width: 500)
            Button("Apply starting setup") { m.takeControl() }.controlSize(.large).buttonStyle(.borderedProminent).disabled(!m.connected)
        }
    }
}

// MARK: Mixer

struct MixArea: View {
    @EnvironmentObject var m: Model
    @Binding var showAll: Bool
    var free: [Int] { (0..<9).filter { !m.s.reserved($0 * 2) } }      // the rest carry the EQ or plug-in returns
    /// The main inputs and DAW 1/2 always show; others count as unused while their fader is off in this mix.
    var unused: Int { free.filter { !used($0) }.map { m.s.links[$0] ? 1 : 2 }.reduce(0, +) }
    func used(_ p: Int) -> Bool { [0, 1, 3].contains(p) || [p * 2, p * 2 + 1].contains { m.s.mixes[m.selected].strips[$0].level > -100 } }
    /// Channels borrowed by headphone mode or plug-ins keep their place, so nothing moves when those are switched on or off.
    var pairs: [Int] { (0..<9).filter { showAll || used($0) } }
    /// Strips narrow to fit the window, down to the smallest size that keeps every button readable. After that they scroll.
    func stripWidth(_ room: CGFloat) -> CGFloat {
        let split = pairs.filter { !m.s.links[$0] }.count, n = pairs.count + split
        return n == 0 ? 114 : max(90, min(114, ((room - CGFloat(max(0, pairs.count - 1)) * 8 - CGFloat(split) * 2) / CGFloat(n)).rounded(.down)))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(m.s.mixTabs, id: \.self) { t in
                    Button { m.selected = t } label: {
                        Text(m.s.mixName(t)).fontWeight(.semibold).lineLimit(1).padding(.horizontal, 12).frame(height: 28)
                            .background(m.selected == t ? accent : key, in: RoundedRectangle(cornerRadius: 6)).foregroundStyle(m.selected == t ? .black : .white)
                    }.buttonStyle(.plain).accessibilityAddTraits(m.selected == t ? .isSelected : [])
                }
                Spacer(minLength: 4)
                if unused > 0 {
                    Button(showAll ? "Hide unused channels" : "Show \(unused) unused channel\(unused == 1 ? "" : "s")") { showAll.toggle() }.fixedSize()
                        .help("Unused channels have their fader off in this mix. Inputs 1-4 and DAW 1/2 always show.")
                }
            }
            HStack(spacing: 8) {
                GeometryReader { g in
                    let w = stripWidth(g.size.width)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(pairs, id: \.self) { p in
                                if m.s.reserved(p * 2) { BorrowedStrip(name: m.s.links[p] ? m.s.name(p * 2) : "\(m.s.name(p * 2)), \(m.s.name(p * 2 + 1))", by: p == 8 ? "Headphone mode" : "Plug-ins", width: m.s.links[p] ? w : w * 2 + 2) }
                                else if m.s.links[p] { StripView(i: p * 2, linked: true, width: w) }
                                else { HStack(spacing: 2) { StripView(i: p * 2, linked: false, width: w); StripView(i: p * 2 + 1, linked: false, width: w) } }
                            }
                        }.frame(maxHeight: .infinity)
                    }
                }
                MasterStrip(mix: m.selected)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Readout: View {
    let level: Double, sources: [Int]
    var body: some View {
        HStack(spacing: 0) {
            Text(dbText(level)).fontWeight(.medium).frame(maxWidth: .infinity).help("Fader, dB")
            PeakText(sources: sources).frame(maxWidth: .infinity)
        }.font(.system(size: 11)).monospacedDigit().padding(.vertical, 3).background(well, in: RoundedRectangle(cornerRadius: 3))
    }
}

struct BorrowedStrip: View {
    let name: String, by: String, width: CGFloat
    var body: some View {
        VStack(spacing: 6) {
            Spacer()
            Image(systemName: by == "Plug-ins" ? "powerplug" : "headphones").font(.system(size: 18))
            Text("In use by \(by)").font(.system(size: 11)).multilineTextAlignment(.center)
            Spacer()
            Text(name).font(.system(size: 11, weight: .semibold)).lineLimit(1).frame(maxWidth: .infinity, minHeight: 24).background(key.opacity(0.5), in: RoundedRectangle(cornerRadius: 4))
        }.foregroundStyle(.secondary).padding(8).frame(width: width).frame(maxHeight: .infinity).background(panel.opacity(0.5), in: RoundedRectangle(cornerRadius: 7))
        .accessibilityElement(children: .combine).help("\(name) carries sound for \(by), so your DAW can't use it right now")
    }
}

struct StripView: View {
    @EnvironmentObject var m: Model
    let i: Int, linked: Bool, width: CGFloat
    var st: Strip { m.s.mixes[m.selected].strips[i] }
    var name: String { m.s.name(i) }
    var channels: [Int] { linked ? [i, i + 1] : [i] }
    var sources: [Int] { m.stripSources(i) }
    var panText: String { abs(st.pan) < 0.02 ? "C" : "\(st.pan < 0 ? "L" : "R")\(Int(abs(st.pan) * 100))" }

    @ViewBuilder var preamp: some View {
        HStack(spacing: 6) {
            ForEach(channels, id: \.self) { c in
                VStack(spacing: 4) {
                    if c < 2 {
                        Key(text: m.s.hiZ[c] ? "Inst" : "Line", help: "Input \(c + 1): switch between line and instrument", on: m.s.hiZ[c]) { m.edit { $0.hiZ[c].toggle() } }
                        Key(text: "Pad", help: "Input \(c + 1) pad, −10 dB", on: m.s.pad[c]) { m.edit { $0.pad[c].toggle() } }
                    } else if c < 4 {
                        Key(text: m.s.hiGain[c - 2] ? "High" : "Low", help: "Input \(c + 1): switch between low and high gain", on: m.s.hiGain[c - 2]) { m.edit { $0.hiGain[c - 2].toggle() } }
                    }
                }
            }
        }.frame(height: 48, alignment: .top)
    }
    var body: some View {
        VStack(spacing: 8) {
            preamp
            if i < 4 { PluginButton(ch: i) } else { Color.clear.frame(height: 22) }
            VStack(spacing: 1) {
                Knob(p: (st.pan + 1) / 2, from: 0.5, size: 36, color: .white.opacity(0.8), label: "\(name) \(linked ? "balance" : "pan")", value: panText,
                     tip: "Drag to \(linked ? "balance" : "pan"). Double-click to centre.",
                     set: { m.setStrip(i, \.pan, abs($0 * 2 - 1) < 0.04 ? 0 : $0 * 2 - 1) }, reset: { m.setStrip(i, \.pan, 0) }, done: { m.commit() })
                Text(panText).font(.system(size: 10)).foregroundStyle(.secondary)
            }.opacity(m.s.stereo[m.selected / 2] || linked ? 1 : 0.3)
            HStack(spacing: 4) {
                Fader(value: Binding(get: { st.level }, set: { m.setStrip(i, \.level, $0) }), label: "\(name) level", narrow: width < 108) { m.commit() }
                MeterStack(sources: sources)
            }.frame(maxHeight: .infinity)
            Readout(level: st.level, sources: sources)
            LinkButton(linked: linked, what: name) { m.setLink(i / 2, !linked) }
            HStack(spacing: 4) {
                Key(text: "M", help: "Mute \(name)", on: st.mute) { m.setStrip(i, \.mute, !st.mute); m.commit() }
                Key(text: "S", help: "Solo \(name) in this mix", color: .yellow, on: st.solo) { m.setStrip(i, \.solo, !st.solo); m.commit() }
                Key(text: "PFL", help: "Hear only \(name), before its fader, on \(Settings.pairNames[m.s.pflPair])", color: .green, on: m.pfl == i) { m.togglePFL(i) }
            }
            NameTag(name: name, custom: m.s.names[i], color: i < 6 ? Color(red: 0.42, green: 0.16, blue: 0.17) : Color(red: 0.17, green: 0.25, blue: 0.35)) { n in m.edit { $0.names[i] = n } }
        }
        .padding(8).frame(width: width).frame(maxHeight: .infinity).background(panel, in: RoundedRectangle(cornerRadius: 7))
    }
}

struct MasterStrip: View {
    @EnvironmentObject var m: Model
    let mix: Int
    var stereo: Bool { m.s.stereo[mix / 2] }
    var name: String { m.s.mixName(mix) }
    var targets: [(Int, String)] { stereo ? (0..<3).map { ($0 * 2, Settings.shortNames[$0]) } : Settings.outNames.enumerated().map { ($0, $1) } }
    var feedText: String {
        let f = targets.filter { m.feeds(mix, $0.0) }
        return f.isEmpty ? "No output" : f.count == 1 ? f[0].1 : "\(f.count) outputs"
    }
    var body: some View {
        let src = stereo ? [18 + mix, 19 + mix] : [18 + mix]
        VStack(spacing: 8) {
            VStack(spacing: 4) {
                Menu { ForEach(targets, id: \.0) { t in Toggle(t.1, isOn: Binding(get: { m.feeds(mix, t.0) }, set: { m.setFeed(mix, t.0, $0) })) } }
                    label: { Text(feedText).font(.system(size: 11)) }.help("Where this mix is heard").accessibilityLabel("\(name) outputs")
                Menu { ForEach(m.s.mixTabs.filter { $0 != mix && m.s.stereo[$0 / 2] == stereo }, id: \.self) { t in Button(m.s.mixName(t)) { m.copyMix(to: t) } } }
                    label: { Text("Copy to").font(.system(size: 11)) }.help("Copy this mix over another")
            }.frame(height: 48, alignment: .top)
            Color.clear.frame(height: 22)
            Text("Mix level").font(.system(size: 11)).foregroundStyle(.secondary).frame(height: 50)
            HStack(spacing: 4) {
                Fader(value: Binding(get: { m.s.mixes[mix].level }, set: { m.s.mixes[mix].level = $0; m.push() }), label: "\(name) mix level") { m.commit() }
                MeterStack(sources: src)
            }.frame(maxHeight: .infinity)
            Readout(level: m.s.mixes[mix].level, sources: src)
            LinkButton(linked: stereo, what: "\(name) mix") { m.setStereo(mix, !stereo) }
            HStack(spacing: 4) {
                Key(text: "M", help: "Mute the whole mix", on: m.s.mixes[mix].mute) { m.edit { $0.mixes[mix].mute.toggle() } }
                Text("Listen").font(.system(size: 11, weight: .bold)).padding(.horizontal, 8).frame(height: 22)
                    .background(m.listen == mix ? .yellow : key, in: RoundedRectangle(cornerRadius: 4)).foregroundStyle(m.listen == mix ? .black : .white)
                    .gesture(DragGesture(minimumDistance: 0).onChanged { _ in m.setListen(mix) }.onEnded { _ in m.setListen(nil) })
                    .help("Hold to hear this mix on \(Settings.pairNames[m.s.pflPair])").accessibilityAction { m.setListen(m.listen == nil ? mix : nil) }
            }
            NameTag(name: name, custom: m.s.mixes[mix].name, color: Color(white: 0.34)) { n in m.edit { $0.mixes[mix].name = n } }
        }
        .padding(8).frame(width: 122).frame(maxHeight: .infinity).background(Color(white: 0.21), in: RoundedRectangle(cornerRadius: 7))
    }
}

// MARK: Routing

struct RoutingView: View {
    @EnvironmentObject var m: Model
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                section("Outputs", "What each socket plays. The headphone jacks follow outputs 1/2 and 3/4.") {
                    Menu("Routing presets") { ForEach(Model.RoutingPreset.allCases, id: \.self) { p in Button(p.rawValue) { m.apply(p) } } }.fixedSize()
                } rows: {
                    ForEach(0..<3, id: \.self) { p in
                        row(Settings.pairNames[p], Array(Settings.outNames[(p * 2)...(p * 2 + 1)]), m.s.route[p * 2], m.s.route[p * 2 + 1], locked: nil) { l, r in
                            m.edit { s in if let l { s.route[p * 2] = l }; if let r { s.route[p * 2 + 1] = r } }
                        }
                    }
                }
                section("Recording", "What your DAW receives on each input channel. Mixer faders don't affect this unless you record a mix.") {
                    Button("Reset to inputs") { m.edit { $0.capture = Array(12..<18) } }
                } rows: {
                    ForEach(0..<3, id: \.self) { p in
                        row("Record \(p * 2 + 1)/\(p * 2 + 2)", ["Record \(p * 2 + 1)", "Record \(p * 2 + 2)"], m.s.capture[p * 2], m.s.capture[p * 2 + 1], locked: p == 2 && m.s.eqOn ? "In use by the headphone EQ" : p < 2 && m.s.plugged(p) ? "Input \(p * 2 + 1)/\(p * 2 + 2), dry (needed by its plug-ins)" : nil) { l, r in
                            m.edit { s in if let l { s.capture[p * 2] = l }; if let r { s.capture[p * 2 + 1] = r } }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Options").font(.headline)
                    Picker("PFL and Listen play on", selection: Binding(get: { m.s.pflPair }, set: { v in m.edit { $0.pflPair = v } })) { ForEach(0..<2, id: \.self) { Text(Settings.pairNames[$0]).tag($0) } }.pickerStyle(.segmented).fixedSize()
                    Toggle("Open at login", isOn: Binding(get: { m.launchAtLogin }, set: { m.launchAtLogin = $0 }))
                }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(panel, in: RoundedRectangle(cornerRadius: 8))
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    func section<B: View, R: View>(_ t: String, _ note: String, @ViewBuilder button: () -> B, @ViewBuilder rows: () -> R) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack { Text(t).font(.headline); Spacer(); button() }
            Text(note).font(.callout).foregroundStyle(.secondary)
            rows()
        }.padding(14).background(panel, in: RoundedRectangle(cornerRadius: 8))
    }
    func row(_ title: String, _ sides: [String], _ l: Int, _ r: Int, locked: String?, set: @escaping (Int?, Int?) -> Void) -> some View {
        RouteRow(title: title, sides: sides, l: l, r: r, locked: locked, set: set)
    }
}

/// One menu for a stereo pair, or one for each side when split.
struct RouteRow: View {
    let title: String, sides: [String], l: Int, r: Int, locked: String?
    let set: (Int?, Int?) -> Void
    @State private var split = false
    private var isPair: Bool { l == -1 && r == -1 || l >= 0 && l % 2 == 0 && r == l + 1 }
    var body: some View {
        let stereo = isPair && !split
        HStack(spacing: 12) {
            if let locked { Text(title).fontWeight(.medium).frame(width: 190, alignment: .leading); Text(locked).foregroundStyle(.secondary); Spacer() }
            else {
                LinkButton(linked: stereo, what: title) {
                    if stereo { split = true } else { split = false; if !isPair { let a = l < 0 ? -1 : l / 2 * 2; set(a, a < 0 ? -1 : a + 1) } }
                }
                if stereo { side(title) { PairMenu(label: title, l: l, r: r) { set($0, $1) } } }
                else { VStack(spacing: 8) { side(sides[0]) { SourceMenu(label: sides[0], current: l) { set($0, nil) } }; side(sides[1]) { SourceMenu(label: sides[1], current: r) { set(nil, $0) } } } }
            }
        }.padding(10).background(Color(white: 0.13), in: RoundedRectangle(cornerRadius: 6))
    }
    private func side<V: View>(_ t: String, @ViewBuilder _ menu: () -> V) -> some View {
        HStack { Text(t).fontWeight(.medium).frame(width: 138, alignment: .leading); menu(); Spacer(minLength: 0) }
    }
}

// MARK: Monitor section and outputs

struct MonitorPanel: View {
    @EnvironmentObject var m: Model
    private func key(_ t: String, _ h: String, _ k: WritableKeyPath<Monitor, Bool>, _ c: Color = accent) -> some View {
        Key(text: t, help: h, color: c, on: m.s.mon[keyPath: k]) { m.edit { $0.mon[keyPath: k].toggle() } }
    }
    var body: some View {
        HStack(spacing: 14) {
            Knob(p: faderPos(m.s.mon.level, 0), from: 0, size: 78, color: m.s.mon.mute ? .gray : m.s.mon.dim ? .yellow : .green, label: "Monitor level", value: "\(dbText(m.s.mon.level)) decibels",
                 tip: "Level for every output under monitor control", set: { m.s.mon.level = level(at: $0, 0); m.push() }, reset: {}, done: { m.commit() })
            VStack(spacing: 6) {
                HStack {
                    Text("Monitor").font(.headline)
                    Text("\(dbText(m.s.mon.level)) dB").monospacedDigit().foregroundStyle(.secondary)
                    Spacer()
                    Menu("Setup") { ForEach(Model.MonitorPreset.allCases, id: \.self) { p in Button(p.rawValue) { m.apply(p) } } }.fixedSize().controlSize(.small)
                }
                HStack(spacing: 5) { key("Mute", "Mute all monitor outputs", \.mute); key("Dim", "Lower monitor outputs by 18 dB", \.dim, .yellow); key("Mono", "Sum left and right, for outputs that play a mix", \.mono, blue) }
                HStack(spacing: 5) { key("Mute L", "Mute outputs 1 and 3", \.muteL); key("Mute R", "Mute outputs 2 and 4", \.muteR) }
            }
        }.padding(12).background(panel, in: RoundedRectangle(cornerRadius: 8))
    }
}

struct OutputCard: View {
    @EnvironmentObject var m: Model
    @EnvironmentObject var meters: Meters
    let p: Int
    var l: Int { m.s.route[p * 2] }
    var r: Int { m.s.route[p * 2 + 1] }
    func meter(_ c: Int) -> Float { m.s.volume(p * 2 + c).map { meters.level(m.s.route[p * 2 + c]) * Float(pow(10, $0 / 20)) } ?? 0 }
    var status: (String, Color)? {
        if m.s.volume(p * 2) == nil && m.s.volume(p * 2 + 1) == nil { return ("Muted", accent) }
        if l < 0 && r < 0 { return ("Nothing is routed here", .yellow) }
        if (0..<12).contains(l) && m.s.reserved(l + 6) { return ("\(m.s.sourceName(l)) is in use by the EQ or plug-ins", .yellow) }
        if l >= 18, m.s.contents(m.s.mixIndex(l - 18)).isEmpty { return ("Nothing is turned up in this mix", .yellow) }
        if m.s.mon.mono && p < 2 && l < 18 { return ("Mono needs a mix as the source", .yellow) }
        return l >= 18 ? (m.s.contents(m.s.mixIndex(l - 18)).joined(separator: ", "), .secondary) : nil
    }
    @ViewBuilder func stateKey(_ o: Int) -> some View {
        let st = m.s.out[o]
        Key(text: st == .fixed ? "\(o + 1) Full" : "\(o + 1)", help: "\(Settings.outNames[o]): \(st == .controlled ? "under monitor control" : st == .muted ? "muted" : "fixed at full level"). Click to mute or unmute; right-click for full level.",
            color: st == .controlled ? blue : st == .muted ? accent : Color(white: 0.6), on: true) { m.edit { $0.out[o] = st == .controlled ? .muted : .controlled } }
        .contextMenu {
            Button("Monitor control") { m.edit { $0.out[o] = .controlled } }
            Button("Muted") { m.edit { $0.out[o] = .muted } }
            Button("Fixed at full level (for external gear, can be very loud)") { m.edit { $0.out[o] = .fixed } }
        }
    }
    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 2) {
                Knob(p: faderPos(m.s.trim[p], 0), from: 0, size: 44, color: status?.0 == "Muted" ? .gray : .green, label: "\(Settings.pairNames[p]) volume", value: "\(dbText(m.s.trim[p])) decibels",
                     tip: "Volume for this output", set: { m.s.trim[p] = level(at: $0, 0); m.push() }, reset: {}, done: { m.commit() })
                Text("\(dbText(m.s.trim[p])) dB").font(.system(size: 10)).monospacedDigit().foregroundStyle(.secondary)
            }.frame(width: 48)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(Settings.pairNames[p]).font(.headline).fixedSize()
                    if m.s.eqOn && p == m.s.eqTarget { Image(systemName: "headphones").accessibilityLabel("Headphone mode is on").font(.system(size: 10, weight: .bold)).padding(.horizontal, 5).padding(.vertical, 1).background(m.comparing ? .gray : .green, in: Capsule()).foregroundStyle(.black) }
                    Spacer(minLength: 0)
                    HStack(spacing: 4) {
                        if p < 2 { stateKey(p * 2); stateKey(p * 2 + 1) }
                        else { Key(text: "Mute", help: "Mute S/PDIF out", on: m.s.spdifMute) { m.edit { $0.spdifMute.toggle() } } }
                    }.frame(width: 62)
                }
                PairMenu(label: Settings.pairNames[p], l: l, r: r) { a, b in m.edit { $0.route[p * 2] = a; $0.route[p * 2 + 1] = b } }.controlSize(.small)
                if let s = status { Text(s.0).font(.caption).foregroundStyle(s.1).lineLimit(1).help(s.0) }
            }
            HStack(spacing: 2) { MeterBar(value: meter(0)); MeterBar(value: meter(1)) }.frame(height: 62)
        }.padding(10).background(panel, in: RoundedRectangle(cornerRadius: 8))
    }
}

/// Sherlock is awake while the headphone mode is on, and asleep when it's off.
struct AmpCat: View {
    let asleep: Bool
    private static let awake = Bundle.main.image(forResource: "amp-cat"), sleeping = Bundle.main.image(forResource: "amp-cat-asleep")
    var body: some View {
        if let i = asleep ? Self.sleeping : Self.awake {
            Image(nsImage: i).resizable().aspectRatio(2, contentMode: .fit).accessibilityLabel(asleep ? "Amp Cat is asleep" : "Amp Cat mode is on")
        }
    }
}

/// The headphone mode, in one place with one switch. Compare is held down, so it can't be left on by mistake.
struct AmpCatPanel: View {
    @EnvironmentObject var m: Model
    var jack: String { m.s.eqTarget == 0 ? "HP 1" : "HP 2" }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "headphones").font(.system(size: 20, weight: .semibold)).foregroundStyle(m.s.eqOn ? .green : .secondary).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Headphone mode").font(.headline)
                    Text("Amp Cat EQ on \(jack)").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(m.s.eqOn ? "On" : "Off").fontWeight(.semibold).foregroundStyle(m.s.eqOn ? .primary : .secondary).accessibilityHidden(true)
                Toggle("Amp Cat headphone mode", isOn: Binding(get: { m.s.eqOn }, set: { m.setEQ($0) })).toggleStyle(.switch).labelsHidden().tint(.green)
                    .help("Correct the sound of your headphones on \(jack). Recordings stay dry.")
            }
            AmpCat(asleep: !m.s.eqOn || m.comparing)
            HStack {
                Picker("Jack", selection: Binding(get: { m.s.eqTarget }, set: { v in m.edit { $0.eqTarget = v } })) { Text("HP 1").tag(0); Text("HP 2").tag(1) }.pickerStyle(.segmented).labelsHidden().fixedSize()
                Menu {
                    ForEach(m.profiles) { p in Toggle(p.name, isOn: Binding(get: { m.profile?.name == p.name }, set: { _ in m.s.profile = p.name; m.applyProfile(); m.commit() })) }
                    if !m.profiles.isEmpty { Divider() }
                    Button("Import headphone EQ…") { m.importProfile() }
                } label: { Text(m.profile?.name ?? "Choose headphones").lineLimit(1).truncationMode(.tail) }.help(m.profile?.name ?? "Import an EQ file for your headphones").accessibilityLabel("Headphones")
                Text("Compare").font(.system(size: 11, weight: .bold)).fixedSize().padding(.horizontal, 7).frame(height: 22)
                    .background(m.comparing ? .yellow : key, in: RoundedRectangle(cornerRadius: 4)).foregroundStyle(m.comparing ? .black : .white)
                    .gesture(DragGesture(minimumDistance: 0).onChanged { _ in if m.s.eqOn && !m.comparing { m.comparing = true } }.onEnded { _ in m.comparing = false })
                    .opacity(m.s.eqOn ? 1 : 0.4).help("Hold to hear your headphones without the EQ, at a matched level")
                    .accessibilityAddTraits(.isButton).accessibilityAction { if m.s.eqOn || m.comparing { m.comparing.toggle() } }
            }
            if m.s.eqTarget == 0 { Text("HP 1 shares its signal with the monitors, so they change too.").font(.caption).foregroundStyle(.secondary) }
            if let p = m.profile {
                Curve(p: p, active: m.s.eqOn && !m.comparing).frame(height: 66)
            }
            if let e = m.engineError { Text(e).font(.callout).foregroundStyle(.yellow).fixedSize(horizontal: false, vertical: true) }
        }.padding(12).background(panel, in: RoundedRectangle(cornerRadius: 8))
    }
}

struct Curve: View {
    let p: Profile, active: Bool
    var body: some View {
        Canvas { c, size in
            func x(_ f: Double) -> Double { log10(f / 20) / 3 * size.width }
            func y(_ d: Double) -> Double { size.height / 2 - d / 9 * size.height / 2 }
            for d in [-6.0, 0, 6] {
                c.stroke(Path { $0.move(to: .init(x: 0, y: y(d))); $0.addLine(to: .init(x: size.width, y: y(d))) }, with: .color(.white.opacity(d == 0 ? 0.3 : 0.1)))
                if d != 0 { c.draw(Text(dbText(d)).font(.system(size: 9)).foregroundColor(.secondary), at: .init(x: 12, y: y(d) - 7)) }
            }
            for (f, l) in [(100.0, "100"), (1000, "1k"), (10000, "10k")] {
                c.stroke(Path { $0.move(to: .init(x: x(f), y: 0)); $0.addLine(to: .init(x: x(f), y: size.height)) }, with: .color(.white.opacity(0.12)))
                c.draw(Text(l).font(.system(size: 9)).foregroundColor(.secondary), at: .init(x: x(f) + 12, y: size.height - 7))
            }
            var line = Path()
            for i in 0...160 {   // drawn without the preamp, so 0 means unchanged
                let f = 20 * pow(1000, Double(i) / 160)
                let pt = CGPoint(x: x(f), y: y(eng_response(0, p.bands, Int32(p.bands.count), f, 48000)))
                if i == 0 { line.move(to: pt) } else { line.addLine(to: pt) }
            }
            c.stroke(line, with: .color(active ? accent : .gray), lineWidth: 2.5)
        }
        .background(well, in: RoundedRectangle(cornerRadius: 5)).accessibilityLabel("EQ curve for \(p.name)")
    }
}
