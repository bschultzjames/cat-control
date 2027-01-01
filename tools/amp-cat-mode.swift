// Draws Amp Cat mode: Sherlock in the back of the amp. Usage: swift amp-cat-mode.swift out.png light [asleep]
import SwiftUI
let light = CommandLine.arguments.contains("light"), asleep = CommandLine.arguments.contains("asleep")
let sp = CGColorSpace(name: CGColorSpace.sRGB)!
func c(_ h: Int, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: CGFloat(h >> 16 & 255)/255, green: CGFloat(h >> 8 & 255)/255, blue: CGFloat(h & 255)/255, alpha: a) }
func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
let g = CGContext(data: nil, width: 1320, height: 660, bitsPerComponent: 8, bytesPerRow: 0, space: sp, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
g.translateBy(x: 0, y: 660); g.scaleBy(x: 1, y: -1); g.setLineCap(.round); g.setLineJoin(.round)
let ink = c(0x141414), white = c(0xFAF8F3)
let back = light ? ink : white, fur = light ? white : ink, mark = light ? ink : white
let tile = CGPath(roundedRect: CGRect(x: 0, y: 0, width: 1320, height: 660), cornerWidth: 32, cornerHeight: 32, transform: nil)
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
for (x, y) in [(52.0, 52.0), (1268, 52), (52, 608), (1268, 608)] { screw(x, y) }
// the opening in the back
let hole = path { $0.move(to: p(44, 170)); $0.addLine(to: p(120, 170)); $0.addLine(to: p(140, 92)); $0.addLine(to: p(1180, 92)); $0.addLine(to: p(1200, 170)); $0.addLine(to: p(1276, 170)); $0.addLine(to: p(1276, 510)); $0.addLine(to: p(1200, 510)); $0.addLine(to: p(1180, 600)); $0.addLine(to: p(140, 600)); $0.addLine(to: p(120, 510)); $0.addLine(to: p(44, 510)); $0.closeSubpath() }
fill(hole, ink)
g.saveGState(); g.addPath(hole); g.clip()
// speaker
for (d, k) in [(760.0, 0x2C2C2E), (660, 0x8E9196), (580, 0xC3C6CA)] { g.setFillColor(c(k)); g.fillEllipse(in: CGRect(x: 660 - d/2, y: 400 - d/2, width: d, height: d)) }
// power tubes, lit while the mode is working: EL84s, as in an AC15. EL34 and 6L6GC are here too
enum Kind { case el84, el34, sixL6 }
let lit = !asleep
func bar(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ k: CGColor, _ r: CGFloat = 0) { g.addPath(CGPath(roundedRect: CGRect(x: x - w/2, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)); g.setFillColor(k); g.fillPath() }
/// A cylinder's light: dark at the edges, bright left of centre.
func metal(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ dark: Int, _ bright: Int) {
    g.saveGState(); g.clip(to: CGRect(x: x - w/2, y: y, width: w, height: h))
    let gr = CGGradient(colorsSpace: sp, colors: [c(dark), c(bright), c(dark)] as CFArray, locations: [0, 0.35, 1])!
    g.drawLinearGradient(gr, start: p(x - w/2, 0), end: p(x + w/2, 0), options: []); g.restoreGState()
}
func glow(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ a: CGFloat) {
    guard lit else { return }
    let gr = CGGradient(colorsSpace: sp, colors: [c(0xFF8A1E, a), c(0xFF7A10, a * 0.35), c(0xFF6A00, 0)] as CFArray, locations: [0, 0.45, 1])!
    g.drawRadialGradient(gr, startCenter: p(x, y), startRadius: 0, endCenter: p(x, y), endRadius: r, options: [])
}
func tube(_ x: CGFloat, _ kind: Kind) {
    let (w, top, dome): (CGFloat, CGFloat, CGFloat) = kind == .el84 ? (94, 226, 40) : kind == .el34 ? (104, 196, 46) : (126, 226, 40)
    let octal = kind != .el84, floor: CGFloat = 566, glassEnd: CGFloat = octal ? 496 : 532
    glow(x, (top + glassEnd) / 2 + 20, w * 1.55, 0.5)
    let l = x - w/2, r = x + w/2, inset: CGFloat = octal ? 8 : 3
    let glass = path {
        $0.move(to: p(l + inset, glassEnd)); $0.addQuadCurve(to: p(l, glassEnd - 34), control: p(l, glassEnd - 12)); $0.addLine(to: p(l, top + dome))
        $0.addCurve(to: p(x, top), control1: p(l, top + dome * 0.35), control2: p(x - w * 0.3, top)); $0.addCurve(to: p(r, top + dome), control1: p(x + w * 0.3, top), control2: p(r, top + dome * 0.35))
        $0.addLine(to: p(r, glassEnd - 34)); $0.addQuadCurve(to: p(r - inset, glassEnd), control: p(r, glassEnd - 12)); $0.closeSubpath()
    }
    if kind == .el84 { fill(path { $0.move(to: p(x - 7, top + 4)); $0.addQuadCurve(to: p(x, top - 20), control: p(x - 5, top - 8)); $0.addQuadCurve(to: p(x + 7, top + 4), control: p(x + 5, top - 8)); $0.closeSubpath() }, c(0xB9C0C7)) }   // sealed tip
    fill(glass, c(0x20252B)); g.saveGState(); g.addPath(glass); g.clip()
    // silver getter flash inside the dome
    let flash = CGGradient(colorsSpace: sp, colors: [c(0xE4E8EC), c(0x8B939B, 0.9), c(0x8B939B, 0)] as CFArray, locations: [0, 0.55, 1])!
    g.drawLinearGradient(flash, start: p(x, top), end: p(x, top + dome * 1.25), options: [])
    // plate between two mica spacers
    let pt = top + dome * 1.25 + 14, pb = glassEnd - (octal ? 42 : 34), pw = w * (kind == .el84 ? 0.60 : kind == .el34 ? 0.56 : 0.66)
    for dx in [-0.3, 0.3] { bar(x + w * dx, pt - 14, 4, pb - pt + 40, c(0x9AA1A8)) }
    glow(x, pb + 10, w * 0.62, 1); glow(x, pt - 6, w * 0.42, 0.9)
    if lit { bar(x, pt - 13, pw * 0.34, 12, c(0xFFC46B), 3); bar(x, pb + 3, pw * 0.44, 15, c(0xFFB04A), 3) }
    metal(x, pt, pw, pb - pt, 0x33373B, 0x8C939A)
    let seam = c(0x1D2023)
    switch kind {
    case .el84:                                                           // ribbed plate with a centre seam
        for dx in [-0.26, 0.26] { bar(x + pw * dx, pt, 4, pb - pt, seam) }
        var y = pt + 16; while y < pb - 10 { bar(x, y, pw * 0.34, 5, seam); y += 18 }
    case .el34:                                                           // side wings and a round window
        bar(x - pw/2 - 4, pt + 6, 8, pb - pt - 12, c(0x6D747B)); bar(x + pw/2 + 4, pt + 6, 8, pb - pt - 12, c(0x6D747B))
        for dx in [-0.2, 0.2] { bar(x + pw * dx, pt, 4, pb - pt, seam) }
        for f in [0.28, 0.72] { let y = pt + (pb - pt) * f; g.setFillColor(lit ? c(0xFF9A2E) : seam); g.fillEllipse(in: CGRect(x: x - 7, y: y - 7, width: 14, height: 14)) }
    case .sixL6:                                                          // wide plate with a tall slot
        for dx in [-0.34, 0.34] { bar(x + pw * dx, pt, 5, pb - pt, seam) }
        bar(x, pt + 22, 16, pb - pt - 44, seam, 8); if lit { bar(x, pt + 28, 7, pb - pt - 56, c(0xFF9A2E), 3.5) }
    }
    bar(x, pt - 5, w * 0.84, 6, c(0xDDD8CC)); bar(x, pb - 1, w * 0.84, 6, c(0xDDD8CC))
    if lit { g.setFillColor(c(0xFF9A3C, 0.10)); g.fill(CGRect(x: l, y: top, width: w, height: glassEnd - top)) }
    g.restoreGState()
    // reflections
    g.setStrokeColor(c(0xFFFFFF, 0.55)); g.setLineWidth(6); g.addPath(path { $0.move(to: p(l + 12, top + dome + 14)); $0.addLine(to: p(l + 12, glassEnd - 70)) }); g.strokePath()
    g.addPath(glass); g.setStrokeColor(c(0xC9D1D8, 0.85)); g.setLineWidth(4); g.strokePath()
    if octal {                                                            // bakelite base
        let bw = w * (kind == .el34 ? 0.98 : 0.86)
        metal(x, glassEnd - 8, bw, floor - glassEnd + 8, kind == .el34 ? 0x2A1A12 : 0x0C0C0D, kind == .el34 ? 0x6B4630 : 0x4A4A4E)
        bar(x, glassEnd - 8, bw, 5, c(kind == .el34 ? 0x8A6044 : 0x6A6A6E))
    } else {                                                              // bare pins into the socket
        for k in -3...3 { bar(x + CGFloat(k) * 12, glassEnd - 2, 3.5, 20, c(0xC9CED3)) }
    }
    bar(x, floor - 16, w * 1.08, 40, c(0x2B2B2E), 4); bar(x, floor - 16, w * 1.08, 5, c(0x77797D), 2)
}
for x in [168.0, 292, 1028, 1152] { tube(x, .el84) }
g.translateBy(x: 660 - 512 * 0.84, y: 104 - 178 * 0.84); g.scaleBy(x: 0.84, y: 0.84)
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
let cable = path { $0.move(to: p(1340, 440)); $0.addCurve(to: p(1090, 680), control1: p(1190, 470), control2: p(1190, 590)) }
for (k, w) in [(0x8E1422, 30.0), (0xD3182F, 20)] { g.addPath(cable); g.setStrokeColor(c(k)); g.setLineWidth(w); g.strokePath() }
// name plate
let plate = CGPath(roundedRect: CGRect(x: 380, y: 18, width: 560, height: 58), cornerWidth: 8, cornerHeight: 8, transform: nil); fill(plate, ink)
NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: true)
let t = NSAttributedString(string: "AMP CAT HEADPHONE MODE", attributes: [.font: NSFont.systemFont(ofSize: 34, weight: .heavy), .foregroundColor: NSColor(cgColor: c(0xEFE3C4))!, .kern: 2]); t.draw(at: p(661 - t.size().width / 2, 47 - t.size().height / 2))
try! NSBitmapImageRep(cgImage: g.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
