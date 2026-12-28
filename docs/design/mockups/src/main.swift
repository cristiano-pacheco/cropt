import AppKit
let palette = [0xF0342F,0xFF8A00,0xFFCC00,0x1FA851,0x1273FF,0x8A4DFF,0xF0468F,0x000000,0x8E8E93,0xFFFFFF]
func pill(_ r: CGRect, _ c: CGContext, _ col: NSColor = .white) { shadow(c,1,4,0.13) { fill(r,col,r.height/2) }; if col == .white { stroke(r,NSColor(white:0,alpha:0.09),0.5,r.height/2) } }
func button(_ r: CGRect, _ s: String, _ c: CGContext, primary: Bool = false, icon n: String? = nil, color: NSColor = T.text) {
  pill(r,c,primary ? T.accent : .white); let col = primary ? NSColor.white : color
  if let n { icon(n,CGPoint(x:r.minX+20,y:r.midY),13,col); text(s,CGPoint(x:r.minX+33,y:r.midY),13,.medium,col) } else { text(s,CGPoint(x:r.midX,y:r.midY),13,primary ? .semibold : .medium,col,align:0.5) } }
func glyph(_ n: String,_ x: CGFloat,_ y: CGFloat,_ off: Bool = false) { icon(n,CGPoint(x:x,y:y),14,off ? T.disabled : T.text) }
func chevron(_ x: CGFloat,_ y: CGFloat) { icon("chevron.down",CGPoint(x:x,y:y),9,T.text2,.semibold) }
nonisolated(unsafe) var W: CGFloat = 1014, H: CGFloat = 718
enum Mode { case idle, arrow, crop, small, styles, text }
let tools = ["cursorarrow","rectangle","rectangle.fill","circle","line.diagonal","arrow.up.right","textformat","checkerboard.rectangle","flashlight.on.fill","1.circle","scribble.variable","highlighter"]
func arrow(_ a: ArrowShape, _ col: Int, _ c: CGContext, plain: Bool = false) { drawMark(a.path, unit: a.unit, color: hex(col).cgColor, ppp: 1, scale: S, plain: plain, in: c) }
/// The text styles, as they look in the menu and on the image.
func label(_ s: String,_ p: CGPoint,_ size: CGFloat,_ style: Int,_ col: Int,_ c: CGContext) {
  let f = style == 3 ? NSFont.monospacedSystemFont(ofSize:size,weight:.semibold) : NSFont.systemFont(ofSize:size,weight:.bold)
  let boxed = style == 0 || style == 3
  let t = NSAttributedString(string:s,attributes:[.font:f,.foregroundColor:boxed ? NSColor.white : hex(col)]), z = t.size(), o = CGPoint(x:p.x,y:p.y-z.height/2)
  if boxed { let r = CGRect(origin:o,size:z).insetBy(dx:-0.35*size,dy:-0.12*size); shadow(c,0.06*size,0.25*size,0.28) { fill(r,hex(col),0.25*size) } }
  if style == 1 { let h = NSAttributedString(string:s,attributes:[.font:f,.strokeColor:NSColor.white,.strokeWidth:16,.foregroundColor:NSColor.white]); shadow(c,0.05*size,0.2*size,0.4) { h.draw(at:o) } }
  t.draw(at:o) }
func editor(_ mode: Mode, _ c: CGContext) {
  let win = CGRect(x:0,y:0,width:W,height:H), rad: CGFloat = 18
  c.saveGState(); NSBezierPath(roundedRect: win, xRadius: rad, yRadius: rad).addClip()
  fill(win, T.canvas); fill(CGRect(x:0,y:0,width:W,height:52), T.bar); fill(CGRect(x:0,y:52,width:W,height:1), T.line)
  for (i,k) in [0xFF5F57,0xFEBC2E,0x28C840].enumerated() { let r = CGRect(x:18+CGFloat(i)*22,y:19,width:14,height:14); fill(r, hex(k), 7); stroke(r, NSColor(white:0,alpha:0.12), 0.5, 7) }
  let y: CGFloat = 26, R = W-12, chosen = mode == .text ? "textformat" : "arrow.up.right"
  let cropPill = CGRect(x:98,y:12,width:40,height:28); pill(cropPill,c,mode == .crop ? T.accent : .white); icon("crop",CGPoint(x:cropPill.midX,y:y),14,mode == .crop ? .white : T.text)
  if mode == .crop {
    var x: CGFloat = 262
    let m = CGRect(x:x,y:12,width:88,height:28); pill(m,c); text("16:9",CGPoint(x:x+16,y:y),13,.medium); chevron(x+70,y); x += 96
    let q = CGRect(x:x,y:12,width:40,height:28); pill(q,c); glyph("rectangle.portrait.rotate",q.midX,y); x += 60
    for (l,v) in [("W","1120"),("H","630")] { text(l,CGPoint(x:x,y:y),12,.medium,T.text2); let f = CGRect(x:x+17,y:12,width:64,height:28); fill(f,.white,7); stroke(f,T.fieldLine,1,7); text(v,CGPoint(x:f.maxX-10,y:y),13,.regular,T.text,align:1,mono:true); x += 94 }
    text("px",CGPoint(x:x-6,y:y),12,.regular,T.text2); x += 26; text("Reset",CGPoint(x:x,y:y),13,.medium,T.accent)
    button(CGRect(x:R-66,y:12,width:66,height:28),"Apply",c,primary:true); button(CGRect(x:R-146,y:12,width:72,height:28),"Cancel",c)
  } else {
    var x: CGFloat = 150; let step: CGFloat = 36
    fill(CGRect(x:x,y:12,width:step*12,height:28),hex(0xEBECEF),14)
    for (i,n) in tools.enumerated() { let r = CGRect(x:x,y:12,width:step,height:28); let on = n == chosen
      if on { fill(r,T.accent,14) } else if i>0 && tools[i-1] != chosen { fill(CGRect(x:x-0.5,y:y-7,width:1,height:14),hex(0xD0D2D8)) }
      if n == "rectangle" && mode == .idle { fill(r.insetBy(dx:1,dy:0),NSColor(white:0,alpha:0.08),14) }
      icon(n,CGPoint(x:r.midX,y:y),13.5,on ? .white : T.text); x += step }
    x += 12
    for i in 0..<3 { let w: CGFloat = i==1 ? 62 : 48, r = CGRect(x:x,y:12,width:w,height:28); pill(r,c); chevron(r.maxX-13,y); let m = r.minX+17
      if i==0 { let d = CGRect(x:m-7,y:y-7,width:14,height:14); fill(d,hex(palette[0]),7); stroke(d,NSColor(white:0,alpha:0.15),0.5,7) }
      if i==1 { if mode == .text { text("18 pt",CGPoint(x:r.minX+10,y:y),12,.medium,T.text,mono:true) } else { let p = NSBezierPath(); p.move(to:CGPoint(x:m-4,y:y+6)); p.line(to:CGPoint(x:m+10,y:y-6)); p.lineWidth = 3; p.lineCapStyle = .round; T.text.setStroke(); p.stroke() } }
      if i==2 { if mode == .text { fill(CGRect(x:m-8,y:y-8,width:17,height:16),T.text,4); text("A",CGPoint(x:m+0.5,y:y),12,.bold,.white,align:0.5) } else { arrow(ArrowShape(start:CGPoint(x:m-8,y:y+7),end:CGPoint(x:m+8,y:y-7),thickness:4.6),0x1D1D1F,c,plain:true) } }
      x += w+6 }
    button(CGRect(x:R-62,y:12,width:62,height:28),"Done",c,primary:true); button(CGRect(x:R-132,y:12,width:62,height:28),"Save",c)
  }
  // Bottom bar
  let by = H-52, b = by+26; fill(CGRect(x:0,y:by,width:W,height:52), T.bar); fill(CGRect(x:0,y:by,width:W,height:1), T.line)
  let z = CGRect(x:12,y:b-14,width:78,height:28); pill(z,c); text(mode == .small ? "300%" : "100%",CGPoint(x:z.minX+13,y:b),13,.medium,T.text,mono:true); chevron(z.maxX-14,b)
  let u = CGRect(x:98,y:b-14,width:72,height:28); pill(u,c); let none = mode == .idle || mode == .small || mode == .styles
  glyph("arrow.uturn.backward",u.minX+19,b,none); fill(CGRect(x:u.midX-0.5,y:b-7,width:1,height:14),T.line); glyph("arrow.uturn.forward",u.maxX-19,b,true)
  if mode == .arrow || mode == .text { let e = CGRect(x:178,y:b-14,width:72,height:28); pill(e,c); glyph("plus.square.on.square",e.minX+19,b); fill(CGRect(x:e.midX-0.5,y:b-7,width:1,height:14),T.line); glyph("trash",e.maxX-19,b) }
  let dg = CGRect(x:W/2-66,y:b-15,width:132,height:30); pill(dg,c); for q in [dg.minX+18,dg.maxX-18] { icon("line.3.horizontal",CGPoint(x:q,y:b),10,T.text2) }; text("Drag out",CGPoint(x:dg.midX,y:b),13,.medium,T.text,align:0.5)
  button(CGRect(x:R-84,y:b-14,width:84,height:28),"Copy",c,icon:"doc.on.doc"); let pn = CGRect(x:R-132,y:b-14,width:40,height:28); pill(pn,c); glyph("pin",pn.midX,b)
  text(mode == .small ? "360 × 160" : mode == .crop ? "1120 × 630" : "1900 × 1100",CGPoint(x:R-144,y:b),12,.regular,T.text2,align:1,mono:true)
  // Image
  if mode == .small { let im = CGRect(x:(W-540)/2,y:52+(H-104-240)/2,width:540,height:240); shadow(c,2,10,0.18) { fill(im,.white) }
    fill(im.insetBy(dx:36,dy:36),hex(0xECEDF1),24); text("Total  $ 1,248.00",CGPoint(x:im.minX+72,y:im.minY+92),44,.semibold); text("Card 4242 1881",CGPoint(x:im.minX+72,y:im.minY+152),36); stroke(im.insetBy(dx:-0.5,dy:-0.5),NSColor(white:0,alpha:0.12),0.5)
    c.restoreGState(); stroke(win,NSColor(white:0,alpha:0.18),0.5,rad); return }
  let ox: CGFloat = 32, oy: CGFloat = 52+32
  let im = CGRect(x:ox,y:oy,width:950,height:550)
  shadow(c,2,10,0.18) { fill(im,.white) }
  c.saveGState(); c.translateBy(x:ox,y:oy); c.clip(to: CGRect(x:0,y:0,width:950,height:550)); sample()
  if mode == .arrow || mode == .crop || mode == .text {
    let box = CGRect(x:690,y:86,width:236,height:86); let p = CGPath(roundedRect:box,cornerWidth:7,cornerHeight:7,transform:nil)
    drawMark(p.copy(strokingWithWidth:3,lineCap:.round,lineJoin:.round,miterLimit:1),unit:3.6,color:hex(palette[0]).cgColor,ppp:1,scale:S,in:c)
    arrow(ArrowShape(start:CGPoint(x:540,y:366),end:CGPoint(x:732,y:182),middle:CGPoint(x:668,y:302),thickness:7),palette[0],c)
    label("Chase this one",CGPoint(x:376,y:379),18,0,palette[0],c)
  }
  c.restoreGState(); stroke(im.insetBy(dx:-0.5,dy:-0.5),NSColor(white:0,alpha:0.12),0.5)
  if mode == .arrow { for p in [CGPoint(x:540,y:366),CGPoint(x:668,y:302),CGPoint(x:732,y:182)] { let r = CGRect(x:ox+p.x-6.5,y:oy+p.y-6.5,width:13,height:13)
    let isMid = p.x==668
    if isMid { shadow(c,1,2,0.3) { fill(r.insetBy(dx:1,dy:1),.white,6) }; stroke(r.insetBy(dx:1,dy:1),T.accent,2,6) } else { stroke(r.insetBy(dx:-1,dy:-1),.white,4,8); stroke(r,T.accent,2,7) } } }
  if mode == .crop {
    let cr = CGRect(x:ox+300,y:oy+78,width:560,height:315)
    let sh = NSBezierPath(rect:im); sh.append(NSBezierPath(rect:cr)); sh.windingRule = .evenOdd; NSColor(white:0,alpha:0.5).setFill(); sh.fill()
    for i in 1...2 { let f = CGFloat(i)/3; for r in [CGRect(x:cr.minX+cr.width*f-0.5,y:cr.minY,width:1,height:cr.height),CGRect(x:cr.minX,y:cr.minY+cr.height*f-0.5,width:cr.width,height:1)] { fill(r,NSColor(white:0,alpha:0.18)); fill(r.insetBy(dx:0.25,dy:0.25),NSColor(white:1,alpha:0.75)) } }
    stroke(cr.insetBy(dx:-1,dy:-1),.white,1)
    let g = NSBezierPath(); let l: CGFloat = 22, q: CGFloat = 2
    let e = cr.insetBy(dx:-q,dy:-q)
    for (cx,cy,dx,dy) in [(e.minX,e.minY,1,1),(e.maxX,e.minY,-1,1),(e.minX,e.maxY,1,-1),(e.maxX,e.maxY,-1,-1)] as [(CGFloat,CGFloat,CGFloat,CGFloat)] { g.move(to:CGPoint(x:cx+dx*l,y:cy)); g.line(to:CGPoint(x:cx,y:cy)); g.line(to:CGPoint(x:cx,y:cy+dy*l)) }
    for (px,py,hz) in [(e.midX,e.minY,true),(e.midX,e.maxY,true),(e.minX,e.midY,false),(e.maxX,e.midY,false)] { g.move(to:CGPoint(x:px-(hz ? 13:0),y:py-(hz ? 0:13))); g.line(to:CGPoint(x:px+(hz ? 13:0),y:py+(hz ? 0:13))) }
    g.lineCapStyle = .round; g.lineJoinStyle = .round
    g.lineWidth = 5.5; NSColor(white:0,alpha:0.45).setStroke(); g.stroke(); g.lineWidth = 4; NSColor.white.setStroke(); g.stroke()
    let pl = CGRect(x:cr.maxX-92,y:cr.maxY+12,width:92,height:24); shadow(c,1,4,0.3) { fill(pl,.white,6) }; text("1120 × 630",CGPoint(x:pl.midX,y:pl.midY),12,.medium,T.text,align:0.5,mono:true)
  }
  if mode == .styles || mode == .text { let n = mode == .styles ? 3 : 4, px: CGFloat = 150+36*12+12+54+68+24-90, p = CGRect(x:px,y:46,width:180,height:12+CGFloat(n)*40)
    shadow(c,6,20,0.25) { fill(p,.white,12) }; stroke(p,NSColor(white:0,alpha:0.12),0.5,12)
    for i in 0..<n { let r = CGRect(x:p.minX+6,y:p.minY+6+CGFloat(i)*40,width:168,height:40), on = i==0; if on { fill(r,T.accentTint,8) }
      if mode == .styles { arrow(ArrowShape(start:CGPoint(x:r.minX+12,y:r.midY+8),end:CGPoint(x:r.minX+60,y:r.midY-8),thickness:6,style:[.tapered,.straight,.double][i]),on ? 0x0B63E5 : 0x1D1D1F,c,plain:true) }
      else { label("Aa",CGPoint(x:r.minX+20,y:r.midY),16,i,on ? 0x0B63E5 : 0x1D1D1F,c) }
      text((mode == .styles ? ["Tapered","Straight","Double"] : ["Label","Outlined","Plain","Code label"])[i],CGPoint(x:r.minX+74,y:r.midY),13,.medium,on ? T.accent : T.text) } }
  c.restoreGState(); stroke(win,NSColor(white:0,alpha:0.18),0.5,rad) }
func desk(_ r: CGRect) { NSGradient(starting: hex(0xDDE6F2), ending: hex(0xC4D2E6))!.draw(in: r, angle: 60) }
for (n,m) in [("editor-idle",Mode.idle),("editor-arrow",.arrow),("editor-crop",.crop),("editor-arrow-styles",.styles),("editor-text",.text),("editor-small",.small)] {
  if m == .small { W = 940; H = 500 }
  render("\(n).png",W+80,H+80) { c in desk(CGRect(x:0,y:0,width:W+80,height:H+80)); c.translateBy(x:40,y:32)
    shadow(c,14,36,0.32) { fill(CGRect(x:0,y:0,width:W,height:H),.white,18) }; editor(m,c) } }
// Thumbnails: 216 x 152 pt
let TW: CGFloat = 216, TH: CGFloat = 152
func picture(_ state: String, dark: Bool = false) -> NSImage { let i = NSImage(size:CGSize(width:TW,height:TH),flipped:true) { r in
    let c = NSGraphicsContext.current!.cgContext; fill(r,hex(0xEDEFF3)); let k: CGFloat = state == "tall" ? TW/750 : TH/550
    c.scaleBy(x:k,y:k); c.translateBy(x:state == "tall" ? -200 : -84,y:0); sample(dark:dark)
    if state == "edited" { drawMark(ArrowShape(start:CGPoint(x:470,y:420),end:CGPoint(x:716,y:182),middle:CGPoint(x:640,y:330),thickness:26).path,unit:26,color:hex(palette[0]).cgColor,ppp:1,scale:S*k,in:c) }; return true }; return i }
func disc(_ n: String,_ p: CGPoint,_ c: CGContext) { let r = CGRect(x:p.x-14,y:p.y-14,width:28,height:28); shadow(c,1,3,0.22) { fill(r,.white,14) }; stroke(r,NSColor(white:0,alpha:0.12),0.5,14); icon(n,p,12.5,T.text,.semibold) }
func thumb(_ x: CGFloat,_ y: CGFloat,_ state: String,_ c: CGContext) {
  let r = CGRect(x:x,y:y,width:TW,height:TH), dark = state == "hoverdark"
  if state == "receipt" { let s = CGRect(x:x,y:y+TH-44,width:TW,height:44); shadow(c,3,12,0.3) { fill(s,.white,14) }; stroke(s,NSColor(white:0,alpha:0.16),0.5,14)
    fill(CGRect(x:x+13,y:s.midY-8,width:16,height:16),T.ok,8); icon("checkmark",CGPoint(x:x+21,y:s.midY),9,.white,.bold); text("Copied",CGPoint(x:x+36,y:s.midY),13,.semibold); text("Bring Back",CGPoint(x:s.maxX-14,y:s.midY),13,.medium,T.accent,align:1); return }
  shadow(c,3,14,0.35) { fill(r,.white,14) }
  c.saveGState(); NSBezierPath(roundedRect:r,xRadius:14,yRadius:14).addClip()
  let pic = picture(state,dark:dark), at = { (i: NSImage,q: CGRect) in i.draw(in:q,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:[.interpolation:NSImageInterpolation.high.rawValue]) }
  at(pic,r)
  if state.hasPrefix("hover") { let ci = CIImage(cgImage:NSBitmapImageRep(data:pic.tiffRepresentation!)!.cgImage!), w = ci.extent.width/TW
    let blur = ci.clampedToExtent().applyingGaussianBlur(sigma:5*w).cropped(to:ci.extent); at(NSImage(cgImage:CIContext().createCGImage(blur,from:ci.extent)!,size:r.size),r); fill(r,NSColor(white:1,alpha:0.74))
    for (i,s) in ["Copy","Save"].enumerated() { let q = CGRect(x:r.midX-38,y:r.midY-31+CGFloat(i)*34,width:76,height:28); let hot = i==0 && state == "hover"
      pill(q,c); if hot { fill(q,NSColor(white:0,alpha:0.06),14) }; text(s,CGPoint(x:q.midX,y:q.midY),13,.semibold,T.text,align:0.5) }
    disc("xmark",CGPoint(x:r.minX+22,y:r.minY+22),c); disc("pin",CGPoint(x:r.maxX-22,y:r.minY+22),c); disc("ellipsis",CGPoint(x:r.maxX-22,y:r.maxY-22),c)
    button(CGRect(x:r.minX+8,y:r.maxY-36,width:64,height:28),"",c); icon("pencil",CGPoint(x:r.minX+23,y:r.maxY-22),13,T.accent,.semibold); text("Edit",CGPoint(x:r.minX+34,y:r.maxY-22),13,.semibold,T.accent) }
  if state == "edited" { let e = CGRect(x:x+8,y:r.maxY-28,width:64,height:20); fill(e,.white,10); stroke(e,NSColor(white:0,alpha:0.2),0.5,10); icon("pencil",CGPoint(x:e.minX+13,y:e.midY),10,T.accent,.bold); text("Edited",CGPoint(x:e.minX+22,y:e.midY),11,.semibold) }
  if state == "tall" { let e = CGRect(x:x+8,y:r.maxY-28,width:96,height:20); fill(e,.white,10); stroke(e,NSColor(white:0,alpha:0.2),0.5,10); text("1500 × 12400",CGPoint(x:e.midX,y:e.midY),11,.semibold,T.text,align:0.5,mono:true) }
  c.restoreGState(); stroke(r,NSColor(white:0,alpha:0.2),0.5,14) }
render("thumbnails.png",768,452) { c in desk(CGRect(x:0,y:0,width:768,height:452))
  for (i,s) in [("rest","At rest"),("hover","Pointer over it"),("hoverdark","The same, dark Capture"),("edited","Edited, Editor not in front"),("tall","Scrolling Capture"),("receipt","After Copy, for 6 seconds")].enumerated() { let x = 30+CGFloat(i%3)*246, y = 26+CGFloat(i/3)*212; thumb(x,y,s.0,c); text(s.1,CGPoint(x:x+TW/2,y:y+174),12,.medium,T.text,align:0.5) } }
// Arrow sheet: image pixels at ppp 1
render("arrows.png",1200,1010) { c in fill(CGRect(x:0,y:0,width:1200,height:1010),.white)
  let cols: [(String,(CGRect)->Void)] = [("Light",{ r in c.saveGState(); c.clip(to:r); c.translateBy(x:r.minX-232,y:r.minY-30); sample(); c.restoreGState() }),("Dark",{ r in c.saveGState(); c.clip(to:r); c.translateBy(x:r.minX-232,y:r.minY-30); sample(dark:true); c.restoreGState() }),("Busy",{ r in c.saveGState(); c.clip(to:r); var s: UInt64 = 7; func n(_ m: Int) -> Int { s = s &* 6364136223846793005 &+ 1442695040888963407; return Int(s>>33)%m }
      for yy in stride(from:r.minY,to:r.maxY,by:26) { for xx in stride(from:r.minX,to:r.maxX,by:26) { fill(CGRect(x:xx,y:yy,width:26,height:26),[hex(0xD9483B),hex(0x2F6DB5),hex(0xF2C14E),hex(0x3A8F5C),hex(0xF4F4F4),hex(0x20222B),hex(0xE58BB0)][n(7)]) } }; c.restoreGState() })]
  for (i,k) in cols.enumerated() { let r = CGRect(x:20+CGFloat(i)*390,y:44,width:380,height:560); k.1(r); text(k.0,CGPoint(x:r.minX,y:26),14,.semibold)
    let o = r.origin; func P(_ x: CGFloat,_ y: CGFloat)->CGPoint { CGPoint(x:o.x+x,y:o.y+y) }
    for (j,u) in [3.5,5.25,7,10.5,15.75].enumerated() { let y = 34+CGFloat(j)*42; arrow(ArrowShape(start:P(20,y+12),end:P(180,y-8),thickness:u),palette[0],c); arrow(ArrowShape(start:P(204,y+6),end:P(234,y-6),thickness:u),palette[0],c) }
    arrow(ArrowShape(start:P(262,60),end:P(360,34),thickness:7,style:.straight),palette[4],c); arrow(ArrowShape(start:P(262,110),end:P(360,84),thickness:7,style:.double),palette[4],c)
    arrow(ArrowShape(start:P(262,190),end:P(356,140),middle:P(326,190),thickness:7),palette[5],c); arrow(ArrowShape(start:P(262,236),end:P(360,236),middle:P(311,206),thickness:7,style:.straight),palette[5],c)
    for (j,p) in palette.enumerated() { let x = 20+CGFloat(j%5)*72, y = 280+CGFloat(j/5)*52; arrow(ArrowShape(start:P(x,y+24),end:P(x+56,y),thickness:7),p,c) }
    for j in 0..<8 { let a = CGFloat(j) * .pi/4, m = P(190,470); arrow(ArrowShape(start:CGPoint(x:m.x+18*cos(a),y:m.y+18*sin(a)),end:CGPoint(x:m.x+78*cos(a),y:m.y+78*sin(a)),thickness:7),palette[0],c) } }
  text("Enlarged: tapered, straight, double, bent",CGPoint(x:20,y:636),14,.semibold); fill(CGRect(x:20,y:656,width:1160,height:330),hex(0xEEF0F4),8)
  arrow(ArrowShape(start:CGPoint(x:60,y:940),end:CGPoint(x:300,y:710),thickness:34),palette[0],c); arrow(ArrowShape(start:CGPoint(x:340,y:940),end:CGPoint(x:570,y:710),thickness:34,style:.straight),palette[4],c); arrow(ArrowShape(start:CGPoint(x:620,y:940),end:CGPoint(x:840,y:710),thickness:32,style:.double),palette[3],c); arrow(ArrowShape(start:CGPoint(x:880,y:930),end:CGPoint(x:1130,y:720),middle:CGPoint(x:1060,y:900),thickness:34),palette[5],c) }
// Reference numbers for a test
let cmp = ArrowShape(start:.init(x:0,y:0),end:.init(x:113,y:0),thickness:7.4)
print("L113", stride(from:1.0,to:113.0,by:8).map { x -> String in var h: CGFloat = 0; while cmp.path.contains(.init(x:x,y:Double(h))) { h += 0.05 }; return "\(Int(x)):"+String(format:"%.1f",h*2) }.joined(separator:" "), "max", cmp.path.boundingBoxOfPath.height)
let ref = ArrowShape(start:.init(x:0,y:0),end:.init(x:200,y:0),thickness:10)
print("ref", ref.unit, ref.path.boundingBoxOfPath, [CGPoint(x:199,y:0),.init(x:201,y:0),.init(x:161,y:17),.init(x:158,y:17),.init(x:164,y:8),.init(x:100,y:3),.init(x:100,y:5)].map{ref.path.contains($0)})
func L(_ k: NSColor)->CGFloat { let c = k.usingColorSpace(.sRGB)!; func f(_ v: CGFloat)->CGFloat { v<=0.04045 ? v/12.92 : pow((v+0.055)/1.055,2.4) }; return 0.2126*f(c.redComponent)+0.7152*f(c.greenComponent)+0.0722*f(c.blueComponent) }
func cr(_ a: NSColor,_ b: NSColor)->String { let x=L(a)+0.05,y=L(b)+0.05; return String(format:"%.1f",max(x,y)/min(x,y)) }
print("text/bar",cr(T.text,T.bar),"text2/bar",cr(T.text2,T.bar),"text2/canvas",cr(T.text2,T.canvas),"white/accent",cr(.white,T.accent),"accent/tint",cr(T.accent,T.accentTint),"accent/bar",cr(T.accent,T.bar),"ok/white",cr(T.ok,.white),"danger/white",cr(T.danger,.white),"fieldLine",cr(T.fieldLine,.white),"dash",cr(hex(0x8A8D96),.white),"disabled",cr(T.disabled,T.bar),"text/tint",cr(T.text,T.accentTint))
// Every state of the controls and of the small surfaces.
func ring(_ r: CGRect,_ rad: CGFloat) { stroke(r.insetBy(dx:-3,dy:-3),T.accent,2,rad+3) }
render("states.png",1080,800) { c in fill(CGRect(x:0,y:0,width:1080,height:800),T.canvas)
  let names = ["Normal","Hover","Pressed","Chosen","Keyboard focus","Disabled"]
  for (i,n) in names.enumerated() { text(n,CGPoint(x:150+CGFloat(i)*112,y:24),12,.medium,T.text2) }
  for (j,n) in ["Pill","Primary pill","Tool","Icon pill","Style slot","Field","Popover row"].enumerated() { let y = 58+CGFloat(j)*46; text(n,CGPoint(x:24,y:y),12,.medium,T.text2)
    for i in 0..<6 { let x = 150+CGFloat(i)*112, over = NSColor(white:0,alpha:i==1 ? 0.06 : i==2 ? 0.12 : 0), off = i==5
      switch j {
      case 0: guard i != 3 else { break }; let r = CGRect(x:x,y:y-14,width:62,height:28); pill(r,c); fill(r,over,14); text("Save",CGPoint(x:r.midX,y:y),13,.medium,off ? T.disabled : T.text,align:0.5); if i==4 { ring(r,14) }
      case 1: guard i != 3 else { break }; let r = CGRect(x:x,y:y-14,width:62,height:28); pill(r,c,off ? hex(0x9DC1F5) : i==1 ? hex(0x0A58CC) : i==2 ? hex(0x084AAC) : T.accent); text("Done",CGPoint(x:r.midX,y:y),13,.semibold,.white,align:0.5); if i==4 { ring(r,14) }
      case 2: let r = CGRect(x:x+12,y:y-14,width:36,height:28); fill(CGRect(x:x,y:y-14,width:60,height:28),hex(0xEBECEF),14); if i==3 { fill(r,T.accent,14) } else { fill(r,NSColor(white:0,alpha:i==1 ? 0.08 : i==2 ? 0.14 : 0),14) }; icon("arrow.up.right",CGPoint(x:r.midX,y:y),13.5,i==3 ? .white : off ? T.disabled : T.text); if i==4 { ring(r,14) }
      case 3: guard i != 3 else { break }; let r = CGRect(x:x,y:y-14,width:40,height:28); pill(r,c); fill(r,over,14); glyph("pin",r.midX,y,off); if i==4 { ring(r,14) }
      case 4: guard i != 5 else { break }; let r = CGRect(x:x,y:y-14,width:48,height:28); pill(r,c); fill(r,i==3 ? NSColor(white:0,alpha:0.12) : over,14); let d = CGRect(x:x+10,y:y-7,width:14,height:14); if !off { fill(d,hex(palette[0]),7); chevron(r.maxX-13,y) }; if i==4 { ring(r,14) }
      case 5: guard i != 2 else { break }; let r = CGRect(x:x,y:y-14,width:72,height:28); fill(r,off ? T.canvas : .white,7); stroke(r,i==1 ? hex(0x8A8D96) : T.fieldLine,1,7); if i==3 { fill(CGRect(x:r.maxX-44,y:y-9,width:36,height:18),hex(0xB9D3FA),2) }; text("1120",CGPoint(x:r.maxX-10,y:y),13,.regular,off ? T.disabled : T.text,align:1,mono:true); if i==4 { ring(r,7) }
      default: let r = CGRect(x:x,y:y-17,width:100,height:34); fill(r,.white,8); fill(r,i==3 ? T.accentTint : over,8); let k = i==3 ? 0x0B63E5 : off ? 0xA9ABB2 : 0x1D1D1F; arrow(ArrowShape(start:CGPoint(x:x+8,y:y+6),end:CGPoint(x:x+32,y:y-6),thickness:5,style:.straight),k,c,plain:true); text("Straight",CGPoint(x:x+40,y:y),12,.medium,hex(k)); if i==4 { ring(r,8) } } } }
  // Colour popover, button feedback and field error
  let p = CGRect(x:840,y:44,width:212,height:92); shadow(c,6,20,0.25) { fill(p,.white,12) }; stroke(p,NSColor(white:0,alpha:0.12),0.5,12)
  for (i,k) in palette.enumerated() { let r = CGRect(x:p.minX+18+CGFloat(i%5)*38,y:p.minY+14+CGFloat(i/5)*38,width:24,height:24); fill(r,hex(k),12); stroke(r,NSColor(white:0,alpha:0.2),0.5,12); if i==0 { stroke(r.insetBy(dx:-3.5,dy:-3.5),T.accent,2,16) } }
  text("Colours: ring marks the chosen one",CGPoint(x:840,y:154),12,.medium,T.text2)
  let sv = CGRect(x:840,y:180,width:84,height:28); pill(sv,c); icon("checkmark",CGPoint(x:858,y:194),11,T.ok,.bold); text("Saved",CGPoint(x:870,y:194),13,.medium); let bz = CGRect(x:940,y:180,width:62,height:28); pill(bz,c); for i in 0..<8 { let a = CGFloat(i) * .pi/4, b = NSBezierPath(); b.move(to:CGPoint(x:971+4*cos(a),y:194+4*sin(a))); b.line(to:CGPoint(x:971+7*cos(a),y:194+7*sin(a))); b.lineWidth = 1.6; b.lineCapStyle = .round; NSColor(white:0.1,alpha:0.25+0.09*CGFloat(i)).setStroke(); b.stroke() }
  text("Done for 1.5 s, and working after 200 ms",CGPoint(x:840,y:226),12,.medium,T.text2)
  let er = CGRect(x:840,y:252,width:72,height:28); fill(er,.white,7); stroke(er,T.danger,1.5,7); text("12a",CGPoint(x:er.maxX-10,y:266),13,.regular,T.text,align:1,mono:true); text("Only numbers, 1 to 1900",CGPoint(x:922,y:266),12,.medium,T.danger)
  text("Wrong value in a crop field",CGPoint(x:840,y:298),12,.medium,T.text2)
  let hp = CGRect(x:840,y:324,width:226,height:28); pill(hp,c); text("For passwords, use Filled Rectangle",CGPoint(x:hp.midX,y:338),12,.medium,T.accent,align:0.5); text("Advice of Redaction",CGPoint(x:840,y:370),12,.medium,T.text2)
  // Thumbnails and receipts
  fill(CGRect(x:0,y:396,width:1080,height:404),hex(0xDDE6F2)); let k = c
  func card(_ x: CGFloat,_ t: String,_ body: (CGRect)->Void,_ w: CGFloat = 216,_ h: CGFloat = 152) { let r = CGRect(x:x,y:416+152-h,width:w,height:h); shadow(k,3,14,0.35) { fill(r,.white,14) }; k.saveGState(); NSBezierPath(roundedRect:r,xRadius:14,yRadius:14).addClip(); body(r); k.restoreGState(); stroke(r,NSColor(white:0,alpha:0.2),0.5,14); text(t,CGPoint(x:r.midX,y:588),12,.medium,T.text,align:0.5) }
  func blurred(_ i: NSImage)->NSImage { let ci = CIImage(cgImage:NSBitmapImageRep(data:i.tiffRepresentation!)!.cgImage!); return NSImage(cgImage:CIContext().createCGImage(ci.clampedToExtent().applyingGaussianBlur(sigma:5*ci.extent.width/TW).cropped(to:ci.extent),from:ci.extent)!,size:i.size) }
  func put(_ i: NSImage,_ q: CGRect) { i.draw(in:q,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:[.interpolation:NSImageInterpolation.high.rawValue]) }
  card(24,"Keyboard focus on Edit, medium",{ r in put(blurred(picture("rest")),r); fill(r,NSColor(white:1,alpha:0.74)); for (i,s) in ["Copy","Save"].enumerated() { button(CGRect(x:r.midX-38,y:r.midY-31+CGFloat(i)*34,width:76,height:28),s,k) }; disc("xmark",CGPoint(x:r.minX+22,y:r.minY+22),k); disc("pin",CGPoint(x:r.maxX-22,y:r.minY+22),k); disc("ellipsis",CGPoint(x:r.maxX-22,y:r.maxY-22),k); let e = CGRect(x:r.minX+8,y:r.maxY-36,width:64,height:28); button(e,"Edit",k,icon:"pencil",color:T.accent); ring(e,14) })
  card(264,"Preview takes over 200 ms",{ r in fill(r,hex(0xEDEFF3)); icon("pencil",CGPoint(x:r.midX,y:r.midY-8),24,T.text2); text("Updating…",CGPoint(x:r.midX,y:r.midY+22),12,.medium,T.text2,align:0.5) })
  card(504,"Capture of 40 × 24 px",{ r in fill(r,hex(0xEDEFF3)); let q = CGRect(x:r.midX-20,y:r.midY-12,width:40,height:24); fill(q,.white); fill(q.insetBy(dx:6,dy:8),hex(0x1273FF),3) })
  card(744,"Small size, 168 × 120",{ r in put(blurred(picture("rest")),CGRect(x:r.minX-10,y:r.minY,width:r.height*216/152+10,height:r.height)); fill(r,NSColor(white:1,alpha:0.74)); for (i,s) in ["Copy","Save"].enumerated() { button(CGRect(x:r.midX-34,y:r.midY-30+CGFloat(i)*32,width:68,height:28),s,k) }; for (n,q) in [("xmark",CGPoint(x:r.minX+20,y:r.minY+20)),("pin",CGPoint(x:r.maxX-20,y:r.minY+20)),("pencil",CGPoint(x:r.minX+20,y:r.maxY-20)),("ellipsis",CGPoint(x:r.maxX-20,y:r.maxY-20))] { disc(n,q,k) } },168,120)
  for (i,s) in [("checkmark","Copied","Bring Back"),("checkmark","Saved","Bring Back"),("checkmark","Dropped","Bring Back"),("xmark","Closed","Undo")].enumerated() { let r = CGRect(x:24+CGFloat(i)*240,y:624,width:216,height:44); shadow(c,3,12,0.3) { fill(r,.white,14) }; stroke(r,NSColor(white:0,alpha:0.16),0.5,14); fill(CGRect(x:r.minX+13,y:r.midY-8,width:16,height:16),i==3 ? T.text2 : T.ok,8); icon(s.0,CGPoint(x:r.minX+21,y:r.midY),8.5,.white,.bold); text(s.1,CGPoint(x:r.minX+36,y:r.midY),13,.semibold); text(s.2,CGPoint(x:r.maxX-14,y:r.midY),13,.medium,T.accent,align:1) }
  // Marks at their limits
  let m = CGRect(x:24,y:692,width:1032,height:88); fill(m,.white,10)
  arrow(ArrowShape(start:CGPoint(x:50,y:750),end:CGPoint(x:62,y:742),thickness:7),palette[0],c); text("12 px arrow",CGPoint(x:78,y:746),12,.medium,T.text2)
  let yl = CGRect(x:190,y:722,width:150,height:28); fill(yl,hex(palette[2]),5); text("Dark on yellow",CGPoint(x:yl.midX,y:736),17,.bold,T.text,align:0.5); text("Label",CGPoint(x:352,y:736),12,.medium,T.text2)
  let long = CGRect(x:440,y:706,width:330,height:60); fill(long,hex(palette[4]),5); text("A long note wraps at the edge of the",CGPoint(x:452,y:724),17,.bold,.white); text("image and keeps its padding",CGPoint(x:452,y:748),17,.bold,.white); text("Long text wraps",CGPoint(x:790,y:736),12,.medium,T.text2)
}
