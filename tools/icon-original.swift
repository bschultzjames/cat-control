// Draws the app icon: a hooded rogue in scarlet, wearing headphones. Usage: icon out.png
import AppKit
let S = 1024.0
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let g = NSGraphicsContext.current!.cgContext
g.translateBy(x: 0, y: S); g.scaleBy(x: 1, y: -1)               // y points down
func col(_ h: Int, _ a: Double = 1) -> CGColor { CGColor(red: Double(h >> 16 & 255)/255, green: Double(h >> 8 & 255)/255, blue: Double(h & 255)/255, alpha: a) }
func P(_ x: Double, _ y: Double) -> CGPoint { .init(x: x, y: y) }
func grad(_ p: CGPath, _ a: Int, _ b: Int, _ s: CGPoint, _ e: CGPoint) {
    g.saveGState(); g.addPath(p); g.clip()
    g.drawLinearGradient(CGGradient(colorsSpace: nil, colors: [col(a), col(b)] as CFArray, locations: [0, 1])!, start: s, end: e, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    g.restoreGState()
}
/// Builds a left half and mirrors it about x = 512.
func sym(_ start: CGPoint, _ c: [(CGPoint, CGPoint, CGPoint)]) -> CGPath {
    let p = CGMutablePath(); p.move(to: start)
    for (a, b, e) in c { p.addCurve(to: e, control1: a, control2: b) }
    let m = { (q: CGPoint) in P(1024 - q.x, q.y) }
    var pts = [start] + c.map { $0.2 }; pts.removeLast()
    for (i, (a, b, _)) in c.enumerated().reversed() { p.addCurve(to: m(pts[i]), control1: m(b), control2: m(a)) }
    p.closeSubpath(); return p
}
let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
grad(tile, 0x3a1016, 0x0c0507, P(512, 100), P(512, 924))
g.addPath(tile); g.clip()
// cloak
grad(sym(P(512, 640), [(P(380, 660), P(200, 720), P(150, 940)), (P(150, 940), P(300, 940), P(512, 940))]), 0xa3121f, 0x4d0710, P(512, 660), P(512, 924))
// headband behind the hood's edge, then hood with a pointed peak
let hood = sym(P(512, 176), [(P(440, 214), P(290, 290), P(270, 500)), (P(258, 640), P(330, 760), P(512, 850))])
grad(hood, 0xff3b3f, 0x9c0f1c, P(400, 190), P(620, 850))
let opening = sym(P(512, 316), [(P(420, 340), P(352, 420), P(350, 530)), (P(350, 650), P(420, 730), P(512, 790))])
grad(opening, 0x080304, 0x1d080b, P(512, 316), P(512, 790))
// lower face and mask
g.saveGState(); g.addPath(opening); g.clip()
grad(sym(P(512, 470), [(P(440, 470), P(392, 500), P(392, 560)), (P(396, 660), P(450, 730), P(512, 770))]), 0xd9a184, 0x8f5a48, P(400, 480), P(600, 760))
grad(sym(P(512, 596), [(P(460, 580), P(420, 590), P(370, 600)), (P(380, 700), P(440, 780), P(512, 800))]), 0xc81828, 0x65091a, P(420, 590), P(580, 790))
grad(CGPath(rect: CGRect(x: 340, y: 300, width: 344, height: 200), transform: nil), 0x080304, 0x1a0709, P(512, 420), P(512, 500))
g.restoreGState()
// narrowed eyes
for m in [1.0, -1.0] {
    let e = CGMutablePath(); func q(_ x: Double, _ y: Double) -> CGPoint { P(512 + m * x, y) }
    e.move(to: q(-104, 512)); e.addQuadCurve(to: q(-28, 556), control: q(-60, 520)); e.addQuadCurve(to: q(-104, 512), control: q(-84, 562)); e.closeSubpath()
    g.saveGState(); g.setShadow(offset: .zero, blur: 26, color: col(0xffd35a)); g.setFillColor(col(0xffe9a8)); g.addPath(e); g.fillPath(); g.restoreGState()
}
// headphones over the hood
let band = CGMutablePath(); band.move(to: P(256, 540)); band.addCurve(to: P(768, 540), control1: P(236, 130), control2: P(788, 130))
g.setLineCap(.round); g.setStrokeColor(col(0x15151a)); g.setLineWidth(50); g.addPath(band); g.strokePath()
g.setStrokeColor(col(0x565a66)); g.setLineWidth(12); g.addPath(band); g.strokePath()
for x in [196.0, 726.0] {
    let cup = CGPath(roundedRect: CGRect(x: x, y: 450, width: 102, height: 212), cornerWidth: 46, cornerHeight: 46, transform: nil)
    grad(cup, 0x3b3e48, 0x101014, P(x, 450), P(x + 60, 662))
    g.setStrokeColor(col(0xff3b3f)); g.setLineWidth(9)
    g.addEllipse(in: CGRect(x: x + 23, y: 528, width: 56, height: 56)); g.strokePath()
}
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
