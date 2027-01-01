// Draws Sherlock, the Amp Cat, looking out of the back of a speaker cabinet. Usage: swift tools/icon.swift Resources/icon.png light
import SwiftUI
let light = CommandLine.arguments.contains("light"), asleep = CommandLine.arguments.contains("asleep")
let sp = CGColorSpace(name: CGColorSpace.sRGB)!
func c(_ h: Int, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: CGFloat(h >> 16 & 255)/255, green: CGFloat(h >> 8 & 255)/255, blue: CGFloat(h & 255)/255, alpha: a) }
func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
let g = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0, space: sp, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
g.translateBy(x: 0, y: 1024); g.scaleBy(x: 1, y: -1); g.setLineCap(.round); g.setLineJoin(.round)
let ink = c(0x141414), white = c(0xFAF8F3)
let back = light ? ink : white, fur = light ? white : ink, mark = light ? ink : white
let tile = RoundedRectangle(cornerRadius: 190, style: .continuous).path(in: CGRect(x: 100, y: 100, width: 824, height: 824)).cgPath
g.saveGState(); g.setShadow(offset: CGSize(width: 0, height: -12), blur: 26, color: c(0, 0.35)); g.addPath(tile); g.setFillColor(c(0xEFE3C4)); g.fillPath(); g.restoreGState()
g.addPath(tile); g.clip()
/// Left half of a shape from top centre to bottom centre, mirrored to make the whole.
typealias Seg = (CGPoint, CGPoint?, CGPoint?)
func sym(_ start: CGPoint, _ s: [Seg]) -> CGPath {
    let q = CGMutablePath(); q.move(to: start)
    for (e, a, b) in s { if let a, let b { q.addCurve(to: e, control1: a, control2: b) } else if let a { q.addQuadCurve(to: e, control: a) } else { q.addLine(to: e) } }
    func m(_ v: CGPoint) -> CGPoint { p(1024 - v.x, v.y) }
    let pts = [start] + s.map(\.0)
    for i in stride(from: s.count - 1, through: 0, by: -1) { let (_, a, b) = s[i], e = m(pts[i]); if let a, let b { q.addCurve(to: e, control1: m(b), control2: m(a)) } else if let a { q.addQuadCurve(to: e, control: m(a)) } else { q.addLine(to: e) } }
    q.closeSubpath(); return q
}
func fill(_ q: CGPath, _ k: CGColor) { g.addPath(q); g.setFillColor(k); g.fillPath() }
func both(_ f: () -> Void) { f(); g.saveGState(); g.translateBy(x: 1024, y: 0); g.scaleBy(x: -1, y: 1); f(); g.restoreGState() }
func path(_ f: (CGMutablePath) -> Void) -> CGPath { let q = CGMutablePath(); f(q); return q }

// the cabinet
fill(tile, c(0xEFE3C4))
func screw(_ x: CGFloat, _ y: CGFloat) {
    g.setFillColor(c(0x8F6F2C)); g.fillEllipse(in: CGRect(x: x - 22, y: y - 22, width: 44, height: 44))
    g.setFillColor(c(0xD9B45A)); g.fillEllipse(in: CGRect(x: x - 16, y: y - 16, width: 32, height: 32))
    g.setStrokeColor(c(0x5E481A)); g.setLineWidth(5); g.move(to: p(x - 8, y)); g.addLine(to: p(x + 8, y)); g.move(to: p(x, y - 8)); g.addLine(to: p(x, y + 8)); g.strokePath()
}
for (x, y) in [(222.0, 206.0), (802, 206), (222, 850), (512, 866)] { screw(x, y) }
// the opening in the back
let hole = path { $0.move(to: p(164, 340)); $0.addLine(to: p(196, 340)); $0.addLine(to: p(212, 262)); $0.addLine(to: p(812, 262)); $0.addLine(to: p(828, 340)); $0.addLine(to: p(860, 340)); $0.addLine(to: p(860, 722)); $0.addLine(to: p(828, 722)); $0.addLine(to: p(812, 800)); $0.addLine(to: p(212, 800)); $0.addLine(to: p(196, 722)); $0.addLine(to: p(164, 722)); $0.closeSubpath() }
fill(hole, ink)
g.saveGState(); g.addPath(hole); g.clip()
// speaker
for (d, k) in [(640.0, 0x3A3A3C), (560, 0x8E9196), (490, 0xC3C6CA)] { g.setFillColor(c(k)); g.fillEllipse(in: CGRect(x: 512 - d/2, y: 560 - d/2, width: d, height: d)) }
g.translateBy(x: 512 - 512 * 0.86, y: 276 - 178 * 0.86); g.scaleBy(x: 0.86, y: 0.86)
// body and ruff
fill(sym(p(512, 700), [(p(250, 770), p(360, 690), p(300, 710)), (p(150, 1000), p(190, 830), p(160, 910)), (p(512, 1000), nil, nil)]), fur)
// head with ears and cheek tufts, in one piece
let head = sym(p(512, 322), [
    (p(432, 330), p(480, 322), p(456, 324)),
    (p(206, 178), p(376, 244), p(296, 190)),          // ear, inner edge to tip
    (p(216, 470), p(164, 262), p(170, 380)),          // ear, outer edge
    (p(190, 590), p(198, 506), p(190, 548)),          // smooth cheek
    (p(512, 824), p(190, 744), p(340, 824))])
g.addPath(head); g.setStrokeColor(back); g.setLineWidth(light ? 0 : 20); if !light { g.strokePath() }
if light { g.addPath(head); g.setStrokeColor(ink); g.setLineWidth(20); g.strokePath() }
fill(head, fur)
if light {
    // gray cap: the blaze comes to a point below it, with white stripes on top
    g.saveGState(); g.addPath(head); g.clip()
    both { fill(path { $0.move(to: p(513, 180)); $0.addLine(to: p(513, 412)); $0.addCurve(to: p(452, 560), control1: p(506, 462), control2: p(480, 516)); $0.addCurve(to: p(300, 668), control1: p(420, 640), control2: p(360, 672)); $0.addCurve(to: p(120, 560), control1: p(230, 664), control2: p(170, 620)); $0.addLine(to: p(120, 180)); $0.closeSubpath() }, c(0x8C8A88)) }
    both { for (x, h, t) in [(488.0, 88.0, -2.0), (455, 66, -10)] { fill(path { $0.move(to: p(x - 11, 300)); $0.addLine(to: p(x + 11, 300)); $0.addQuadCurve(to: p(x + t, 322 + h), control: p(x + 9, 322 + h * 0.6)); $0.addQuadCurve(to: p(x - 11, 300), control: p(x - 14, 322 + h * 0.6)) }, white) } }
    g.restoreGState()
    g.addPath(head); g.setStrokeColor(ink); g.setLineWidth(5); g.strokePath() // clean edge against the black
} else {
    // white blaze and muzzle
    fill(sym(p(512, 392), [(p(470, 560), p(506, 450), p(492, 516)), (p(338, 690), p(440, 622), p(352, 620)), (p(512, 776), p(336, 752), p(430, 776))]), mark)
    fill(sym(p(512, 846), [(p(392, 826), p(460, 850), p(420, 842)), (p(372, 872), p(392, 852), nil), (p(404, 874), nil, nil), (p(398, 930), p(408, 900), nil), (p(440, 912), nil, nil), (p(512, 1000), p(470, 960), nil)]), mark)
}
// ear tufts
both { fill(path { $0.move(to: p(238, 232)); $0.addCurve(to: p(246, 430), control1: p(204, 292), control2: p(212, 372)); $0.addQuadCurve(to: p(284, 366), control: p(256, 392)); $0.addQuadCurve(to: p(294, 402), control: p(284, 384)); $0.addQuadCurve(to: p(356, 334), control: p(316, 356)); $0.addCurve(to: p(238, 232), control1: p(326, 284), control2: p(286, 250)) }, light ? c(0xF6D9D5) : mark) }
// eyes: shut, or heavy-lidded
if asleep {
    g.setStrokeColor(mark); g.setLineWidth(18)
    both { g.addPath(path { $0.move(to: p(296, 556)); $0.addQuadCurve(to: p(432, 580), control: p(356, 622)) }); g.strokePath() }
} else { both {
    let eye = path { $0.move(to: p(282, 510)); $0.addCurve(to: p(450, 566), control1: p(340, 500), control2: p(412, 526)); $0.addCurve(to: p(364, 626), control1: p(436, 608), control2: p(404, 628)); $0.addCurve(to: p(282, 510), control1: p(312, 624), control2: p(282, 572)) }
    fill(eye, c(0x4FA8E8))                            // ragdoll blue
    g.saveGState(); g.addPath(eye); g.clip()
    g.setFillColor(ink); g.fillEllipse(in: CGRect(x: 328, y: 504, width: 76, height: 104))
    g.setFillColor(white); g.fillEllipse(in: CGRect(x: 376, y: 538, width: 24, height: 24)); g.restoreGState()
    g.addPath(eye); g.setStrokeColor(ink); g.setLineWidth(14); g.strokePath()
} }
// nose, mouth, whiskers
let face = ink
fill(path { $0.move(to: p(474, 654)); $0.addQuadCurve(to: p(550, 654), control: p(512, 640)); $0.addQuadCurve(to: p(512, 694), control: p(546, 682)); $0.addQuadCurve(to: p(474, 654), control: p(478, 682)) }, light ? c(0xE88C8C) : face)
g.setStrokeColor(face); g.setLineWidth(11)
g.addPath(path { $0.move(to: p(512, 692)); $0.addLine(to: p(512, 714)); $0.move(to: p(440, 744)); $0.addQuadCurve(to: p(512, 714), control: p(470, 716)); $0.addQuadCurve(to: p(584, 744), control: p(554, 716)) }); g.strokePath()
g.restoreGState()
g.addPath(hole); g.setStrokeColor(c(0xB7A067)); g.setLineWidth(12); g.strokePath()
// a red cable across the corner
let cable = path { $0.move(to: p(960, 640)); $0.addCurve(to: p(690, 960), control1: p(800, 690), control2: p(800, 830)) }
for (k, w) in [(0x8E1422, 30.0), (0xD3182F, 20)] { g.addPath(cable); g.setStrokeColor(c(k)); g.setLineWidth(w); g.strokePath() }
try! NSBitmapImageRep(cgImage: g.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
