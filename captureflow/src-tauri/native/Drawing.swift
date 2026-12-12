import AppKit
import CoreGraphics
import CoreImage

func point(_ object:J,_ x:String,_ y:String)->CGPoint {CGPoint(x:n(object,x),y:n(object,y))}
func distance(_ a:CGPoint,_ b:CGPoint)->CGFloat {hypot(a.x-b.x,a.y-b.y)}
func segmentDistance(_ p:CGPoint,_ a:CGPoint,_ b:CGPoint)->CGFloat {
    let dx=b.x-a.x,dy=b.y-a.y
    let t=max(0,min(1,((p.x-a.x)*dx+(p.y-a.y)*dy)/max(0.0001,dx*dx+dy*dy)))
    return distance(p,CGPoint(x:a.x+t*dx,y:a.y+t*dy))
}
func curve(_ o:J,_ t:Double)->CGPoint {
    let u=1-t
    return CGPoint(x:u*u*n(o,"x1")+2*u*t*n(o,"cx")+t*t*n(o,"x2"),
        y:u*u*n(o,"y1")+2*u*t*n(o,"cy")+t*t*n(o,"y2"))
}
func objectBounds(_ o:J)->CGRect {
    switch str(o,"type") {
    case "arrow","line":
        let pts=str(o,"type")=="arrow" ? (0...40).map{curve(o,Double($0)/40)} : [point(o,"x1","y1"),point(o,"x2","y2")]
        return pts.reduce(CGRect.null){$0.union(CGRect(origin:$1,size:CGSize(width:1,height:1)))}
    case "pen":
        return (o["points"] as? [J] ?? []).map{point($0,"x","y")}.reduce(CGRect.null){$0.union(CGRect(origin:$1,size:CGSize(width:1,height:1)))}
    case "number":
        let h=n(o,"size",32),w=h*(str(o,"shape")=="roundedRectangle" ? 1.35 : 1)
        return CGRect(x:n(o,"x")-w/2,y:n(o,"y")-h/2,width:w,height:h)
    case "magnifier":return MagnifierShape(o).bounds
    case "text":
        let size=n(o,"fontSize",32)
        let font=NSFont(name:str(o,"fontFamily","PingFang TC"),size:size) ?? NSFont.systemFont(ofSize:size)
        let measured=(str(o,"text") as NSString).size(withAttributes:[.font:font])
        return CGRect(x:n(o,"x"),y:n(o,"y")-size,width:max(1,measured.width),height:max(size,measured.height))
    default: return CGRect(x:n(o,"x"),y:n(o,"y"),width:n(o,"width"),height:n(o,"height")).standardized
    }
}
func penStroke(_ o:J)->[CGPoint] {
    let pts=(o["points"] as? [J] ?? []).map{point($0,"x","y")}
    guard let first=pts.first else{return []}
    var result=[first],current=first
    if pts.count>1 {for i in 1..<pts.count {
        if i+1<pts.count {
            let control=pts[i],end=CGPoint(x:(control.x+pts[i+1].x)/2,y:(control.y+pts[i+1].y)/2)
            for sample in 1...8 {
                let t=Double(sample)/8,u=1-t
                result.append(CGPoint(x:u*u*current.x+2*u*t*control.x+t*t*end.x,
                    y:u*u*current.y+2*u*t*control.y+t*t*end.y))
            }
            current=end
        } else {result.append(pts[i]);current=pts[i]}
    }}
    return result
}
func hitObject(_ o:J,_ p:CGPoint,_ tolerance:CGFloat)->Bool {
    let type=str(o,"type")
    if type=="pen" {
        let pts=penStroke(o)
        for (a,c) in zip(pts,pts.dropFirst()) {
            if segmentDistance(p,a,c)<=tolerance+n(o,"strokeWidth",3)/2{return true}
        }
        return false
    }
    if type=="arrow" || type=="line" {
        let pts=type=="arrow" ? (0...48).map{curve(o,Double($0)/48)} : [point(o,"x1","y1"),point(o,"x2","y2")]
        return zip(pts,pts.dropFirst()).contains{segmentDistance(p,$0.0,$0.1)<=tolerance+n(o,"strokeWidth",3)*2}
    }
    if type=="magnifier" {let g=MagnifierShape(o);return g.lensContains(p) || g.sourceContains(p)}
    let r=objectBounds(o)
    if type=="text" || type=="number" || type=="mosaic" {return r.insetBy(dx:-tolerance,dy:-tolerance).contains(p)}
    if type=="ellipse" {
        let rx=max(1,r.width/2),ry=max(1,r.height/2)
        return abs(hypot((p.x-r.midX)/rx,(p.y-r.midY)/ry)-1)*min(rx,ry)<=tolerance+n(o,"strokeWidth",3)/2
    }
    return r.insetBy(dx:-tolerance,dy:-tolerance).contains(p)
        && !r.insetBy(dx:tolerance,dy:tolerance).contains(p)
}
func transformObject(_ object:J,_ old:CGRect,_ new:CGRect)->J {
    var o=object
    let sx=new.width/max(1,old.width),sy=new.height/max(1,old.height)
    func mapped(_ p:CGPoint)->CGPoint {CGPoint(x:new.minX+(p.x-old.minX)*sx,y:new.minY+(p.y-old.minY)*sy)}
    for (x,y) in [("x","y"),("x1","y1"),("x2","y2"),("cx","cy"),("sx","sy"),("lx","ly")] {
        if o[x] != nil {let p=mapped(point(o,x,y));o[x]=p.x;o[y]=p.y}
    }
    if let pts=o["points"] as? [J] {o["points"]=pts.map{p->J in let v=mapped(point(p,"x","y"));return ["x":v.x,"y":v.y]}}
    if o["width"] != nil {o["width"]=n(o,"width")*sx;o["height"]=n(o,"height")*sy}
    if o["size"] != nil {o["size"]=max(8,n(o,"size")*min(sx,sy))}
    if o["fontSize"] != nil {o["fontSize"]=max(8,n(o,"fontSize")*min(sx,sy))}
    return o
}
func moved(_ o:J,_ dx:CGFloat,_ dy:CGFloat)->J {
    let r=objectBounds(o)
    return transformObject(o,r,r.offsetBy(dx:dx,dy:dy))
}
func numberInk(_ explicit:Any?,_ fill:String)->String {
    if let s=explicit as? String{return s}
    let c=color(fill).usingColorSpace(.sRGB)!
    func linear(_ n:CGFloat)->CGFloat {n<=0.04045 ? n/12.92 : pow((n+0.055)/1.055,2.4)}
    let l=0.2126*linear(c.redComponent)+0.7152*linear(c.greenComponent)+0.0722*linear(c.blueComponent)
    return (l+0.05)/0.05 >= 1.05/(l+0.05) ? "#111111" : "#ffffff"
}
func taperedArrow(_ o:J)->NSBezierPath {
    let width=n(o,"strokeWidth",3)
    let end=point(o,"x2","y2"),control=point(o,"cx","cy"),start=point(o,"x1","y1")
    let length=max(1,distance(start,end)),d=max(1,distance(control,end))
    let ux=(end.x-control.x)/d,uy=(end.y-control.y)/d
    let head=min(length*0.45,width*6),neck=CGPoint(x:end.x-ux*head,y:end.y-uy*head)
    var left=[CGPoint](),right=[CGPoint]()
    for i in 0...24 {
        let t=Double(i)/24,u=1-t
        let x=u*u*start.x+2*u*t*control.x+t*t*neck.x,y=u*u*start.y+2*u*t*control.y+t*t*neck.y
        let tx=2*u*(control.x-start.x)+2*t*(neck.x-control.x),ty=2*u*(control.y-start.y)+2*t*(neck.y-control.y)
        let norm=max(1,hypot(tx,ty)),half=max(0.7,width*0.22)+(width*1.15-max(0.7,width*0.22))*t
        left.append(CGPoint(x:x-ty/norm*half,y:y+tx/norm*half));right.append(CGPoint(x:x+ty/norm*half,y:y-tx/norm*half))
    }
    let pts=left+[CGPoint(x:neck.x-uy*width*3.5,y:neck.y+ux*width*3.5),end,
        CGPoint(x:neck.x+uy*width*3.5,y:neck.y-ux*width*3.5)]+right.reversed()
    let path=NSBezierPath();if let p=pts.first {path.move(to:p)}
    for p in pts.dropFirst(){path.line(to:p)};path.close();return path
}
func drawObject(_ o:J,_ base:CGImage,_ origin:CGPoint = .zero) {
    let type=str(o,"type"),ink=color(str(o,"color","#ff3b30")),width=n(o,"strokeWidth",3)
    ink.setStroke();ink.setFill()
    let path=NSBezierPath();path.lineWidth=width;path.lineCapStyle = .round;path.lineJoinStyle = .round
    let intervals:[CGFloat]
    switch str(o,"lineStyle","solid") {
    case "dashed":intervals=[4*width,2.5*width]
    case "dotted":intervals=[0.4*width,2.6*width]
    case "dashDot":intervals=[4*width,2*width,0.4*width,2*width]
    default:intervals=[]
    }
    intervals.withUnsafeBufferPointer{path.setLineDash($0.baseAddress,count:$0.count,phase:0)}
    switch type {
    case "rectangle":path.appendRect(objectBounds(o));path.stroke()
    case "ellipse":path.appendOval(in:objectBounds(o));path.stroke()
    case "line":path.move(to:point(o,"x1","y1"));path.line(to:point(o,"x2","y2"));path.stroke()
    case "arrow":
        if str(o,"lineStyle","solid")=="solid" {taperedArrow(o).fill()}
        else {
            let a=point(o,"x1","y1"),c=point(o,"cx","cy"),z=point(o,"x2","y2")
            path.move(to:a)
            path.curve(to:z,controlPoint1:CGPoint(x:a.x+2*(c.x-a.x)/3,y:a.y+2*(c.y-a.y)/3),
                controlPoint2:CGPoint(x:z.x+2*(c.x-z.x)/3,y:z.y+2*(c.y-z.y)/3))
            path.stroke()
            let angle=atan2(z.y-c.y,z.x-c.x),head=NSBezierPath()
            head.move(to:CGPoint(x:z.x-cos(angle-0.5)*width*6,y:z.y-sin(angle-0.5)*width*6));head.line(to:z)
            head.line(to:CGPoint(x:z.x-cos(angle+0.5)*width*6,y:z.y-sin(angle+0.5)*width*6));head.lineWidth=width;head.stroke()
        }
    case "pen":
        let pts=(o["points"] as? [J] ?? []).map{point($0,"x","y")}
        guard let first=pts.first else {return};path.move(to:first)
        if pts.count>1 {for i in 1..<pts.count {
            if i+1<pts.count {
                let c=pts[i],z=CGPoint(x:(c.x+pts[i+1].x)/2,y:(c.y+pts[i+1].y)/2),a=path.currentPoint
                path.curve(to:z,controlPoint1:CGPoint(x:a.x+2*(c.x-a.x)/3,y:a.y+2*(c.y-a.y)/3),
                    controlPoint2:CGPoint(x:z.x+2*(c.x-z.x)/3,y:z.y+2*(c.y-z.y)/3))
            } else {path.line(to:pts[i])}
        }}
        path.stroke()
    case "text":
        let size=n(o,"fontSize",32)
        var font=NSFont(name:str(o,"fontFamily","PingFang TC"),size:size) ?? NSFont.systemFont(ofSize:size)
        var traits=NSFontTraitMask()
        if b(o,"bold"){traits.insert(.boldFontMask)};if b(o,"italic"){traits.insert(.italicFontMask)}
        if !traits.isEmpty{font=NSFontManager.shared.convert(font,toHaveTrait:traits)}
        let outline=n(o,"outlineWidth")
        var attrs:[NSAttributedString.Key:Any]=[.font:font,.foregroundColor:ink]
        if outline>0 {attrs[.strokeColor]=color(str(o,"outlineColor","#ffffff"));attrs[.strokeWidth] = -outline*100/max(1,size)}
        (str(o,"text") as NSString).draw(at:CGPoint(x:n(o,"x"),y:n(o,"y")-size),withAttributes:attrs)
    case "number":
        let r=objectBounds(o),shape=str(o,"shape")
        let p=shape=="roundedRectangle" ? NSBezierPath(roundedRect:r,xRadius:r.height*0.22,yRadius:r.height*0.22) : NSBezierPath(ovalIn:r)
        p.fill()
        let text=String(Int(n(o,"number",1))) as NSString
        var size=r.height*0.55
        var font=NSFont.systemFont(ofSize:size,weight:.bold)
        let measured=text.size(withAttributes:[.font:font])
        if measured.width>r.width*0.78{size*=r.width*0.78/measured.width;font=NSFont.systemFont(ofSize:size,weight:.bold)}
        let final=text.size(withAttributes:[.font:font])
        text.draw(at:CGPoint(x:r.midX-final.width/2,y:r.midY-final.height/2),
            withAttributes:[.font:font,.foregroundColor:color(numberInk(o["labelColor"],str(o,"color","#ff3b30")))])
    case "mosaic":
        let r=objectBounds(o)
        let local=r.offsetBy(dx:-origin.x,dy:-origin.y).intersection(CGRect(x:0,y:0,width:base.width,height:base.height))
        guard !local.isEmpty,let cropped=base.cropping(to:local) else{return}
        let block=max(2,n(o,"blockSize",12))
        guard let ctx=try? context(max(1,Int(local.width/block)),max(1,Int(local.height/block))) else{return}
        ctx.interpolationQuality = .low;ctx.draw(cropped,in:CGRect(x:0,y:0,width:ctx.width,height:ctx.height))
        if let small=ctx.makeImage() {
            let image=NSImage(cgImage:small,size:local.size)
            NSGraphicsContext.saveGraphicsState();NSGraphicsContext.current?.imageInterpolation = .none
            image.draw(in:local.offsetBy(dx:origin.x,dy:origin.y),from:.zero,operation:.copy,fraction:1,respectFlipped:true,hints:nil)
            NSGraphicsContext.restoreGraphicsState()
        }
    case "magnifier":drawMagnifierObject(o,base,origin)
    default:break
    }
}
/// The pixels a magnifier enlarges: the image with any mosaic already applied,
/// so a magnifier never reveals what a mosaic hides.
func magnifierSource(_ image:CGImage,_ objects:[J])->CGImage {
    let mosaics=objects.filter{str($0,"type")=="mosaic"}
    guard !mosaics.isEmpty,objects.contains(where:{str($0,"type")=="magnifier"}) else{return image}
    return (try? composited(image,mosaics,0)) ?? image
}
func composited(_ image:CGImage,_ objects:[J],_ radius:CGFloat)throws->CGImage {
    let ctx=try context(image.width,image.height)
    let bounds=CGRect(x:0,y:0,width:image.width,height:image.height)
    if radius>0 {ctx.addPath(CGPath(roundedRect:bounds,cornerWidth:radius,cornerHeight:radius,transform:nil));ctx.clip()}
    ctx.draw(image,in:bounds)
    ctx.translateBy(x:0,y:CGFloat(image.height));ctx.scaleBy(x:1,y:-1)
    NSGraphicsContext.saveGraphicsState();NSGraphicsContext.current=NSGraphicsContext(cgContext:ctx,flipped:true)
    let lensSource=magnifierSource(image,objects)
    for object in objects{drawObject(object,str(object,"type")=="magnifier" ? lensSource:image)}
    NSGraphicsContext.restoreGraphicsState()
    guard let result=ctx.makeImage() else {throw NativeError.message("無法產生標註圖片。")}
    return result
}
// MARK: Partial magnifier (same geometry and styles as the Windows selector and the editor)
let magnifierStyles=["cone","arrow","inplace","rectcone","bubble"]
let magnifierScales:[Double]=[1.5,2,3,4]
func magnifierStyleLabel(_ style:String,_ english:Bool)->String {
    switch style {
    case "arrow":return english ? "Circle + arrow" : "圓形＋箭頭"
    case "inplace":return english ? "In-place lens" : "原地放大"
    case "rectcone":return english ? "Rounded box + guide lines" : "圓角方框＋連接線"
    case "bubble":return english ? "Circle callout" : "圓形對話框"
    default:return english ? "Circle + guide lines" : "圓形＋連接線"
    }
}
func formatMagnifierScale(_ scale:Double)->String {
    abs(scale-scale.rounded())<0.01 ? "\(Int(scale.rounded()))×" : String(format:"%.1f×",scale)
}
func nextMagnifierScale(_ scale:Double)->Double {magnifierScales.first{$0>scale+0.01} ?? magnifierScales[0]}
struct MagnifierShape {
    let style:String
    let sx,sy,sw,sh,lx,ly,lw,lh,scale:CGFloat
    var round:Bool {style != "rectcone"}
    init(_ o:J) {
        style=str(o,"style","cone")
        var w=CGFloat(max(8,n(o,"sw",80))),h=CGFloat(max(8,n(o,"sh",80)))
        if style != "rectcone" {let d=max(w,h);w=d;h=d}
        sx=CGFloat(n(o,"sx"));sy=CGFloat(n(o,"sy"));sw=w;sh=h;scale=CGFloat(max(1,n(o,"scale",2)))
        if style=="inplace" {lx=sx;ly=sy} else {lx=CGFloat(n(o,"lx"));ly=CGFloat(n(o,"ly"))}
        lw=w*scale;lh=h*scale
    }
    var sourceRect:CGRect {CGRect(x:sx-sw/2,y:sy-sh/2,width:sw,height:sh)}
    var lensRect:CGRect {CGRect(x:lx-lw/2,y:ly-lh/2,width:lw,height:lh)}
    var bounds:CGRect {sourceRect.union(lensRect)}
    func lensContains(_ p:CGPoint)->Bool {
        round ? hypot(p.x-lx,p.y-ly)<=lw/2+4 : lensRect.insetBy(dx:-4,dy:-4).contains(p)
    }
    func sourceContains(_ p:CGPoint)->Bool {sourceRect.insetBy(dx:-4,dy:-4).contains(p)}
}
/// Places the lens beside the magnified area, inside `area`.
func placeMagnifierLens(_ o:J,_ area:CGRect)->CGPoint {
    var probe=o;probe["lx"]=n(o,"sx");probe["ly"]=n(o,"sy")
    let g=MagnifierShape(probe)
    if g.style=="inplace"{return CGPoint(x:g.sx,y:g.sy)}
    let gap=max(24,min(g.sw,g.sh)*0.4)
    let dx=g.sw/2+g.lw/2+gap,dy=g.sh/2+g.lh/2+gap*0.5
    let candidates=[CGPoint(x:g.sx+dx,y:g.sy-dy),CGPoint(x:g.sx-dx,y:g.sy-dy),CGPoint(x:g.sx+dx,y:g.sy+dy),
        CGPoint(x:g.sx-dx,y:g.sy+dy),CGPoint(x:g.sx+dx,y:g.sy),CGPoint(x:g.sx-dx,y:g.sy)]
    let fits={(c:CGPoint)->Bool in
        c.x-g.lw/2>=area.minX && c.x+g.lw/2<=area.maxX && c.y-g.lh/2>=area.minY && c.y+g.lh/2<=area.maxY}
    let chosen=candidates.first(where:fits) ?? CGPoint(
        x:min(max(candidates[0].x,area.minX+g.lw/2),max(area.minX+g.lw/2,area.maxX-g.lw/2)),
        y:min(max(candidates[0].y,area.minY+g.lh/2),max(area.minY+g.lh/2,area.maxY-g.lh/2)))
    return CGPoint(x:chosen.x.rounded(),y:chosen.y.rounded())
}
func magnifierLensPath(_ g:MagnifierShape,_ unit:CGFloat)->NSBezierPath {
    if g.round {return NSBezierPath(ovalIn:g.lensRect)}
    let r=min(14*unit,g.lh/4)
    return NSBezierPath(roundedRect:g.lensRect,xRadius:r,yRadius:r)
}
/// Draws a magnifier object. `base` holds the pixels under the annotations
/// (with any mosaic applied) and `origin` is its position in object coordinates.
func drawMagnifierObject(_ o:J,_ base:CGImage,_ origin:CGPoint) {
    let g=MagnifierShape(o),ink=color(str(o,"color","#ff3b30")),inkHex=str(o,"color","#ff3b30")
    let unit=max(1,min(g.lw,g.lh)/140),border=CGFloat(max(1,n(o,"strokeWidth",3)))
    let lens=magnifierLensPath(g,unit),shadow=o["shadow"] as? Bool ?? true,badge=o["badge"] as? Bool ?? true
    func stroke(_ path:NSBezierPath,_ c:NSColor,_ width:CGFloat) {
        let copy=path.copy() as! NSBezierPath;copy.lineWidth=width;copy.lineCapStyle = .round;copy.lineJoinStyle = .round
        c.setStroke();copy.stroke()
    }
    func fill(_ path:NSBezierPath,_ c:NSColor) {c.setFill();path.fill()}
    func dropShadow(_ path:NSBezierPath) {
        guard shadow else{return}
        let tint=NSColor.black.withAlphaComponent(0.047)
        for step in 1...5 {
            let copy=path.copy() as! NSBezierPath
            copy.transform(using:AffineTransform(translationByX:0,byY:CGFloat(step)*1.4*unit))
            fill(copy,tint);stroke(copy,tint,CGFloat(step)*2.2*unit)
        }
    }
    func content() {
        fill(lens,.white)
        let local=g.sourceRect.offsetBy(dx:-origin.x,dy:-origin.y)
        let visible=local.intersection(CGRect(x:0,y:0,width:base.width,height:base.height))
        guard !visible.isNull,visible.width>0,visible.height>0,let crop=base.cropping(to:visible) else{return}
        let dest=CGRect(x:g.lensRect.minX+(visible.minX-local.minX)*g.scale,y:g.lensRect.minY+(visible.minY-local.minY)*g.scale,
            width:visible.width*g.scale,height:visible.height*g.scale)
        NSGraphicsContext.saveGraphicsState()
        lens.addClip();NSGraphicsContext.current?.imageInterpolation = .high
        NSImage(cgImage:crop,size:visible.size).draw(in:dest,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
        NSGraphicsContext.restoreGraphicsState()
    }
    func drawBadge(_ center:CGPoint,_ background:String) {
        guard badge else{return}
        let label=formatMagnifierScale(Double(g.scale))
        let height=22*unit,width=(12+8*CGFloat(label.count))*unit
        let pill=CGRect(x:center.x-width/2,y:center.y-height/2,width:width,height:height)
        fill(NSBezierPath(roundedRect:pill,xRadius:height/2,yRadius:height/2),color(background))
        let attrs:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:13*unit,weight:.bold),
            .foregroundColor:color(numberInk(nil,background))]
        let size=(label as NSString).size(withAttributes:attrs)
        (label as NSString).draw(at:CGPoint(x:center.x-size.width/2,y:center.y-size.height/2),withAttributes:attrs)
    }
    let srcR=g.sw/2,lensR=g.lw/2
    let roundBadge=CGPoint(x:g.lx+lensR*0.62,y:g.ly-lensR*0.86)
    switch g.style {
    case "inplace":
        dropShadow(lens);content();stroke(lens,ink,border+1)
        drawBadge(CGPoint(x:g.lx,y:g.ly+lensR-4*unit),"#111827")
    case "bubble":
        let dx=g.lx-g.sx,dy=g.ly-g.sy,length=max(1,hypot(dx,dy)),reach=min(srcR,length)
        let tip=CGPoint(x:g.sx+dx/length*reach,y:g.sy+dy/length*reach)
        let tdx=tip.x-g.lx,tdy=tip.y-g.ly,tailLength=max(1,hypot(tdx,tdy))
        let px = -tdy/tailLength,py=tdx/tailLength,half=max(10,lensR*0.24)
        let b1=CGPoint(x:g.lx+px*half,y:g.ly+py*half),b2=CGPoint(x:g.lx-px*half,y:g.ly-py*half),k=tailLength*0.22
        let m1=CGPoint(x:(b1.x+tip.x)/2+px*k*0.35,y:(b1.y+tip.y)/2+py*k*0.35)
        let m2=CGPoint(x:(b2.x+tip.x)/2+px*k*0.55,y:(b2.y+tip.y)/2+py*k*0.55)
        func quad(_ path:NSBezierPath,_ c:CGPoint,_ end:CGPoint) {
            let start=path.currentPoint
            path.curve(to:end,controlPoint1:CGPoint(x:start.x+2*(c.x-start.x)/3,y:start.y+2*(c.y-start.y)/3),
                controlPoint2:CGPoint(x:end.x+2*(c.x-end.x)/3,y:end.y+2*(c.y-end.y)/3))
        }
        let tail=NSBezierPath();tail.move(to:b1);quad(tail,m1,tip);quad(tail,m2,b2);tail.close()
        let dot=max(3,border)
        fill(NSBezierPath(ovalIn:CGRect(x:g.sx-dot,y:g.sy-dot,width:dot*2,height:dot*2)),ink)
        dropShadow(tail);dropShadow(lens)
        let band=3.5*unit
        for path in [tail,lens]{stroke(path,ink,(band+border)*2)}
        for path in [tail,lens]{stroke(path,.white,band*2)}
        fill(tail,.white);content();drawBadge(roundBadge,inkHex)
    case "arrow":
        stroke(NSBezierPath(ovalIn:CGRect(x:g.sx-srcR,y:g.sy-srcR,width:g.sw,height:g.sw)),ink,border)
        let dx=g.lx-g.sx,dy=g.ly-g.sy,length=max(1,hypot(dx,dy)),ux=dx/length,uy=dy/length
        let start=CGPoint(x:g.sx+ux*(srcR+5*unit),y:g.sy+uy*(srcR+5*unit))
        let end=CGPoint(x:g.lx-ux*(lensR+10*unit),y:g.ly-uy*(lensR+10*unit))
        let head=max(10,border*3.2)
        if (end.x-start.x)*ux+(end.y-start.y)*uy>head {
            let basePoint=CGPoint(x:end.x-ux*head,y:end.y-uy*head),spread=head*0.6
            let shaft=NSBezierPath();shaft.move(to:start);shaft.line(to:basePoint);stroke(shaft,ink,border)
            let arrowTip=NSBezierPath();arrowTip.move(to:end)
            arrowTip.line(to:CGPoint(x:basePoint.x-uy*spread,y:basePoint.y+ux*spread))
            arrowTip.line(to:CGPoint(x:basePoint.x+uy*spread,y:basePoint.y-ux*spread));arrowTip.close();fill(arrowTip,ink)
        }
        dropShadow(lens);content()
        stroke(lens,color("#d1d5db"),border+4);stroke(lens,color("#6b7280"),1)
        drawBadge(roundBadge,inkHex)
    default:
        let guides=NSBezierPath(),marker:NSBezierPath
        if g.round {
            let dx=g.lx-g.sx,dy=g.ly-g.sy,d=hypot(dx,dy)
            if d>abs(lensR-srcR)+0.5 {
                let angle=atan2(dy,dx),spread=acos((srcR-lensR)/d)
                for sign:CGFloat in [1,-1] {
                    let t=angle+sign*spread
                    guides.move(to:CGPoint(x:g.sx+srcR*cos(t),y:g.sy+srcR*sin(t)))
                    guides.line(to:CGPoint(x:g.lx+lensR*cos(t),y:g.ly+lensR*sin(t)))
                }
            }
            marker=NSBezierPath(ovalIn:CGRect(x:g.sx-srcR,y:g.sy-srcR,width:g.sw,height:g.sw))
        } else {
            func corners(_ r:CGRect)->[CGPoint] {
                [CGPoint(x:r.minX,y:r.minY),CGPoint(x:r.maxX,y:r.minY),CGPoint(x:r.maxX,y:r.maxY),CGPoint(x:r.minX,y:r.maxY)]
            }
            let a=corners(g.sourceRect),c=corners(g.lensRect)
            let dx=g.lx-g.sx,dy=g.ly-g.sy,length=max(1,hypot(dx,dy))
            let offsets=a.map{(($0.y-g.sy)*dx-($0.x-g.sx)*dy)/length}
            let high=offsets.indices.max{offsets[$0]<offsets[$1]} ?? 0,low=offsets.indices.min{offsets[$0]<offsets[$1]} ?? 0
            for i in [high,low] {guides.move(to:a[i]);guides.line(to:c[i])}
            let r=min(5*unit,g.sh/4)
            marker=NSBezierPath(roundedRect:g.sourceRect,xRadius:r,yRadius:r)
        }
        stroke(guides,ink.withAlphaComponent(0.75),max(1.2,border*0.4))
        stroke(marker,ink,max(1.5,border*0.65))
        dropShadow(lens);content();stroke(lens,ink,border)
        drawBadge(g.round ? roundBadge : CGPoint(x:g.lx+g.lw/2-22*unit,y:g.ly-g.lh/2),inkHex)
    }
}
