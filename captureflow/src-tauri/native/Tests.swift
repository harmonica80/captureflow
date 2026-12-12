import AppKit
import CoreGraphics

func fixture(_ width:Int,_ height:Int,_ start:Int=0)throws->CGImage {
    var data=[UInt8](repeating:255,count:width*height*4)
    for y in 0..<height {for x in 0..<width {
        let i=(y*width+x)*4,row=y+start
        data[i]=UInt8((row*37)%256);data[i+1]=UInt8((row*71)%256);data[i+2]=UInt8((x*13+row*23)%256)
    }}
    guard let provider=CGDataProvider(data:Data(data) as CFData),
          let image=CGImage(width:width,height:height,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:width*4,
            space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),
            provider:provider,decode:nil,shouldInterpolate:false,intent:.defaultIntent) else {
        throw NativeError.message("fixture creation failed")
    }
    return image
}
func renderingTests()throws->J {
    let pen:J=["type":"pen","strokeWidth":2,"points":[["x":0,"y":0],["x":100,"y":100],["x":200,"y":0]]]
    try check(hitObject(pen,CGPoint(x:87.5,y:62.5),2),"smoothed pen must hit the rendered Bezier curve")
    try check(!hitObject(pen,CGPoint(x:10,y:80),2),"smoothed pen must reject empty enclosed space")
    let first=try fixture(64,80),next=try fixture(64,80,40)
    let shared=try overlap(first,next)
    try check(shared==40,"vertical overlap must use top-to-bottom image rows")
    let combined=try appendImage(first,next,shared)
    try check(combined.width==64 && combined.height==120,"stitched image dimensions")
    let bytes=try pixels(combined),expected=try pixels(try fixture(64,120))
    try check(bytes==expected,"stitched pixels must equal the original unscrolled content")

    let source=try fixture(900,500)
    let qa=ProcessInfo.processInfo.environment["CAPTUREFLOW_QA_DIR"]
    let temp=qa ?? (NSTemporaryDirectory()+"captureflow-tests-"+UUID().uuidString)
    try FileManager.default.createDirectory(atPath:temp,withIntermediateDirectories:true)
    defer{if qa==nil{try? FileManager.default.removeItem(atPath:temp)}}
    try writePNG(source,temp+"/desktop.png")
    let request:J=["virtualDesktop":["x":-100,"y":0,"width":900,"height":500],"scale":1,
        "imagePath":temp+"/desktop.png","outputPath":temp+"/selection.png","previewPath":temp+"/preview.png",
        "preferencesPath":temp+"/preferences.json","english":false]
    try saveJSON(["number":99],temp+"/preferences.json")
    let canvas=try SelectorView(request)
    try check(canvas.numberValue==1,"each capture starts a new number sequence")
    canvas.selection=CGRect(x:100,y:80,width:600,height:320)
    canvas.objects=[
        ["id":"rect","type":"rectangle","x":130,"y":100,"width":70,"height":50,"color":"#ff3b30","strokeWidth":4],
        ["id":"arrow","type":"arrow","x1":220,"y1":150,"x2":350,"y2":200,"cx":300,"cy":80,"color":"#ffb000","strokeWidth":4],
        ["id":"pen","type":"pen","points":[["x":140,"y":200],["x":170,"y":220],["x":190,"y":200]],"color":"#1687ff","strokeWidth":5],
        ["id":"number","type":"number","x":420,"y":150,"number":12,"size":40,"labelColor":"#ffffff","shape":"roundedRectangle","color":"#1687ff","strokeWidth":3],
        ["id":"text","type":"text","x":150,"y":310,"text":"繁體中文 CaptureFlow","fontSize":30,"fontFamily":"PingFang TC","color":"#111111","outlineColor":"#ffffff","outlineWidth":2,"strokeWidth":3],
        ["id":"mosaic","type":"mosaic","x":500,"y":230,"width":100,"height":80,"blockSize":12,"color":"#111111","strokeWidth":3]
    ]
    canvas.radius=20
    let result=try canvas.makeResult(true)
    let crop=try cgImage(temp+"/selection.png"),preview=try cgImage(temp+"/preview.png")
    try check(crop.width==600 && crop.height==320,"native selection export dimensions")
    try check(rect(result["selection"])==CGRect(x:0,y:80,width:600,height:320),"selection retains global negative desktop origin")
    let objects=result["objects"] as? [J] ?? []
    try check(objects.count==6 && n(objects[0],"x")==30 && n(objects[0],"y")==20,"editable object coordinates are crop relative")
    try check(b(result,"pin"),"pin handoff")
    let rgba=try pixels(crop)
    try check(rgba[3]==0,"rounded selection retains transparent corner")
    try check(try pixels(preview) != rgba,"native annotations are included in the composited preview")

    // Exercise AppKit views and the Windows-style toolbar without reading a user's display.
    canvas.show();canvas.overlay.display()
    func snapshot(_ name:String)throws {
        guard let bitmap=canvas.bitmapImageRepForCachingDisplay(in:canvas.bounds) else {
            throw NativeError.message("selector view cannot render")
        }
        canvas.cacheDisplay(in:canvas.bounds,to:bitmap)
        if let png=bitmap.representation(using:.png,properties:[:]) {try png.write(to:URL(fileURLWithPath:temp+"/"+name))}
    }
    try snapshot("native-selector.png")
    guard let layout=canvas.toolbarLayout() else {throw NativeError.message("self-test: toolbar layout missing")}
    try check(layout.bounds.height==toolSize && layout.bounds.width==toolSize*21,"toolbar is one row of twenty-one 44 pt buttons")
    try check(layout.monitor.contains(layout.bounds),"toolbar stays on its display")
    if let bitmap=canvas.bitmapImageRepForCachingDisplay(in:layout.bounds) {
        canvas.cacheDisplay(in:layout.bounds,to:bitmap)
        if let png=bitmap.representation(using:.png,properties:[:]) {try png.write(to:URL(fileURLWithPath:temp+"/native-toolbar.png"))}
    }
    func center(_ button:String)->CGPoint {
        let c=canvas.cell(layout,SelectorView.allButtons.firstIndex(of:button)!);return CGPoint(x:c.midX,y:c.midY)
    }
    try check(canvas.hitToolbar(center("rectangle"),layout)=="rectangle","toolbar hit testing")
    let count=canvas.objects.count
    canvas.press("rectangle")
    try check(canvas.tool=="rectangle","toolbar button selects the rectangle tool")
    canvas.press("rectangle");try check(canvas.tool==nil,"pressing the active tool again deselects it")
    canvas.press("rectangle")
    func event(_ type:NSEvent.EventType,_ p:CGPoint)->NSEvent {
        NSEvent.mouseEvent(with:type,location:CGPoint(x:p.x/canvas.scale,y:canvas.bounds.height-p.y/canvas.scale),
            modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:canvas.overlay.windowNumber,
            context:nil,eventNumber:1,clickCount:1,pressure:1)!
    }
    canvas.mouseDown(with:event(.leftMouseDown,CGPoint(x:250,y:260)))
    canvas.mouseDragged(with:event(.leftMouseDragged,CGPoint(x:330,y:300)))
    canvas.mouseUp(with:event(.leftMouseUp,CGPoint(x:330,y:300)))
    try check(canvas.objects.count==count+1 && str(canvas.objects.last!,"type")=="rectangle","native pointer events create an editable rectangle")
    canvas.undoAction(nil);try check(canvas.objects.count==count,"native undo restores preceding document")
    canvas.redoAction(nil);try check(canvas.objects.count==count+1,"native redo restores the new annotation")
    let style=canvas.lineStyle;canvas.press("style");try check(canvas.lineStyle != style,"line style button cycles")
    let before=canvas.size;canvas.press("thicker");try check(canvas.size==before+1,"thickness spinner increases width")
    canvas.press("color");try check(canvas.colorTarget=="main","colour button opens the palette")
    try snapshot("native-palette.png")
    canvas.applyColor("main","#187bff");canvas.colorTarget=nil
    try check(canvas.ink=="#187bff","palette colour applies")
    canvas.press("number");canvas.press("numberLabel")
    try check(canvas.colorTarget=="numberLabel","number text colour opens its palette")
    canvas.applyColor("numberLabel",nil);canvas.colorTarget=nil
    try check(canvas.labelInk==nil,"number text colour can be automatic")
    canvas.press("text");try check(canvas.toolbarLayout()?.properties != nil,"text tool shows the outline row")
    canvas.press("text")
    // Partial magnifier: drag over an area, a callout lens appears beside it.
    canvas.press("magnifier");try check(canvas.tool=="magnifier","toolbar selects the magnifier")
    try check(canvas.toolbarLayout()?.properties != nil,"magnifier tool shows its style row")
    let beforeMagnifier=canvas.objects.count
    canvas.mouseDown(with:event(.leftMouseDown,CGPoint(x:600,y:100)))
    canvas.mouseDragged(with:event(.leftMouseDragged,CGPoint(x:640,y:140)))
    canvas.mouseUp(with:event(.leftMouseUp,CGPoint(x:640,y:140)))
    try check(canvas.objects.count==beforeMagnifier+1,"dragging with the magnifier adds a magnifier")
    if let lens=canvas.objects.last,str(lens,"type")=="magnifier" {
        let g=MagnifierShape(lens)
        try check(g.sx==620 && g.sy==120 && g.sw==40 && g.scale==2,"magnifier source follows the dragged area")
        try check(canvas.selection!.contains(g.lensRect),"lens is placed inside the selection")
        try check(!g.lensRect.intersects(g.sourceRect),"lens sits beside the magnified area")
        try check(hitObject(lens,CGPoint(x:g.lx,y:g.ly),2),"magnifier lens is hit-testable")
        let shifted=moved(lens,-100,-80)
        try check(n(shifted,"sx")==520 && n(shifted,"lx")==g.lx-100,"export shifts the source and lens together")
        canvas.selected=canvas.objects.count-1
        canvas.changeMagnifier("style:arrow");try check(str(canvas.objects.last!,"style")=="arrow","style button restyles the selected magnifier")
        canvas.changeMagnifier("menu");try check(canvas.magnifierMenu,"zoom drop-down opens its menu")
        if let l=canvas.toolbarLayout() {
            let items=canvas.magnifierMenuItems(l)
            try check(items.count==4,"zoom menu lists four zoom levels")
            try snapshot("native-magnifier-menu.png")
            canvas.mouseDown(with:event(.leftMouseDown,CGPoint(x:items[2].midX*canvas.scale,y:items[2].midY*canvas.scale)))
            canvas.mouseUp(with:event(.leftMouseUp,CGPoint(x:items[2].midX*canvas.scale,y:items[2].midY*canvas.scale)))
        }
        try check(!canvas.magnifierMenu && n(canvas.objects.last!,"scale")==3,"choosing 3× in the menu sets the selected magnifier's zoom")
        // With the magnifier tool still active, pressing on the lens moves it instead of drawing a new one.
        let moving=canvas.objects.last!,lensBefore=MagnifierShape(moving),countBefore=canvas.objects.count
        canvas.mouseDown(with:event(.leftMouseDown,CGPoint(x:lensBefore.lx,y:lensBefore.ly)))
        canvas.mouseDragged(with:event(.leftMouseDragged,CGPoint(x:lensBefore.lx+10,y:lensBefore.ly+6)))
        canvas.mouseUp(with:event(.leftMouseUp,CGPoint(x:lensBefore.lx+10,y:lensBefore.ly+6)))
        let lensAfter=MagnifierShape(canvas.objects.last!)
        try check(canvas.objects.count==countBefore && abs(lensAfter.lx-lensBefore.lx-10)<0.5 && lensAfter.sx==lensBefore.sx,"pressing a magnifier with its tool active moves the lens")
        try snapshot("native-magnifier.png")
        canvas.selected=nil
    } else {try check(false,"magnifier object created")}
    let magnifierResult=try canvas.makeResult(false)
    try check((magnifierResult["objects"] as? [J] ?? []).contains{str($0,"type")=="magnifier"},"magnifier is handed to the editor")
    canvas.objects.removeLast();canvas.press("magnifier")
    canvas.radius=0;canvas.selected=nil
    let wheel=CGEvent(scrollWheelEvent2Source:nil,units:.line,wheelCount:1,wheel1:3,wheel2:0,wheel3:0)
    if let wheel=wheel,let scroll=NSEvent(cgEvent:wheel) {
        canvas.scrollWheel(with:scroll);try check(canvas.radius != 0,"wheel adjusts corner radius")
    }
    canvas.radius=20
    if let r=canvas.selection {canvas.selection=CGRect(x:r.minX+0.4,y:r.minY+0.6,width:r.width-0.7,height:r.height-0.3)}
    canvas.toggleLong(nil)
    if let r=canvas.selection,let first=canvas.previous {
        try check(r==r.integral && first.width==Int(r.width) && first.height==Int(r.height),"scrolling capture snaps a fractional selection to whole pixels")
        let next=try canvas.sized(first,CGSize(width:first.width,height:first.height))
        try check((try? overlap(first,next))==next.height,"identical scrolling frames are accepted")
        let tweak=try context(first.width,first.height)
        tweak.draw(first,in:CGRect(x:0,y:0,width:first.width,height:first.height))
        tweak.setFillColor(NSColor.red.cgColor);tweak.fill(CGRect(x:first.width/3,y:first.height/2,width:24,height:12))
        if let changed=tweak.makeImage() {
            try check((try? overlap(first,changed))==changed.height,"a small change without scrolling is not stitched as a shift")
        }
        // Detailed content scrolled by an odd number of rows must align exactly.
        let page=try context(320,600)
        var seed:UInt64=7
        for y in stride(from:0,to:600,by:3) {for x in stride(from:0,to:320,by:3) {
            seed=seed&*6364136223846793005&+1442695040888963407
            page.setFillColor(CGColor(red:CGFloat(seed>>56)/255,green:CGFloat((seed>>48)&255)/255,blue:CGFloat((seed>>40)&255)/255,alpha:1))
            page.fill(CGRect(x:x,y:y,width:3,height:3))
        }}
        if let full=page.makeImage(),let top=full.cropping(to:CGRect(x:0,y:0,width:320,height:240)),
           let lower=full.cropping(to:CGRect(x:0,y:137,width:320,height:240)) {
            try check((try? overlap(top,lower))==240-137,"detailed content aligns at the exact scrolled row")
            // Scrolling back up and down again re-locates the page without duplicates.
            var stitched=top,last=0
            for y in [100,200,120,40,0,160,300,260,360] {
                guard let frame=full.cropping(to:CGRect(x:0,y:y,width:320,height:240)),
                      let offset=try locate(stitched,frame,last) else {try check(false,"frame at \(y) is located");continue}
                try check(offset==y,"frame at \(y) is located at \(offset)")
                if offset+240>stitched.height {stitched=try appendImage(stitched,frame,stitched.height-offset)}
                last=offset
            }
            try check(stitched.height==600,"up and down scrolling stitches each row once")
            // A jump far back up beyond one viewport is found by the full search.
            if let frame=full.cropping(to:CGRect(x:0,y:20,width:320,height:240)) {
                try check((try locate(stitched,frame,last))==20,"a far jump back up is re-located")
            }
        }
    } else {try check(false,"scrolling capture starts")}
    canvas.toggleLong(nil)
    canvas.toggleLong(nil);try check(canvas.toolbarButtons.count==4,"scrolling capture keeps only the capture buttons")
    try snapshot("native-long.png")
    canvas.toggleLong(nil)
    canvas.overlay.orderOut(nil)

    let sticker=try StickerController(["record":["id":101,"imagePath":temp+"/preview.png",
        "projectPath":temp+"/sample.captureflow.json","x":40,"y":40,"width":300,"height":160,
        "opacity":200,"locked":false,"clickThrough":false]])
    sticker.toolbarClick(CGPoint(x:20,y:20));try check(sticker.locked,"sticker lock")
    sticker.toolbarClick(CGPoint(x:180,y:20));try check(sticker.window.ignoresMouseEvents,"sticker click-through")
    sticker.togglePass(nil);sticker.toggleLock(nil)
    let width=sticker.window.frame.width;sticker.zoom(1.08)
    try check(sticker.window.frame.width>width,"sticker resize")
    sticker.toolbarClick(CGPoint(x:80,y:20));try check(n(sticker.record,"opacity")==184,"sticker opacity button")
    sticker.bar.display()
    if let bitmap=sticker.bar.bitmapImageRepForCachingDisplay(in:sticker.bar.bounds) {
        sticker.bar.cacheDisplay(in:sticker.bar.bounds,to:bitmap)
        if let png=bitmap.representation(using:.png,properties:[:]) {try png.write(to:URL(fileURLWithPath:temp+"/native-sticker-toolbar.png"))}
    }
    sticker.shutdown()
    return ["passed":true,"checks":performedChecks]
}