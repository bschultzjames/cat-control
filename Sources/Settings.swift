import Foundation

/// Strip order: inputs 1-4, S/PDIF in 1-2, DAW 1-12, grouped in pairs.
/// Router sources: -1 off, 0-11 DAW, 12-15 inputs, 16-17 S/PDIF, 18-25 mix buses.
struct Strip: Codable, Equatable { var level = -128.0; var pan = 0.0; var mute = false; var solo = false }
struct Mix: Codable, Equatable {
    var name = "", strips = (0..<18).map { _ in Strip() }, level = 0.0, mute = false
    static var daw: Mix { var m = Mix(); m.strips[6].level = 0; m.strips[7].level = 0; return m }
}
struct Monitor: Codable, Equatable { var level = 0.0, dim = false, mute = false, muteL = false, muteR = false, mono = false }
enum OutState: Int, Codable { case controlled, muted, fixed }   // MixControl's blue, red and grey

/// One plug-in slot. Its settings are kept with the live plug-in and only filled in when saving.
struct Insert: Codable, Equatable, Identifiable {
    var id = UUID()
    var type: UInt32, sub: UInt32, man: UInt32, name: String
    var off = false
    var state: Data?
    var key: String { "\(type)-\(sub)-\(man)" }
}

struct Settings: Codable, Equatable {
    /// The headphone jacks are wired to the line outputs: HP 1 = outputs 1/2, HP 2 = outputs 3/4.
    static let pairNames = ["Monitors + HP 1", "HP 2", "S/PDIF out"]
    static let shortNames = ["Mon + HP 1", "HP 2", "S/PDIF"]
    static let outNames = ["Output 1", "Output 2", "Output 3", "Output 4", "S/PDIF out L", "S/PDIF out R"]
    static let stripSource = Array(12..<18) + Array(0..<12)
    static let eqReturn = 10          // DAW 11/12 carry the equalised signal while the EQ is on
    static let dimAmount = 18.0

    var synced = false
    var mixes = (0..<8).map { _ in Mix.daw }        // a stereo mix uses the even entry of its pair
    var stereo = [true, true, true, true]
    var route = [18, 19, 20, 21, 22, 23]            // source of each physical output
    var trim = [-20.0, -20, -20]                    // per output pair
    var out = [OutState](repeating: .controlled, count: 4)
    var spdifMute = false
    var mon = Monitor()
    var links = [Bool](repeating: true, count: 9)
    var names = [String](repeating: "", count: 18)
    var hiZ = [false, false], pad = [false, false], hiGain = [false, false]
    var capture = Array(12..<18)
    var clock = 1
    var eqOn = false, eqBypass = false, eqTarget = 1, profile = ""   // eqBypass is no longer used; kept so older files still open
    var pflPair = 1                                 // where PFL and Listen are heard
    var version = 3
    // Optional because files saved before plug-ins existed don't have them.
    private(set) var insertStore: [[Insert]]?
    private var bufferStore: Int?
    private var monoOutStore: [Bool]?
    var monoOut: [Bool] { get { monoOutStore ?? [false, false, false, false] } set { monoOutStore = newValue } }   // split inputs only
    /// DAW channel (from 0) carrying the right side of a mono input whose plug-ins have stereo output.
    static let wideReturn = [2, 3, 8, 9]
    /// A mono input with plug-ins and stereo output.
    func wide(_ ch: Int) -> Bool { !links[ch / 2] && !monoOut[ch] && inserts[ch].contains { !$0.off } }
    var inserts: [[Insert]] { get { insertStore ?? [[], [], [], []] } set { insertStore = newValue } }   // per input 1-4
    var buffer: Int { get { bufferStore ?? 64 } set { bufferStore = newValue } }
    /// A linked pair shares the chain of its left channel.
    func chainLeader(_ ch: Int) -> Int { links[ch / 2] ? ch / 2 * 2 : ch }
    /// Whether an input pair (0 or 1) has plug-ins switched on. Its processed signal returns on DAW 5/6 or 7/8.
    func plugged(_ pair: Int) -> Bool { (pair * 2...pair * 2 + 1).contains { chainLeader($0) == $0 && inserts[$0].contains { !$0.off } } }
    /// Strips whose DAW channels are carrying the app's own audio.
    func reserved(_ strip: Int) -> Bool { eqOn && strip >= 16 || (10..<14).contains(strip) && plugged((strip - 10) / 2)
        || strip / 2 == 4 && (wide(0) || wide(1)) || strip / 2 == 7 && (wide(2) || wide(3)) }

    init() { for (i, n) in ["Monitors", "HP 2", "S/PDIF", "Mix 4"].enumerated() { mixes[i * 2].name = n } }

    // MARK: Reading older files

    private struct V2: Decodable {
        struct Out: Decodable { var volume: Double; var mute: Bool }
        var synced: Bool, outputs: [Out], mixes: [[Strip]], links: [Bool], names: [String]
        var hiZ: [Bool], pad: [Bool], hiGain: [Bool], capture: [Int], clock: Int, eqOn: Bool, eqBypass: Bool, profile: String
    }
    static func load(_ data: Data) -> Settings? {
        let d = JSONDecoder()
        if let s = try? d.decode(Settings.self, from: data) { return s.valid ? s : nil }
        guard let o = try? d.decode(V2.self, from: data), o.mixes.count == 3, o.outputs.count == 3 else { return nil }
        var s = Settings()
        s.synced = o.synced; s.links = o.links; s.names = o.names; s.hiZ = o.hiZ; s.pad = o.pad; s.hiGain = o.hiGain
        s.capture = o.capture; s.clock = o.clock; s.eqOn = o.eqOn; s.eqBypass = o.eqBypass; s.profile = o.profile
        for i in 0..<3 { s.mixes[i * 2].strips = o.mixes[i]; s.trim[i] = o.outputs[i].volume }
        for i in 0..<2 where o.outputs[i].mute { s.out[i * 2] = .muted; s.out[i * 2 + 1] = .muted }
        s.spdifMute = o.outputs[2].mute
        return s.valid ? s : nil
    }
    private var valid: Bool {
        mixes.count == 8 && mixes.allSatisfy { $0.strips.count == 18 } && stereo.count == 4 && route.count == 6 && trim.count == 3 && out.count == 4
            && links.count == 9 && names.count == 18 && hiZ.count == 2 && pad.count == 2 && hiGain.count == 2 && capture.count == 6
            && (route + capture).allSatisfy { (-1...25).contains($0) }   // anything above 25 makes the unit output noise
            && [0, 1].contains(eqTarget) && [0, 1].contains(pflPair) && [1, 2].contains(clock)
            && inserts.count == 4 && monoOut.count == 4 && inserts.allSatisfy { $0.count <= 4 } && [32, 64, 128, 256].contains(buffer)
    }

    // MARK: Names

    func name(_ strip: Int) -> String {
        let i = links[strip / 2] ? strip / 2 * 2 : strip
        if !names[i].isEmpty { return names[i] }
        let linked = links[i / 2]
        func label(_ b: String, _ n: Int) -> String { linked ? "\(b) \(n)/\(n + 1)" : "\(b) \(n)" }
        return i < 4 ? label("Input", i + 1) : i < 6 ? (linked ? "S/PDIF in" : "S/PDIF in \(i - 3)") : label("DAW", i - 5)
    }
    /// Mix index for a bus: stereo mixes answer to their even entry.
    func mixIndex(_ bus: Int) -> Int { stereo[bus / 2] ? bus / 2 * 2 : bus }
    var mixTabs: [Int] { (0..<8).filter { mixIndex($0) == $0 } }
    func mixName(_ m: Int) -> String { mixes[m].name.isEmpty ? (stereo[m / 2] ? "Mix \(m + 1)/\(m + 2)" : "Mix \(m + 1)") : mixes[m].name }
    func sourceName(_ s: Int) -> String {
        switch s {
        case 0..<12: return "DAW \(s + 1)"
        case 12..<16: return "Input \(s - 11)"
        case 16..<18: return "S/PDIF in \(s - 15)"
        case 18...25: let b = s - 18; return mixName(mixIndex(b)) + " mix" + (stereo[b / 2] ? (b % 2 == 0 ? " L" : " R") : "")
        default: return "Off"
        }
    }
    func pairName(_ l: Int, _ r: Int) -> String {
        if l == -1 && r == -1 { return "Off" }
        guard l % 2 == 0, r == l + 1 else { return "\(sourceName(l)) | \(sourceName(r))" }
        switch l {
        case 0..<12: return "DAW \(l + 1)/\(l + 2)"
        case 12..<16: return "Input \(l - 11)/\(l - 10)"
        case 16: return "S/PDIF in"
        default: return stereo[(l - 18) / 2] ? mixName(l - 18) + " mix" : "\(sourceName(l)) | \(sourceName(r))"
        }
    }

    // MARK: Signal maths

    mutating func centre(_ ch: Int) { for m in 0..<8 { mixes[m].strips[ch].pan = 0 } }

    /// Gain in dB from a strip to a mix bus, or nil when off.
    /// `live` holds the inputs playing through plug-ins; the right side of a wide one uses its return's strip.
    func gain(bus: Int, strip i: Int, live: Set<Int> = []) -> Double? {
        let right = Settings.wideReturn.firstIndex(of: i - 6).flatMap { wide($0) && live.contains($0) ? $0 : nil }
        let isWide = right != nil || i < 4 && wide(i) && live.contains(i)
        let m = mixes[mixIndex(bus)], st = m.strips[right ?? i]
        if right == nil && reserved(i) { return nil }               // the app's own returns must never be mixed in twice or feed back
        guard !m.mute, !st.mute, st.level > -100, m.level > -100, st.solo || !m.strips.contains(where: \.solo) else { return nil }
        let l = 1 - max(0, st.pan), r = 1 + min(0, st.pan), left = isWide ? right == nil : i % 2 == 0, paired = isWide || links[i / 2]
        var k: Double
        if stereo[bus / 2] {
            let kl = paired ? (left ? l : 0) : l, kr = paired ? (left ? 0 : r) : r
            k = sums(bus / 2) ? (kl + kr) / 2 : bus % 2 == 0 ? kl : kr
        } else { k = paired ? (left ? l : r) : 1 }
        k = max(k, 0)
        return k > 0.001 ? max(-127, min(6, st.level + m.level + 20 * log10(k))) : nil
    }
    /// Mono sums a stereo mix that feeds a monitor-controlled output.
    func sums(_ pair: Int) -> Bool { mon.mono && (0..<4).contains { out[$0] == .controlled && route[$0] >= 18 && (route[$0] - 18) / 2 == pair } }
    /// Volume in dB for a physical output, or nil when muted.
    func volume(_ o: Int) -> Double? {
        if o >= 4 { return spdifMute ? nil : trim[2] }
        switch out[o] {
        case .muted: return nil
        case .fixed: return 0
        case .controlled:
            if mon.mute || (o % 2 == 0 ? mon.muteL : mon.muteR) { return nil }
            return min(0, trim[o / 2] + mon.level - (mon.dim ? Settings.dimAmount : 0))
        }
    }
    /// Channels turned up in a mix, for the output cards.
    func contents(_ m: Int) -> [String] {
        (0..<18).filter { i in !reserved(i) && (m..<(stereo[m / 2] ? m + 2 : m + 1)).contains { gain(bus: $0, strip: i) != nil } }
            .map(name).reduce(into: []) { if $0.last != $1 { $0.append($1) } }
    }
}
