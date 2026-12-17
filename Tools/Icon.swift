import AppKit
let base=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let n=size*scale
        let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)!
        let f=CGFloat(n)/1024
        NSGraphicsContext.current!.cgContext.scaleBy(x:f,y:f)
        func color(_ r:CGFloat,_ g:CGFloat,_ b:CGFloat) -> NSColor {NSColor(srgbRed:r/255,green:g/255,blue:b/255,alpha:1)}
        func box(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ radius:CGFloat) -> NSBezierPath {
            NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:radius,yRadius:radius)
        }
        let bg=box(100,100,824,824,182)
        NSGradient(starting:color(43,68,117),ending:color(11,20,42))!.draw(in:bg,angle:-65)
        color(136,201,255).setFill()
        box(295,224,434,191,33).fill()
        color(212,247,255).setFill()
        box(195,478,634,314,50).fill()
        color(17,38,62).setFill()
        box(230,512,564,245,25).fill()
        let dot=NSBezierPath(ovalIn:NSRect(x:650,y:397,width:165,height:165))
        dot.lineWidth=35
        color(17,38,62).setStroke(); dot.stroke()
        color(64,247,180).setFill(); dot.fill()
        let path=base.appendingPathComponent("icon_\(size)x\(size)"+(scale==2 ? "@2x":"")+".png")
        NSGraphicsContext.restoreGraphicsState()
        try rep.representation(using:.png,properties:[:])!.write(to:path)
    }
}
