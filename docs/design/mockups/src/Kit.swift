import AppKit
func hex(_ h: Int, _ a: CGFloat = 1) -> NSColor { NSColor(srgbRed: CGFloat(h>>16&255)/255, green: CGFloat(h>>8&255)/255, blue: CGFloat(h&255)/255, alpha: a) }
enum T { static let accent=hex(0x0B63E5), accentTint=hex(0xDCE8FD), text=hex(0x1D1D1F), text2=hex(0x5C5C63), bar=hex(0xFCFCFD), canvas=hex(0xF3F4F6), line=hex(0xDADCE1), field=hex(0xFFFFFF), fieldLine=hex(0xB9BCC4), disabled=hex(0xA9ABB2), ok=hex(0x1B7F3B), danger=hex(0xC62828) }
let S: CGFloat = 2
func render(_ name: String, _ w: CGFloat, _ h: CGFloat, _ body: (CGContext) -> Void) {
  let c = CGContext(data: nil, width: Int(w*S), height: Int(h*S), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  c.translateBy(x: 0, y: h*S); c.scaleBy(x: S, y: -S)
  NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
  body(c)
  let d = NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
  try! d.write(to: URL(filePath: CommandLine.arguments[1]).appending(path: name))
}
func fill(_ r: CGRect, _ c: NSColor, _ rad: CGFloat = 0) { c.setFill(); NSBezierPath(roundedRect: r, xRadius: rad, yRadius: rad).fill() }
func stroke(_ r: CGRect, _ c: NSColor, _ w: CGFloat = 1, _ rad: CGFloat = 0) { let p = NSBezierPath(roundedRect: r.insetBy(dx: w/2, dy: w/2), xRadius: rad, yRadius: rad); p.lineWidth = w; c.setStroke(); p.stroke() }
func text(_ s: String, _ p: CGPoint, _ size: CGFloat = 13, _ w: NSFont.Weight = .regular, _ c: NSColor = T.text, align: CGFloat = 0, mono: Bool = false) {
  let a = NSAttributedString(string: s, attributes: [.font: mono ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: w) : NSFont.systemFont(ofSize: size, weight: w), .foregroundColor: c])
  let z = a.size(); a.draw(at: CGPoint(x: p.x-z.width*align, y: p.y-z.height/2)) }
func icon(_ n: String, _ center: CGPoint, _ size: CGFloat = 15, _ c: NSColor = T.text, _ w: NSFont.Weight = .medium) {
  guard let i = NSImage(systemSymbolName: n, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: size, weight: w).applying(.init(paletteColors: [c]))) else { print("no symbol", n); return }
  i.draw(in: CGRect(x: center.x-i.size.width/2, y: center.y-i.size.height/2, width: i.size.width, height: i.size.height), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil) }
func shadow(_ c: CGContext, _ dy: CGFloat, _ blur: CGFloat, _ a: CGFloat, _ body: () -> Void) { c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -dy*S), blur: blur*S, color: CGColor(gray: 0, alpha: a)); body(); c.restoreGState() }
/// The made-up capture, 950 x 550 pt.
func sample(dark: Bool = false) {
  let bg = dark ? hex(0x1C1D24) : hex(0xFFFFFF), side = dark ? hex(0x282A33) : hex(0xF2F3F6), row = dark ? hex(0x262830) : hex(0xF8F9FB), t = dark ? hex(0xECECF1) : hex(0x24252A), t2 = dark ? hex(0xA2A4AE) : hex(0x6C6E78)
  fill(CGRect(x:0,y:0,width:950,height:550), bg); fill(CGRect(x:0,y:0,width:200,height:550), side)
  fill(CGRect(x:20,y:26,width:22,height:22), hex(0x5B6CF0), 6); text("Northwind", CGPoint(x:50,y:37), 14, .semibold, t)
  for (i,s) in ["Overview","Orders","Invoices","Customers","Reports","Settings"].enumerated() { let y = 84+CGFloat(i)*34
    if i==2 { fill(CGRect(x:10,y:y-15,width:180,height:30), dark ? hex(0x3A3D4A) : hex(0xE1E4EC), 7) }
    text(s, CGPoint(x:24,y:y), 13, i==2 ? .semibold : .regular, t) }
  text("Invoices", CGPoint(x:232,y:46), 24, .bold, t); text("March 2026", CGPoint(x:232,y:72), 12, .regular, t2)
  fill(CGRect(x:806,y:36,width:112,height:32), hex(0x3E54D8), 8); text("New invoice", CGPoint(x:862,y:52), 13, .semibold, .white, align:0.5)
  for (i,k) in [("Paid","$ 18,240"),("Open","$ 4,910"),("Overdue","$ 1,248")].enumerated() { let x = 232+CGFloat(i)*233
    fill(CGRect(x:x,y:92,width:220,height:74), row, 10); text(k.0, CGPoint(x:x+16,y:112), 12, .regular, t2); text(k.1, CGPoint(x:x+16,y:139), 21, .semibold, i==2 ? hex(dark ? 0xFF8A7A : 0xC0392B) : t) }
  for i in 0..<8 { let y = 184+CGFloat(i)*44; fill(CGRect(x:232,y:y,width:686,height:36), row, 7)
    text("INV-\(1041+i)", CGPoint(x:248,y:y+18), 13, .semibold, t); text(["Contoso","Fabrikam","Litware","Adatum"][i%4], CGPoint(x:356,y:y+18), 13, .regular, t); text("billing\(i+1)@example.com", CGPoint(x:520,y:y+18), 13, .regular, t2); text("$ \(423+i*37).00", CGPoint(x:902,y:y+18), 13, .medium, t, align:1) } }
