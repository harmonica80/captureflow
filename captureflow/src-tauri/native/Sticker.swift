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
        if owner?.locked == false {
            NSColor.white.setStroke();NSBezierPath(rect:bounds.insetBy(dx:1,dy:1)).stroke()
        }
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
    override func scrollWheel(with event:NSEvent) {
        guard let owner=owner,!owner.locked else{return}
        owner.zoom(pow(2,Double(event.scrollingDeltaY)/180))
    }
    override func keyDown(with event:NSEvent) {
        if event.keyCode==53{owner?.close(nil)}
        else if event.modifierFlags.contains(.command) && event.charactersIgnoringModifiers=="c"{owner?.copy(nil)}
    }
}
final class StickerController:NSObject,NSWindowDelegate {
    var record:J
    var window:KeyWindow!
    var toolbar:KeyWindow!
    var view:StickerView!
    var lockButton:CFButton!,passButton:CFButton!,info:NSTextField!
    var closing=false,updating=false
    var locked:Bool{b(record,"locked")}
    var passthrough:Bool{b(record,"clickThrough")}
    var primaryHeight:CGFloat{CGDisplayBounds(CGMainDisplayID()).height}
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
        let content=BarView(frame:CGRect(x:0,y:0,width:564,height:72))
        toolbar=KeyWindow(contentRect:content.bounds,styleMask:[.borderless],backing:.buffered,defer:false)
        toolbar.contentView=content;toolbar.level = .floating;toolbar.isReleasedWhenClosed=false
        toolbar.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary];toolbar.appearance=NSAppearance(named:.darkAqua)
        var x:CGFloat=4
        func add(_ control:NSView,_ width:CGFloat) {control.frame=CGRect(x:x,y:38,width:width,height:28);content.addSubview(control);x+=width+4}
        lockButton=button("",self,#selector(toggleLock(_:)),78);add(lockButton,78)
        passButton=button("",self,#selector(togglePass(_:)),88);add(passButton,88)
        add(button("編輯",self,#selector(edit(_:)),56),56)
        add(button("−",self,#selector(smaller(_:)),30),30);add(button("+",self,#selector(larger(_:)),30),30)
        add(button("複製",self,#selector(copy(_:)),56),56)
        add(button("取消置頂",self,#selector(unpin(_:)),78),78)
        add(button("關閉",self,#selector(close(_:)),56),56)
        let opacityLabel=label("透明度");opacityLabel.frame=CGRect(x:8,y:9,width:48,height:20);content.addSubview(opacityLabel)
        let slider=NSSlider(value:n(record,"opacity",255),minValue:40,maxValue:255,target:self,action:#selector(opacity(_:)))
        slider.frame=CGRect(x:58,y:8,width:180,height:23);content.addSubview(slider)
        info=label("");info.frame=CGRect(x:250,y:9,width:300,height:20);content.addSubview(info)
        NSApp.setActivationPolicy(.accessory)
        refresh();clampVisible();window.orderFrontRegardless();toolbar.orderFrontRegardless()
        stateChanged("ready")
        DispatchQueue.global(qos:.userInitiated).async{[weak self] in
            while let line=readLine() {
                guard let data=line.data(using:.utf8),let message=try? JSONSerialization.jsonObject(with:data) as? J else{continue}
                DispatchQueue.main.async{self?.command(message)}
            }
            DispatchQueue.main.async{self?.shutdown()}
        }
    }
    func refresh() {
        window.ignoresMouseEvents=passthrough
        lockButton.title=locked ? "☑ 已鎖定":"☐ 未鎖定";lockButton.marked=locked
        passButton.title=passthrough ? "☑ 已穿透":"☐ 未穿透";passButton.marked=passthrough
        info.stringValue="\(Int(window.frame.width)) × \(Int(window.frame.height)) · \(Int(n(record,"opacity",255)*100/255))%"
        view.needsDisplay=true;positionToolbar()
    }
    func positionToolbar() {
        guard toolbar != nil else{return}
        let frame=window.frame
        let screen=NSScreen.screens.first(where:{$0.frame.intersects(frame)}) ?? NSScreen.main!
        let bounds=screen.visibleFrame,w=toolbar.frame.width,h=toolbar.frame.height
        toolbar.setFrameOrigin(CGPoint(x:max(bounds.minX,min(bounds.maxX-w,frame.midX-w/2)),
            y:max(bounds.minY,min(bounds.maxY-h,frame.maxY+4))))
    }
    func clampVisible() {
        let screens=NSScreen.screens
        guard !screens.contains(where:{$0.visibleFrame.intersects(window.frame)}),let screen=screens.first else{return}
        window.setFrameOrigin(CGPoint(x:screen.visibleFrame.minX+30,y:screen.visibleFrame.maxY-window.frame.height-100))
    }
    func stateChanged(_ event:String="state") {
        if updating || closing || toolbar==nil || lockButton==nil{return}
        let r=window.frame
        record["x"]=Int(r.minX.rounded());record["y"]=Int((primaryHeight-r.maxY).rounded())
        record["width"]=Int(r.width.rounded());record["height"]=Int(r.height.rounded())
        emit(["event":event,"record":record]);refresh()
    }
    func windowDidMove(_ notification:Notification){stateChanged()}
    func windowDidResize(_ notification:Notification){stateChanged()}
    @objc func toggleLock(_ sender:Any?){record["locked"] = !locked;stateChanged()}
    @objc func togglePass(_ sender:Any?){record["clickThrough"] = !passthrough;stateChanged()}
    @objc func opacity(_ sender:NSSlider){record["opacity"]=sender.integerValue;stateChanged()}
    @objc func edit(_ sender:Any?){
        if record["projectPath"] is String {emit(["event":"edit","record":record])}
        else{emit(["event":"error","message":"此貼圖沒有可編輯的專案資料。"])}
    }
    func zoom(_ factor:Double) {
        if locked{return}
        let old=window.frame
        let width=max(60,min(4000,old.width*factor)),height=max(40,width*old.height/max(1,old.width))
        window.setFrame(CGRect(x:old.midX-width/2,y:old.midY-height/2,width:width,height:height),display:true)
        stateChanged()
    }
    @objc func smaller(_ sender:Any?){zoom(1/1.08)}
    @objc func larger(_ sender:Any?){zoom(1.08)}
    @objc func copy(_ sender:Any?){NSPasteboard.general.clearContents();NSPasteboard.general.writeObjects([view.image])}
    @objc func unpin(_ sender:Any?){close(nil)}
    @objc func close(_ sender:Any?){
        if closing{return};closing=true;emit(["event":"close","record":record]);window.orderOut(nil);toolbar.orderOut(nil);NSApp.stop(nil)
    }
    func shutdown(){closing=true;window.orderOut(nil);toolbar.orderOut(nil);NSApp.stop(nil)}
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