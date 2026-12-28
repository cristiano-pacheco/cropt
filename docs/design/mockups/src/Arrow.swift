import CoreGraphics
/// Reference implementation of design.md, "Arrow". All lengths in image pixels, y grows downwards.
enum ArrowStyle { case tapered, straight, double }
struct ArrowShape {
  var start: CGPoint, end: CGPoint
  /// The point halfway along the curve, or nil when straight.
  var middle: CGPoint? = nil
  var thickness: CGFloat
  var style = ArrowStyle.tapered

  static let headLength: CGFloat = 3.1, headHalf: CGFloat = 1.5, notch: CGFloat = 2.8
  static let neckHalf: CGFloat = 0.5, tailHalf: CGFloat = 0.16
  static let tipRadius: CGFloat = 0.08, barbRadius: CGFloat = 0.12, notchRadius: CGFloat = 0.12
  static let tipShift: CGFloat = 0.111

  private func table() -> [(p: CGPoint, s: CGFloat)] {
    let m = middle ?? CGPoint(x: (start.x+end.x)/2, y: (start.y+end.y)/2)
    let c = CGPoint(x: 2*m.x-(start.x+end.x)/2, y: 2*m.y-(start.y+end.y)/2)
    var out: [(CGPoint, CGFloat)] = [(start,0)]
    for i in 1...64 {
      let t = CGFloat(i)/64, u = 1-t
      let p = CGPoint(x: u*u*start.x+2*u*t*c.x+t*t*end.x, y: u*u*start.y+2*u*t*c.y+t*t*end.y)
      let q = out.last!; out.append((p, q.1+hypot(p.x-q.0.x,p.y-q.0.y)))
    }
    return out
  }
  var length: CGFloat { table().last!.s }
  /// Smaller than `thickness` only when the arrow is short.
  var unit: CGFloat { min(thickness, length / (style == .double ? 9 : 6)) }

  var path: CGPath {
    let path = CGMutablePath(), tab = table(), L = tab.last!.s, u = unit
    guard L > 0 else { return path }
    func at(_ s: CGFloat) -> CGPoint {
      let s = min(max(s,0),L)
      let i = max(1, tab.firstIndex { $0.s >= s } ?? 64), a = tab[i-1], b = tab[i]
      let f = b.s > a.s ? (s-a.s)/(b.s-a.s) : 0
      return CGPoint(x: a.p.x+(b.p.x-a.p.x)*f, y: a.p.y+(b.p.y-a.p.y)*f)
    }
    func dir(_ a: CGPoint, _ b: CGPoint) -> CGVector { let d = max(hypot(b.x-a.x,b.y-a.y),1e-6); return CGVector(dx:(b.x-a.x)/d,dy:(b.y-a.y)/d) }
    func side(_ s: CGFloat, _ h: CGFloat) -> CGPoint {
      let d = dir(at(s-0.5*u), at(s+0.5*u)), p = at(s); return CGPoint(x: p.x-h*d.dy, y: p.y+h*d.dx) }
    let neck = Self.neckHalf*u, tail = style == .tapered ? Self.tailHalf*u : neck
    let bodyEnd = L-(Self.notch+0.3)*u, bodyStart = style == .double ? (Self.notch+0.3)*u : tail
    func half(_ s: CGFloat) -> CGFloat { style == .tapered ? tail+(neck-tail)*s/(L-Self.notch*u) : neck }
    // Corners of a head whose point is `tip`, pointing along `d`: neck, barb, tip, barb, neck.
    func head(_ tip: CGPoint, _ d: CGVector) -> [(CGPoint, CGFloat)] {
      func pt(_ back: CGFloat,_ sd: CGFloat) -> CGPoint { CGPoint(x: tip.x-back*u*d.dx-sd*u*d.dy, y: tip.y-back*u*d.dy+sd*u*d.dx) }
      return [(pt(Self.notch,Self.neckHalf),Self.notchRadius*u),(pt(Self.headLength,Self.headHalf),Self.barbRadius*u),
              (pt(-Self.tipShift,0),Self.tipRadius*u),(pt(Self.headLength,-Self.headHalf),Self.barbRadius*u),(pt(Self.notch,-Self.neckHalf),Self.notchRadius*u)] }
    func add(_ c: [(CGPoint, CGFloat)], then next: CGPoint) {
      for (i,k) in c.enumerated() { path.addArc(tangent1End: k.0, tangent2End: i+1 < c.count ? c[i+1].0 : next, radius: k.1) } }
    let n = 24
    let ss = (0...n).map { bodyStart+(bodyEnd-bodyStart)*CGFloat($0)/CGFloat(n) }
    path.move(to: side(ss[0], half(ss[0])))
    for s in ss.dropFirst() { path.addLine(to: side(s, half(s))) }
    add(head(end, dir(at(L-0.9*Self.headLength*u), end)), then: side(ss[n], -half(ss[n])))
    for s in ss.reversed() { path.addLine(to: side(s, -half(s))) }
    if style == .double {
      add(head(start, dir(at(0.9*Self.headLength*u), start)), then: side(ss[0], half(ss[0])))
    } else {
      let p = at(bodyStart), d = dir(at(0), at(u)), a = atan2(d.dy,d.dx)
      path.addArc(center: p, radius: half(bodyStart), startAngle: a - .pi/2, endAngle: a + .pi/2, clockwise: true)
    }
    path.closeSubpath(); return path
  }
}
struct Look {
  static func luma(_ c: CGColor) -> CGFloat { let k = c.components!; return 0.299*k[0]+0.587*k[1]+0.114*k[2] }
}
/// `scale` = device pixels per image pixel. Core Graphics shadows ignore the CTM, so they need it.
func drawMark(_ path: CGPath, unit u: CGFloat, color: CGColor, ppp: CGFloat, scale: CGFloat, plain: Bool = false, in c: CGContext) {
  if !plain {
    let halo = max(0.09*u, 0.5*ppp)
    let light = Look.luma(color) > 0.75
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -0.15*u*scale), blur: 0.6*u*scale, color: CGColor(gray: 0, alpha: 0.28))
    c.setStrokeColor(light ? CGColor(srgbRed: 0.17, green: 0.17, blue: 0.19, alpha: 1) : CGColor(gray: 1, alpha: 1))
    c.setLineWidth(2*halo); c.setLineJoin(.round); c.addPath(path); c.strokePath(); c.restoreGState()
  }
  c.setFillColor(color); c.addPath(path); c.fillPath()
}
