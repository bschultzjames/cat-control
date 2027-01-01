// Checks the routing and level maths. Run: swiftc Sources/Settings.swift tests/main.swift -o build/obj/t && build/obj/t
import Foundation
var bad = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", n); if !ok { bad += 1 } }
func near(_ a: Double?, _ b: Double) -> Bool { a.map { abs($0 - b) < 0.05 } ?? false }
var s = Settings()
check("DAW 1/2 stays stereo", near(s.gain(bus: 0, strip: 6), 0) && s.gain(bus: 1, strip: 6) == nil && near(s.gain(bus: 1, strip: 7), 0))
s.mixes[0].level = -6; check("mix fader adds to channel", near(s.gain(bus: 0, strip: 6), -6)); s.mixes[0].level = 0
s.mixes[0].mute = true; check("mix mute", s.gain(bus: 0, strip: 6) == nil); s.mixes[0].mute = false
s.mixes[0].strips[2].level = 0; s.mixes[0].strips[3].level = 0; s.mixes[0].strips[2].solo = true; s.mixes[0].strips[3].solo = true
check("solo silences others in this mix only", s.gain(bus: 0, strip: 6) == nil && near(s.gain(bus: 0, strip: 2), 0) && near(s.gain(bus: 2, strip: 6), 0))
s = Settings(); s.mixes[0].strips[6].pan = -1; s.mixes[0].strips[7].pan = -1
check("stereo pan hard left mutes right", near(s.gain(bus: 0, strip: 6), 0) && s.gain(bus: 1, strip: 7) == nil)
s = Settings(); s.mon.mono = true
check("mono sums L+R at -6 dB to both sides", near(s.gain(bus: 0, strip: 6), -6.02) && near(s.gain(bus: 1, strip: 6), -6.02) && near(s.gain(bus: 0, strip: 7), -6.02))
check("mono leaves S/PDIF mix alone", s.gain(bus: 5, strip: 6) == nil)
s = Settings(); s.stereo[3] = false; s.mixes[7] = Mix(); s.mixes[7].strips[4].level = -3; s.links[2] = false
check("mono mixes are independent", near(s.gain(bus: 7, strip: 4), -3) && s.gain(bus: 6, strip: 4) == nil && near(s.gain(bus: 6, strip: 6), 0) && near(s.gain(bus: 6, strip: 7), 0))
s = Settings(); s.mixes[2].strips[16].level = 0; s.mixes[2].strips[17].level = 0
check("DAW 11/12 usable with EQ off", near(s.gain(bus: 2, strip: 16), 0)); s.eqOn = true
check("EQ return never enters a mix", s.gain(bus: 2, strip: 16) == nil && s.gain(bus: 3, strip: 17) == nil)
s = Settings(); s.trim = [-10, 0, -5]; s.mon.level = -5; s.out = [.controlled, .muted, .fixed, .controlled]
check("output states", near(s.volume(0), -15) && s.volume(1) == nil && near(s.volume(2), 0) && near(s.volume(3), -5) && near(s.volume(4), -5))
s.mon.dim = true; check("dim is 18 dB, fixed and digital unaffected", near(s.volume(0), -33) && near(s.volume(2), 0) && near(s.volume(4), -5))
s.mon.muteR = true; check("mute R", s.volume(3) == nil && s.volume(0) != nil)
s.mon.mute = true; check("mute spares fixed outputs", s.volume(0) == nil && s.volume(2) != nil)
check("save and reload", Settings.load(try! JSONEncoder().encode(s)) == s)
s = Settings(); check("output cards list each pair once", s.contents(0) == ["DAW 1/2"])
s.route[0] = 27; check("rejects unsafe source numbers", Settings.load(try! JSONEncoder().encode(s)) == nil)
s = Settings()
let old = String(data: try! JSONEncoder().encode(s), encoding: .utf8)!
check("files from before plug-ins still load", !old.contains("insertStore") && Settings.load(Data(old.utf8)) == s)
s.mixes[0].strips[12].level = 0; s.mixes[0].strips[13].level = 0
check("DAW 7/8 usable without plug-ins", near(s.gain(bus: 0, strip: 12), 0))
s.inserts[2] = [Insert(type: 1, sub: 2, man: 3, name: "x", state: Data([1, 2]))]
check("DAW 7/8 reserved by plug-ins on Input 3/4 only", s.gain(bus: 0, strip: 12) == nil && s.gain(bus: 0, strip: 13) == nil && !s.reserved(10) && s.plugged(1) && !s.plugged(0))
check("plug-ins save and reload", Settings.load(try! JSONEncoder().encode(s)) == s)
s.inserts[2][0].off = true; check("switched-off plug-ins free the channel", near(s.gain(bus: 0, strip: 12), 0))
s.inserts[3] = [Insert(type: 1, sub: 2, man: 3, name: "y")]; check("linked pair ignores the right chain", !s.plugged(1)); s.links[1] = false; check("unlinked right chain counts", s.plugged(1))
s = Settings(); s.links[1] = false; s.inserts[2] = [Insert(type: 1, sub: 2, man: 3, name: "x")]
s.mixes[0].strips[2].level = -3
check("mono in, stereo out: left return to left only", near(s.gain(bus: 0, strip: 2, live: [2]), -3) && s.gain(bus: 1, strip: 2, live: [2]) == nil)
check("mono in, stereo out: right return to right only", s.gain(bus: 0, strip: 14, live: [2]) == nil && near(s.gain(bus: 1, strip: 14, live: [2]), -3))
check("not running yet: direct input to both sides", near(s.gain(bus: 0, strip: 2), -3) && near(s.gain(bus: 1, strip: 2), -3) && s.gain(bus: 1, strip: 14) == nil)
s.mixes[0].strips[2].mute = true; check("mute covers both sides", s.gain(bus: 0, strip: 2, live: [2]) == nil && s.gain(bus: 1, strip: 14, live: [2]) == nil); s.mixes[0].strips[2].mute = false
s.mon.mono = true; check("mono button sums both sides", near(s.gain(bus: 0, strip: 14, live: [2]), -9.02) && near(s.gain(bus: 1, strip: 2, live: [2]), -9.02)); s.mon.mono = false
check("only DAW 7-10 reserved", s.reserved(12) && s.reserved(14) && !s.reserved(8) && !s.reserved(10) && s.contents(0) == ["Input 3", "DAW 1/2"])
s.monoOut[2] = true; check("mono output frees DAW 9/10 and reaches both sides", !s.reserved(14) && near(s.gain(bus: 1, strip: 2, live: [2]), -3))
check("channel choice saves and reloads", Settings.load(try! JSONEncoder().encode(s)) == s)
exit(bad == 0 ? 0 : 1)
