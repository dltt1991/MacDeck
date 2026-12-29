import AppKit
let img = NSImage(size: NSSize(width: 512,height: 512))
img.lockFocus()
NSColor(srgbRed:0.042,green:0.082,blue:0.15,alpha:1).setFill()
NSRect(x:0,y:0,width:512,height:512).fill()
let box=NSBezierPath(roundedRect:NSRect(x:70,y:120,width:372,height:290),xRadius:48,yRadius:48)
NSColor(srgbRed:0.47,green:0.66,blue:1,alpha:1).setStroke()
box.lineWidth=24
box.stroke()
let line=NSBezierPath()
line.move(to:NSPoint(x:121,y:248))
for point in [(175,248),(219,333),(278,193),(322,272),(391,272)] { line.line(to:NSPoint(x:point.0,y:point.1)) }
line.move(to:NSPoint(x:201,y:67));line.line(to:NSPoint(x:311,y:67))
line.lineWidth=28;line.lineCapStyle = .round;line.lineJoinStyle = .round
NSColor(srgbRed:0.37,green:0.92,blue:0.75,alpha:1).setStroke()
line.stroke()
img.unlockFocus()
try NSBitmapImageRep(data:img.tiffRepresentation!)!.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"icon.png"))
