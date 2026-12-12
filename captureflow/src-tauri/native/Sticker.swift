import AppKit
import CoreGraphics

final class StickerView:NSView {
    weak var owner:StickerController?
    var image:NSImage
    var dragStart=CGPoint.zero,initial=CGRect.zero,resizing=false
    override var isFlipped:Bool{true}
    override var acceptsFirstResponder:Bool{true}
    init(_ image:NSImage){self.image=image;super.init(frame:.zero)}
    required init?(coder:NSCoder){fatalError()}
    override func draw(_ dirtyRect:NSRect) {
        NSColor.clear.setFill();bounds.fill(using:.copy)
        image.draw(in:bounds,from:.zero,operation:.sourceOver,
            fraction:CGFloat(n(owner?.record ?? [:],"opacity",255)/255),respectFlipped:true,hints:nil)
        selectionGreen.setStroke();let border=NSBezierPath(rect:bounds.insetBy(dx:1,dy:1));border.lineWidth=2;border.stroke()
    }
    override func mouseDown(with event:NSEvent) {
        guard let owner=owner,!owner.locked else{return}
        if event.clickCount==2 {owner.edit(nil);return}
        let point=convert(event.locationInWindow,from:nil)
        resizing=point.x>bounds.maxX-18 && point.y>bounds.maxY-18
        if resizing {dragStart=NSEvent.mouseLocation;initial=owner.window.frame}
        else{owner.window.performDrag(with:event)}
    }
    override func mouseDragged(with event:NSEvent) {
        guard resizing,let owner=owner,!owner.locked else{return}
        let mouse=NSEvent.mouseLocation
        let width=max(60,min(4000,initial.width+mouse.x-dragStart.x))
        let ratio=initial.height/max(1,initial.width),height=max(40,width*ratio)
        owner.window.setFrame(CGRect(x:initial.minX,y:initial.maxY-height,width:width,height:height),display:true)
    }
    override func mouseUp(with event:NSEvent) {resizing=false;owner?.stateChanged()}
    override func scrollWheel(with event:NSEvent) {owner?.wheel(event)}
    override func keyDown(with event:NSEvent) {owner?.key(event)}
}
/// Sticker toolbar drawn like the Windows one: a 40 pt light strip with
/// lock, opacity −/+, click-through, a status text, edit and close.
final class StickerBar:NSView {
    weak var owner:StickerController?
    var pointer=CGPoint(x:-1,y:-1)
    override var isFlipped:Bool{true}
    override func updateTrackingAreas() {
        trackingAreas.forEach{removeTrackingArea($0)}
        addTrackingArea(NSTrackingArea(rect:bounds,options:[.mouseMoved,.mouseEnteredAndExited,.activeAlways],owner:self,userInfo:nil))
    }
    override func mouseMoved(with event:NSEvent){pointer=convert(event.locationInWindow,from:nil);needsDisplay=true}
    override func mouseExited(with event:NSEvent){pointer=CGPoint(x:-1,y:-1);needsDisplay=true}
    override func mouseDown(with event:NSEvent){owner?.toolbarClick(convert(event.locationInWindow,from:nil))}
    override func scrollWheel(with event:NSEvent){owner?.wheel(event)}
    override func keyDown(with event:NSEvent){owner?.key(event)}
    override func draw(_ dirtyRect:NSRect) {
        guard let owner=owner else{return}
        rgb(0xf5f6f7).setFill();bounds.fill()
        let ink=rgb(0x242a31)
        for x:CGFloat in [0,52,104,156,bounds.width-101,bounds.width-49] where x<bounds.width {
            let cellWidth:CGFloat=x>=bounds.width-101 ? (x==bounds.width-49 ? 49:52):52
            let cell=CGRect(x:x,y:0,width:cellWidth,height:40)
            if cell.contains(pointer) && (x != bounds.width-101 || owner.editable){rgb(0xe0ede6).setFill();cell.insetBy(dx:1,dy:2).fill()}
        }
        rgb(0x3088e8).setStroke();let frame=NSBezierPath(rect:CGRect(x:1,y:1,width:bounds.width-2,height:38));frame.lineWidth=2;frame.stroke()
        let line=NSBezierPath();line.lineWidth=1.6;line.lineCapStyle = .round;line.lineJoinStyle = .round
        func seg(_ x1:CGFloat,_ y1:CGFloat,_ x2:CGFloat,_ y2:CGFloat){line.move(to:CGPoint(x:x1,y:y1));line.line(to:CGPoint(x:x2,y:y2))}
        if owner.locked {
            line.appendRoundedRect(CGRect(x:18,y:19,width:16,height:11),xRadius:1.5,yRadius:1.5)
            line.appendOval(in:CGRect(x:20.5,y:9.5,width:11,height:13))
        } else {
            for s in [(17,20,35,20),(17,20,21,16),(17,20,21,24),(35,20,31,16),(35,20,31,24),(26,11,26,29),(26,11,22,15),(26,11,30,15),(26,29,22,25),(26,29,30,25)] as [(CGFloat,CGFloat,CGFloat,CGFloat)] {seg(s.0,s.1,s.2,s.3)}
        }
        for (x,plus) in [(CGFloat(78),false),(CGFloat(130),true)] {
            let drop:[(CGFloat,CGFloat)]=[(-7,1),(0,-9),(7,1),(6,7),(2,10),(-2,10),(-6,7),(-7,1)]
            for (a,c) in zip(drop,drop.dropFirst()){seg(x+a.0,20+a.1,x+c.0,20+c.1)}
            seg(x+9,26,x+17,26);if plus{seg(x+13,22,x+13,30)}
        }
        for s in [(169,11,169,29),(169,11,183,22),(183,22,176,23),(176,23,180,29),(176,23,169,29)] as [(CGFloat,CGFloat,CGFloat,CGFloat)] {seg(s.0,s.1,s.2,s.3)}
        if owner.passthrough{seg(165,12,185,28);seg(185,12,165,28)}
        let close=bounds.width-25;seg(close-7,13,close+7,27);seg(close+7,13,close-7,27)
        ink.setStroke();line.stroke()
        rgb(0xc6cbd0).setFill()
        for x in [53,105,157,209,bounds.width-102,bounds.width-49] as [CGFloat] {CGRect(x:x,y:8,width:1,height:24).fill()}
        let attrs:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:13),.foregroundColor:ink]
        let status=owner.passthrough ? "穿透中" : "\(owner.scalePercent)%   α\(Int((n(owner.record,"opacity",255)/255*100).rounded()))%"
        (status as NSString).draw(at:CGPoint(x:218,y:11),withAttributes:attrs)
        if owner.editable{("編輯" as NSString).draw(at:CGPoint(x:bounds.width-94,y:11),withAttributes:attrs)}
    }
}
final class StickerController:NSObject,NSWindowDelegate {
    var record:J
    var window:KeyWindow!
    var toolbar:KeyWindow!
    var view:StickerView!
    var bar:StickerBar!
    var visibility:Timer?
    var closing=false,updating=false
    var locked:Bool{b(record,"locked")}
    var passthrough:Bool{b(record,"clickThrough")}
    var editable:Bool{record["projectPath"] is String}
    var primaryHeight:CGFloat{CGDisplayBounds(CGMainDisplayID()).height}
    var scalePercent:Int {
        let pixels=CGFloat(view.image.representations.first?.pixelsWide ?? Int(view.image.size.width))
        let backing=window.screen?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1
        return Int((window.frame.width/max(1,pixels/backing)*100).rounded())
    }
    init(_ request:J)throws {
        record=request["record"] as? J ?? [:]
        super.init()
        guard let image=NSImage(contentsOfFile:str(record,"imagePath")) else {throw NativeError.message("無法讀取貼圖圖片。")}
        let width=max(60,n(record,"width",image.size.width)),height=max(40,n(record,"height",image.size.height))
        let bounds=CGRect(x:n(record,"x"),y:primaryHeight-n(record,"y")-height,width:width,height:height)
        window=KeyWindow(contentRect:bounds,styleMask:[.borderless],backing:.buffered,defer:false)
        window.isOpaque=false;window.backgroundColor = .clear;window.hasShadow=true;window.isReleasedWhenClosed=false
        window.level = .floating;window.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary]
        window.delegate=self
        view=StickerView(image);view.owner=self;window.contentView=view
        bar=StickerBar(frame:CGRect(x:0,y:0,width:435,height:40));bar.owner=self
        toolbar=KeyWindow(contentRect:bar.bounds,styleMask:[.borderless],backing:.buffered,defer:false)
        toolbar.contentView=bar;toolbar.level = .floating;toolbar.isReleasedWhenClosed=false
        toolbar.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary];toolbar.appearance=NSAppearance(named:.aqua)
        NSApp.setActivationPolicy(.accessory)
        refresh();clampVisible();window.orderFrontRegardless()
        // Like Windows, show the toolbar only while the pointer is over the sticker or the toolbar.
        visibility=Timer.scheduledTimer(withTimeInterval:0.1,repeats:true){[weak self] _ in self?.updateToolbarVisibility()}
        stateChanged("ready")
        DispatchQueue.global(qos:.userInitiated).async{[weak self] in
            while let line=readLine() {
                guard let data=line.data(using:.utf8),let message=try? JSONSerialization.jsonObject(with:data) as? J else{continue}
                DispatchQueue.main.async{self?.command(message)}
            }
            DispatchQueue.main.async{self?.shutdown()}
        }
    }
    func updateToolbarVisibility() {
        guard !closing else{return}
        let mouse=NSEvent.mouseLocation
        let show=window.frame.contains(mouse) || toolbar.frame.insetBy(dx:-6,dy:-6).contains(mouse)
        if show && !toolbar.isVisible{positionToolbar();toolbar.orderFrontRegardless()}
        else if !show && toolbar.isVisible{toolbar.orderOut(nil)}
    }
    func refresh() {
        window.ignoresMouseEvents=passthrough
        bar.needsDisplay=true;view.needsDisplay=true;positionToolbar()
    }
    func positionToolbar() {
        guard toolbar != nil else{return}
        let frame=window.frame
        let union=NSScreen.screens.reduce(CGRect.null){$0.union($1.frame)}
        let w=min(435,union.width),h:CGFloat=40
        if toolbar.frame.width != w{toolbar.setContentSize(CGSize(width:w,height:h));bar.frame=CGRect(x:0,y:0,width:w,height:h)}
        let x=min(max(frame.midX-w/2,union.minX),union.maxX-w)
        let y:CGFloat
        if frame.maxY+44<=union.maxY{y=frame.maxY+4}
        else if frame.minY-44>=union.minY{y=frame.minY-44}
        else{y=frame.maxY-h}
        toolbar.setFrameOrigin(CGPoint(x:x,y:y))
    }
    func clampVisible() {
        let screens=NSScreen.screens
        guard !screens.contains(where:{$0.visibleFrame.intersects(window.frame)}),let screen=screens.first else{return}
        window.setFrameOrigin(CGPoint(x:screen.visibleFrame.minX+30,y:screen.visibleFrame.maxY-window.frame.height-100))
    }
    func stateChanged(_ event:String="state") {
        if updating || closing || toolbar==nil || bar==nil{return}
        let r=window.frame
        record["x"]=Int(r.minX.rounded());record["y"]=Int((primaryHeight-r.maxY).rounded())
        record["width"]=Int(r.width.rounded());record["height"]=Int(r.height.rounded())
        emit(["event":event,"record":record]);refresh()
    }
    func windowDidMove(_ notification:Notification){stateChanged()}
    func windowDidResize(_ notification:Notification){stateChanged()}
    func toolbarClick(_ p:CGPoint) {
        let width=bar.bounds.width
        guard p.y<40 else{return}
        if p.x>=width-48{close(nil)}
        else if p.x<52{toggleLock(nil)}
        else if p.x<104{adjustOpacity(-16)}
        else if p.x<156{adjustOpacity(16)}
        else if p.x<208{togglePass(nil)}
        else if p.x>=width-101 && p.x<width-49{edit(nil)}
    }
    func wheel(_ event:NSEvent) {
        let delta=event.hasPreciseScrollingDeltas ? event.scrollingDeltaY/10 : event.scrollingDeltaY
        if event.modifierFlags.contains(.command){if abs(delta)>=1{adjustOpacity(delta>0 ? 16:-16)}}
        else{zoom(pow(2,Double(delta)/18))}
    }
    func key(_ event:NSEvent) {
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "l":toggleLock(nil)
        case "p":togglePass(nil)
        default:if event.keyCode==53{close(nil)}
        }
    }
    @objc func toggleLock(_ sender:Any?){record["locked"] = !locked;stateChanged()}
    @objc func togglePass(_ sender:Any?){record["clickThrough"] = !passthrough;stateChanged()}
    func adjustOpacity(_ delta:Int){record["opacity"]=max(48,min(255,Int(n(record,"opacity",255))+delta));stateChanged()}
    @objc func edit(_ sender:Any?){
        if editable {emit(["event":"edit","record":record])}
        else{emit(["event":"error","message":"此貼圖沒有可編輯的專案資料。"])}
    }
    func zoom(_ factor:Double) {
        if locked{return}
        let old=window.frame
        let width=max(60,min(4000,old.width*factor)),height=max(40,width*old.height/max(1,old.width))
        window.setFrame(CGRect(x:old.midX-width/2,y:old.midY-height/2,width:width,height:height),display:true)
        stateChanged()
    }
    @objc func close(_ sender:Any?){
        if closing{return};closing=true;visibility?.invalidate()
        emit(["event":"close","record":record]);window.orderOut(nil);toolbar.orderOut(nil);NSApp.stop(nil)
    }
    func shutdown(){closing=true;visibility?.invalidate();window.orderOut(nil);toolbar.orderOut(nil);NSApp.stop(nil)}
    func command(_ value:J) {
        switch str(value,"action") {
        case "shutdown":shutdown()
        case "unpin":close(nil)
        case "replace":
            if let image=NSImage(contentsOfFile:str(value,"imagePath")) {
                updating=true
                record["imagePath"]=str(value,"imagePath");record["projectPath"]=value["projectPath"]
                view.image=image
                let old=window.frame,h=max(1,old.width*image.size.height/max(1,image.size.width))
                window.setFrame(CGRect(x:old.minX,y:old.maxY-h,width:old.width,height:h),display:true)
                updating=false;stateChanged()
            } else{emit(["event":"error","message":"無法更新貼圖圖片。"])}
        default:break
        }
    }
}