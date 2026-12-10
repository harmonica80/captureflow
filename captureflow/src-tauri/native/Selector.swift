import AppKit
import CoreGraphics
import ApplicationServices
import UniformTypeIdentifiers
import ImageIO
class OverlayWindow:KeyWindow {
    weak var canvas:SelectorView?
    override func keyDown(with event:NSEvent) {canvas?.keyDown(with:event)}
}
class BarView:NSView {
    override func draw(_ dirtyRect:NSRect) {background.setFill();bounds.fill()}
}
final class SelectorView:NSView {
    override var isFlipped:Bool {true}
    override var acceptsFirstResponder:Bool {true}
    let request:J
    let desktop:CGRect
    let scale:CGFloat
    let original:CGImage
    var displayed:CGImage
    var selection:CGRect?
    var toolbar:OverlayWindow!
    var overlay:OverlayWindow!
    var tool="area",ink="#ff3b30",labelInk:Any?="#ffffff",lineStyle="solid"
    var size:Double=3,fontSize:Double=32,numberSize:Double=32,numberValue=1,radius:Double=0,outline:Double=1
    var objects=[J](),undoStack=[[J]](),redoStack=[[J]]()
    var selected:Int?,dragStart=CGPoint.zero,lastPoint=CGPoint.zero,cursor=CGPoint.zero
    var startingRect:CGRect?,startingObject:J?,dragging=false,dragMode="",handle=""
    var draft:J?,done=false
    var lastScrollTime:TimeInterval=0
    var stitched:CGImage?,previous:CGImage?
    var windows=[CGRect](),hoverWindow:CGRect?
    var buttons=[String:CFButton]()
    var sizeField:NSTextField!,numberField:NSTextField!,radiusField:NSTextField!
    var status:NSTextField!
    var colorWell:NSColorWell!,textWell:NSColorWell!,outlineWell:NSColorWell!
    var labelAutomatic=false
    var english:Bool {b(request,"english")}
    func t(_ zh:String,_ en:String)->String {english ? en : zh}
    init(_ request:J)throws {
        self.request=request;desktop=rect(request["virtualDesktop"]);scale=max(1,n(request,"scale",1))
        original=try cgImage(str(request,"imagePath"));displayed=original
        super.init(frame:CGRect(x:0,y:0,width:desktop.width/scale,height:desktop.height/scale))
        let preferences=loadJSON(str(request,"preferencesPath"))
        ink=str(preferences,"color","#ff3b30");lineStyle=str(preferences,"lineStyle","solid")
        labelAutomatic=b(preferences,"labelAutomatic");labelInk=labelAutomatic ? nil : str(preferences,"labelColor","#ffffff")
        size=max(1,min(40,n(preferences,"strokeWidth",3)));fontSize=max(8,min(240,n(preferences,"fontSize",32)))
        numberSize=max(12,min(160,n(preferences,"numberSize",32)));numberValue=1
        radius=max(0,n(preferences,"radius"));outline=max(0,min(10,n(preferences,"outline",1)))
        if let initial=request["initialSelection"] as? J {
            selection=rect(initial).offsetBy(dx:-desktop.minX,dy:-desktop.minY)
        }
        if let raw=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [J] {
            for item in raw where (item[kCGWindowLayer as String] as? Int ?? 0)==0 {
                if let rawBounds=item[kCGWindowBounds as String] as? NSDictionary,
                   let bounds=CGRect(dictionaryRepresentation:rawBounds),bounds.width>30,bounds.height>30 {
                    windows.append(bounds.applying(CGAffineTransform(scaleX:scale,y:scale))
                        .offsetBy(dx:-desktop.minX,dy:-desktop.minY).intersection(CGRect(origin:.zero,size:desktop.size)))
                }
            }
        }
    }
    required init?(coder:NSCoder){fatalError()}
    func show() {
        let union=NSScreen.screens.reduce(CGRect.null){$0.union($1.frame)}
        overlay=OverlayWindow(contentRect:union,styleMask:[.borderless],backing:.buffered,defer:false)
        overlay.canvas=self;overlay.contentView=self;overlay.isReleasedWhenClosed=false
        overlay.level = .screenSaver;overlay.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.stationary]
        overlay.acceptsMouseMovedEvents=true;overlay.sharingType = .none
        addTrackingArea(NSTrackingArea(rect:bounds,options:[.mouseMoved,.activeAlways,.inVisibleRect],owner:self,userInfo:nil))
        makeToolbar()
        NSApp.setActivationPolicy(.accessory);NSApp.activate(ignoringOtherApps:true)
        overlay.makeKeyAndOrderFront(nil);overlay.makeFirstResponder(self)
        if selection != nil {positionToolbar();toolbar.orderFront(nil)}
    }
    func makeToolbar() {
        let screen=NSScreen.screens.first(where:{$0.frame.contains(NSEvent.mouseLocation)}) ?? NSScreen.main!
        let width=min(1080,(NSScreen.screens.map{$0.visibleFrame.width}.min() ?? screen.visibleFrame.width)-20)
        let bar=BarView(frame:CGRect(x:0,y:0,width:width,height:136))
        toolbar=OverlayWindow(contentRect:bar.bounds,styleMask:[.borderless],backing:.buffered,defer:false)
        toolbar.canvas=self;toolbar.contentView=bar;toolbar.isReleasedWhenClosed=false
        toolbar.level=NSWindow.Level(rawValue:NSWindow.Level.screenSaver.rawValue+1)
        toolbar.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.stationary]
        toolbar.sharingType = .none;toolbar.appearance=NSAppearance(named:.darkAqua)
        var x:CGFloat=6,y:CGFloat=102
        func add(_ view:NSView,_ width:CGFloat) {
            if x+width>bar.bounds.width-6{x=6;y-=32}
            view.frame=CGRect(x:x,y:y,width:width,height:28);bar.addSubview(view);x+=width+4
        }
        let tools:[(String,String,String)]=[
            ("area","範圍","Area"),("pointer","選取","Select"),("rectangle","矩形","Rect"),
            ("ellipse","圓形","Ellipse"),("line","線條","Line"),("arrow","箭頭","Arrow"),
            ("pen","畫筆","Pen"),("text","文字","Text"),("number","編號","Number"),
            ("rounded-number","圓角編號","Round #"),("mosaic","馬賽克","Mosaic"),("eraser","橡皮擦","Erase")]
        for (key,zh,en) in tools {
            let control=button(t(zh,en),self,#selector(chooseTool(_:)),key=="rounded-number" ? 78 : 58)
            control.identifier=NSUserInterfaceItemIdentifier(key);buttons[key]=control;add(control,control.frame.width)
        }
        x=6;y-=32
        add(label(t("顏色","Color")),36)
        colorWell=NSColorWell(frame:.zero);colorWell.color=color(ink);colorWell.target=self;colorWell.action=#selector(changeColor(_:));add(colorWell,40)
        add(label("A"),16)
        textWell=NSColorWell(frame:.zero);textWell.color=color(labelInk as? String ?? "#ffffff");textWell.target=self;textWell.action=#selector(changeLabel(_:));add(textWell,40)
        add(button(t("自動字色","Auto ink"),self,#selector(autoLabel(_:)),76),76)
        let styles=NSPopUpButton(frame:.zero,pullsDown:false)
        styles.addItems(withTitles:[t("實線","Solid"),t("虛線","Dashed"),t("點線","Dotted"),t("點畫線","Dash-dot")])
        styles.selectItem(at:["solid","dashed","dotted","dashDot"].firstIndex(of:lineStyle) ?? 0)
        styles.target=self;styles.action=#selector(changeStyle(_:));add(styles,84)
        add(label(t("大小","Size")),30)
        sizeField=NSTextField(string:String(Int(size)));sizeField.target=self;sizeField.action=#selector(changeSize(_:));add(sizeField,40)
        add(button("−",self,#selector(smaller(_:)),27),27);add(button("+",self,#selector(larger(_:)),27),27)
        add(label("#"),12)
        numberField=NSTextField(string:String(numberValue));numberField.target=self;numberField.action=#selector(changeNumber(_:));add(numberField,44)
        add(label(t("圓角","Radius")),36)
        radiusField=NSTextField(string:String(Int(radius)));radiusField.target=self;radiusField.action=#selector(changeRadius(_:));add(radiusField,40)
        add(label(t("描邊","Outline")),36)
        outlineWell=NSColorWell(frame:.zero);outlineWell.color = .white;outlineWell.target=self;outlineWell.action=#selector(changeOutline(_:));add(outlineWell,34)
        let border=NSPopUpButton(frame:.zero,pullsDown:false);border.addItems(withTitles:["0","1","2","3","4","6","8"])
        border.selectItem(withTitle:String(Int(outline)));border.target=self;border.action=#selector(changeOutlineSize(_:));add(border,42)
        x=6;y-=32
        let actions:[(String,Selector,CGFloat)]=[
            (t("復原","Undo"),#selector(undoAction(_:)),60),(t("重做","Redo"),#selector(redoAction(_:)),60),
            (t("刪除","Delete"),#selector(deleteAction(_:)),60),(t("長截圖","Scroll"),#selector(toggleLong(_:)),70),
            (t("向下擷取","Next page"),#selector(nextPage(_:)),85),(t("文字辨識","OCR"),#selector(ocr(_:)),75),
            (t("置頂貼圖","Pin"),#selector(pinAction(_:)),80),(t("複製","Copy"),#selector(copyAction(_:)),65),
            (t("儲存","Save"),#selector(saveAction(_:)),65),(t("完成","Done"),#selector(doneAction(_:)),65),
            (t("取消","Cancel"),#selector(cancelAction(_:)),65)]
        for (title,action,width) in actions {add(button(title,self,action,width),width)}
        let extra=max(0,30-y)
        if extra>0 {
            for view in bar.subviews {view.setFrameOrigin(CGPoint(x:view.frame.minX,y:view.frame.minY+extra))}
            bar.setFrameSize(CGSize(width:width,height:136+extra))
            toolbar.setContentSize(bar.frame.size)
        }
        status=label(t("Enter 完成 · Esc 取消 · ⌘Z 復原 · 拖曳角點調整範圍","Enter done · Esc cancel · ⌘Z undo · Drag corners to resize"))
        status.frame=CGRect(x:8,y:3,width:width-16,height:20);bar.addSubview(status)
        NSColorPanel.shared.level=NSWindow.Level(rawValue:NSWindow.Level.screenSaver.rawValue+3)
        NSColorPanel.shared.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary]
        updateTools()
    }
    func positionToolbar() {
        guard let r=selection else{return}
        let primaryHeight=CGDisplayBounds(CGMainDisplayID()).height
        let center=CGPoint(x:(desktop.minX+r.midX)/scale,y:primaryHeight-(desktop.minY+r.midY)/scale)
        let screen=NSScreen.screens.first(where:{$0.frame.contains(center)}) ?? NSScreen.main!
        let bounds=screen.visibleFrame,w=toolbar.frame.width,h=toolbar.frame.height
        let x=max(bounds.minX+5,min(bounds.maxX-w-5,center.x-w/2))
        let below=primaryHeight-(desktop.minY+r.maxY)/scale-h-8
        toolbar.setFrameOrigin(CGPoint(x:x,y:max(bounds.minY+5,min(bounds.maxY-h-5,below))))
    }
    func updateTools() {
        for (key,button) in buttons{button.marked=key==tool}
        let active=selected.map{str(objects[$0],"type")} ?? tool
        if active=="text"{sizeField.stringValue=String(Int(selected.map{n(objects[$0],"fontSize",fontSize)} ?? fontSize))}
        else if active=="number"||active=="rounded-number"{sizeField.stringValue=String(Int(selected.map{n(objects[$0],"size",numberSize)} ?? numberSize))}
        else{sizeField.stringValue=String(Int(size))}
        numberField.stringValue=String(numberValue);needsDisplay=true
    }
    @objc func chooseTool(_ sender:NSButton) {tool=sender.identifier?.rawValue ?? "area";draft=nil;updateTools();overlay.makeKeyAndOrderFront(nil);overlay.makeFirstResponder(self)}
    func remember() {undoStack.append(objects);if undoStack.count>100{undoStack.removeFirst()};redoStack=[]}
    func updateSelected(_ patch:J) {
        if let index=selected,objects.indices.contains(index) {remember();objects[index].merge(patch){_,new in new};needsDisplay=true}
    }
    @objc func changeColor(_ sender:NSColorWell){ink=hex(sender.color);updateSelected(["color":ink])}
    @objc func changeLabel(_ sender:NSColorWell){labelAutomatic=false;labelInk=hex(sender.color);updateSelected(["labelColor":labelInk!])}
    @objc func autoLabel(_ sender:Any?){labelAutomatic=true;labelInk=nil;updateSelected(["labelColor":NSNull()])}
    @objc func changeStyle(_ sender:NSPopUpButton){lineStyle=["solid","dashed","dotted","dashDot"][max(0,sender.indexOfSelectedItem)];updateSelected(["lineStyle":lineStyle])}
    @objc func changeSize(_ sender:Any?) {
        let value=max(1,min(240,sizeField.doubleValue))
        if let i=selected {
            let type=str(objects[i],"type")
            if type=="text"{fontSize=max(8,value);updateSelected(["fontSize":fontSize])}
            else if type=="number"{numberSize=max(12,value);updateSelected(["size":numberSize])}
            else{size=min(40,value);updateSelected(["strokeWidth":size])}
        } else if tool=="text"{fontSize=max(8,value)}
        else if tool=="number"||tool=="rounded-number"{numberSize=max(12,value)}
        else{size=min(40,value)}
        updateTools()
    }
    @objc func smaller(_ sender:Any?){sizeField.doubleValue=max(1,sizeField.doubleValue-1);changeSize(nil)}
    @objc func larger(_ sender:Any?){sizeField.doubleValue+=1;changeSize(nil)}
    @objc func changeNumber(_ sender:Any?){numberValue=max(1,numberField.integerValue);updateSelected(["number":numberValue]);updateTools()}
    @objc func changeRadius(_ sender:Any?){radius=max(0,min(240,radiusField.doubleValue));needsDisplay=true}
    @objc func changeOutline(_ sender:NSColorWell){updateSelected(["outlineColor":hex(sender.color)])}
    @objc func changeOutlineSize(_ sender:NSPopUpButton){outline=Double(sender.titleOfSelectedItem ?? "1") ?? 1;updateSelected(["outlineWidth":outline])}
    @objc func undoAction(_ sender:Any?){if let last=undoStack.popLast(){redoStack.append(objects);objects=last;selected=nil;needsDisplay=true}}
    @objc func redoAction(_ sender:Any?){if let last=redoStack.popLast(){undoStack.append(objects);objects=last;selected=nil;needsDisplay=true}}
    @objc func deleteAction(_ sender:Any?){if let index=selected,objects.indices.contains(index){remember();objects.remove(at:index);selected=nil;needsDisplay=true}}
    func message(_ text:String){status.stringValue=text}
    func local(_ event:NSEvent)->CGPoint {
        let p=convert(event.locationInWindow,from:nil)
        return CGPoint(x:max(0,min(desktop.width,p.x*scale)),y:max(0,min(desktop.height,p.y*scale)))
    }
    func corners(_ r:CGRect)->[String:CGPoint] {
        ["nw":CGPoint(x:r.minX,y:r.minY),"n":CGPoint(x:r.midX,y:r.minY),"ne":CGPoint(x:r.maxX,y:r.minY),
         "e":CGPoint(x:r.maxX,y:r.midY),"se":CGPoint(x:r.maxX,y:r.maxY),"s":CGPoint(x:r.midX,y:r.maxY),
         "sw":CGPoint(x:r.minX,y:r.maxY),"w":CGPoint(x:r.minX,y:r.midY)]
    }
    func handleAt(_ p:CGPoint,_ r:CGRect)->String {corners(r).first{distance($0.value,p)<=7*scale}?.key ?? ""}
    func resized(_ r:CGRect,_ key:String,_ p:CGPoint)->CGRect {
        var left=r.minX,right=r.maxX,top=r.minY,bottom=r.maxY
        if key.contains("w"){left=min(p.x,right-2)};if key.contains("e"){right=max(p.x,left+2)}
        if key.contains("n"){top=min(p.y,bottom-2)};if key.contains("s"){bottom=max(p.y,top+2)}
        return CGRect(x:left,y:top,width:right-left,height:bottom-top).intersection(CGRect(origin:.zero,size:desktop.size))
    }
    override func mouseMoved(with event:NSEvent) {
        cursor=local(event)
        if selection==nil {hoverWindow=windows.first{$0.contains(cursor)}}
        needsDisplay=true
    }
    override func mouseDown(with event:NSEvent) {
        overlay.makeFirstResponder(self);dragStart=local(event);lastPoint=dragStart;dragging=true;startingRect=selection;draft=nil
        guard let r=selection else {dragMode="new";return}
        if tool=="area" {
            if stitched != nil {stitched=nil;previous=nil;message(t("範圍已變更，長截圖已重設","Area changed; scrolling capture reset"))}
            handle=handleAt(dragStart,r)
            dragMode = !handle.isEmpty ? "resize" : (r.contains(dragStart) ? "move" : "new")
            if dragMode=="new"{selection=nil;objects=[];selected=nil}
        } else if tool=="pointer" || tool=="eraser" {
            if let i=selected,objects.indices.contains(i) {
                let o=objects[i]
                if str(o,"type")=="arrow" && distance(point(o,"cx","cy"),dragStart)<=9*scale {
                    remember();startingObject=o;dragMode="control";return
                }
                handle=handleAt(dragStart,objectBounds(o))
                if !handle.isEmpty {remember();startingObject=o;dragMode="object-resize";return}
            }
            selected=objects.indices.reversed().first{hitObject(objects[$0],dragStart,5*scale)}
            if tool=="eraser"{deleteAction(nil);dragging=false;return}
            if let i=selected {
                if event.clickCount==2 && str(objects[i],"type")=="text" {editText(i,dragStart);dragging=false;return}
                remember();startingObject=objects[i];dragMode="object"
                ink=str(objects[i],"color",ink);colorWell.color=color(ink)
                if str(objects[i],"type")=="number"{numberValue=Int(n(objects[i],"number",1));numberSize=n(objects[i],"size",32)}
            } else{dragMode=""}
            updateTools()
        } else if r.contains(dragStart) {
            selected=nil
            if tool=="text"{editText(nil,dragStart);dragging=false;return}
            var object:J=["id":UUID().uuidString,"type":tool,"color":ink,"strokeWidth":size,"lineStyle":lineStyle]
            if ["rectangle","ellipse","mosaic"].contains(tool) {
                object.merge(["x":dragStart.x,"y":dragStart.y,"width":0,"height":0,"blockSize":max(4,size*4)]){_,v in v}
            } else if ["arrow","line"].contains(tool) {
                object.merge(["x1":dragStart.x,"y1":dragStart.y,"x2":dragStart.x,"y2":dragStart.y,
                    "cx":dragStart.x,"cy":dragStart.y]){_,v in v}
            } else if tool=="pen"{object["points"]=[["x":dragStart.x,"y":dragStart.y]]}
            else if tool=="number"||tool=="rounded-number" {
                object.merge(["type":"number","shape":tool=="number" ? "circle":"roundedRectangle",
                    "x":dragStart.x,"y":dragStart.y,"size":numberSize,"number":numberValue,
                    "labelColor":labelInk ?? NSNull()]){_,v in v}
                remember();objects.append(object);numberValue+=1;dragging=false;updateTools();return
            }
            draft=object;dragMode="draw"
        }
        needsDisplay=true
    }
    override func mouseDragged(with event:NSEvent) {
        let p=local(event);cursor=p
        switch dragMode {
        case "new":
            selection=CGRect(x:min(p.x,dragStart.x),y:min(p.y,dragStart.y),width:abs(p.x-dragStart.x),height:abs(p.y-dragStart.y))
        case "move":
            if let r=startingRect {
                let dx=max(-r.minX,min(desktop.width-r.maxX,p.x-dragStart.x)),dy=max(-r.minY,min(desktop.height-r.maxY,p.y-dragStart.y))
                selection=r.offsetBy(dx:dx,dy:dy);objects=objects.map{moved($0,dx-(lastPoint.x-dragStart.x),dy-(lastPoint.y-dragStart.y))}
                lastPoint=CGPoint(x:dragStart.x+dx,y:dragStart.y+dy)
            }
        case "resize":if let r=startingRect{selection=resized(r,handle,p)}
        case "object":if let i=selected,let o=startingObject{objects[i]=moved(o,p.x-dragStart.x,p.y-dragStart.y)}
        case "object-resize":
            if let i=selected,let o=startingObject{let r=objectBounds(o);objects[i]=transformObject(o,r,resized(r,handle,p))}
        case "control":if let i=selected{objects[i]["cx"]=p.x;objects[i]["cy"]=p.y}
        case "draw":
            if var o=draft {
                switch str(o,"type") {
                case "rectangle","ellipse","mosaic":
                    o["x"]=min(p.x,dragStart.x);o["y"]=min(p.y,dragStart.y)
                    o["width"]=abs(p.x-dragStart.x);o["height"]=abs(p.y-dragStart.y)
                case "arrow","line":
                    o["x2"]=p.x;o["y2"]=p.y;o["cx"]=(p.x+dragStart.x)/2;o["cy"]=(p.y+dragStart.y)/2
                case "pen":
                    var points=o["points"] as? [J] ?? []
                    if points.count<20000{points.append(["x":p.x,"y":p.y])};o["points"]=points
                default:break
                }
                draft=o
            }
        default:break
        }
        needsDisplay=true
    }
    override func mouseUp(with event:NSEvent) {
        let p=local(event)
        if dragMode=="new",distance(p,dragStart)<4*scale {selection=hoverWindow}
        if let o=draft {remember();objects.append(o);draft=nil}
        if let r=selection,r.width<2||r.height<2{selection=nil}
        dragging=false;dragMode=""
        if selection != nil{positionToolbar();toolbar.orderFront(nil)}
        if event.clickCount==2 && tool=="area"{doneAction(nil)}
        needsDisplay=true
    }
    func editText(_ index:Int?,_ p:CGPoint) {
        let alert=NSAlert();alert.messageText=t("輸入文字","Enter text")
        let field=NSTextField(frame:CGRect(x:0,y:0,width:420,height:80))
        field.stringValue=index.map{str(objects[$0],"text")} ?? ""
        field.font=NSFont.systemFont(ofSize:18);alert.accessoryView=field
        alert.addButton(withTitle:t("確定","OK"));alert.addButton(withTitle:t("取消","Cancel"))
        alert.window.level=NSWindow.Level(rawValue:NSWindow.Level.screenSaver.rawValue+2)
        if alert.runModal() == .alertFirstButtonReturn && !field.stringValue.isEmpty {
            remember()
            if let i=index{objects[i]["text"]=field.stringValue}
            else{objects.append(["id":UUID().uuidString,"type":"text","x":p.x,"y":p.y+fontSize,
                "text":field.stringValue,"fontSize":fontSize,"fontFamily":"PingFang TC","color":ink,"strokeWidth":size,
                "bold":false,"italic":false,"outlineColor":hex(outlineWell.color),"outlineWidth":outline])}
        }
        overlay.makeKeyAndOrderFront(nil);overlay.makeFirstResponder(self);needsDisplay=true
    }
    override func keyDown(with event:NSEvent) {
        let text=event.charactersIgnoringModifiers ?? "",command=event.modifierFlags.contains(.command)
        if event.keyCode==53{cancelAction(nil);return}
        if command && text=="z"{event.modifierFlags.contains(.shift) ? redoAction(nil) : undoAction(nil);return}
        if command && text=="c"{copyAction(nil);return}
        if command && text=="s"{saveAction(nil);return}
        if event.keyCode==36{doneAction(nil);return}
        if event.keyCode==51 || event.keyCode==117{deleteAction(nil);return}
        if [123,124,125,126].contains(Int(event.keyCode)) {
            let step:CGFloat=event.modifierFlags.contains(.shift) ? 10:1
            let dx:CGFloat=event.keyCode==123 ? -step : (event.keyCode==124 ? step:0)
            let dy:CGFloat=event.keyCode==126 ? -step : (event.keyCode==125 ? step:0)
            if let i=selected{remember();objects[i]=moved(objects[i],dx,dy)}
            else if let r=selection {
                let next=r.offsetBy(dx:dx,dy:dy)
                if CGRect(origin:.zero,size:desktop.size).contains(next){selection=next;objects=objects.map{moved($0,dx,dy)}}
            }
            positionToolbar();needsDisplay=true;return
        }
        let shortcuts=["r":"rectangle","e":"ellipse","a":"arrow","p":"pen","t":"text","n":"number","m":"mosaic","v":"pointer"]
        if let next=shortcuts[text]{tool=next;updateTools()}
    }
    override func draw(_ dirtyRect:NSRect) {
        NSImage(cgImage:displayed,size:bounds.size).draw(in:bounds,from:.zero,operation:.copy,fraction:1,respectFlipped:true,hints:nil)
        NSColor.black.withAlphaComponent(0.48).setFill()
        if let r=selection {
            let local=r.applying(CGAffineTransform(scaleX:1/scale,y:1/scale))
            let shade=NSBezierPath(rect:bounds)
            shade.append(NSBezierPath(roundedRect:local,xRadius:radius/scale,yRadius:radius/scale))
            shade.windingRule = .evenOdd;shade.fill()
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect:local,xRadius:radius/scale,yRadius:radius/scale).addClip()
            NSGraphicsContext.current?.cgContext.scaleBy(x:1/scale,y:1/scale)
            for object in objects{drawObject(object,displayed)};if let object=draft{drawObject(object,displayed)}
            NSGraphicsContext.restoreGraphicsState()
            NSColor.white.setStroke();let border=NSBezierPath(roundedRect:local,xRadius:radius/scale,yRadius:radius/scale);border.lineWidth=1;border.stroke()
            if tool=="area" {
                for p in corners(r).values {
                    let h=CGRect(x:p.x/scale-3,y:p.y/scale-3,width:6,height:6)
                    NSColor.white.setFill();h.fill();background.setStroke();NSBezierPath(rect:h).stroke()
                }
            }
            if let i=selected,objects.indices.contains(i) {
                let o=objects[i],bounds=objectBounds(o)
                NSColor.white.setStroke();NSBezierPath(rect:bounds.applying(CGAffineTransform(scaleX:1/scale,y:1/scale))).stroke()
                for p in corners(bounds).values{NSColor.white.setFill();CGRect(x:p.x/scale-3,y:p.y/scale-3,width:6,height:6).fill()}
                if str(o,"type")=="arrow" {
                    let p=point(o,"cx","cy");NSColor.white.setFill()
                    NSBezierPath(ovalIn:CGRect(x:p.x/scale-5,y:p.y/scale-5,width:10,height:10)).fill()
                }
            }
            let caption=stitched.map{"\(Int(r.width)) × \($0.height)"} ?? "\(Int(r.width)) × \(Int(r.height))"
            drawCaption(caption,CGPoint(x:local.minX,y:max(0,local.minY-25)))
            if let stitched=stitched {
                let w:CGFloat=90,h=min(250,90*CGFloat(stitched.height)/CGFloat(stitched.width))
                NSImage(cgImage:stitched,size:CGSize(width:w,height:h)).draw(
                    in:CGRect(x:max(0,self.bounds.maxX-w-10),y:10,width:w,height:h),
                    from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
            }
        } else {
            bounds.fill()
            if let r=hoverWindow {
                NSColor.white.setStroke();NSBezierPath(rect:r.applying(CGAffineTransform(scaleX:1/scale,y:1/scale))).stroke()
            }
            drawCaption(t("拖曳框選／點選視窗 · Esc 取消","Drag area / click window · Esc cancel"),CGPoint(x:20,y:20))
        }
        if !dragging && tool=="area"{drawMagnifier()}
    }
    func drawCaption(_ text:String,_ p:CGPoint) {
        let attrs:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:12,weight:.medium),.foregroundColor:NSColor.white]
        let size=(text as NSString).size(withAttributes:attrs),r=CGRect(x:p.x,y:p.y,width:size.width+12,height:23)
        background.setFill();r.fill();(text as NSString).draw(at:CGPoint(x:p.x+6,y:p.y+3),withAttributes:attrs)
    }
    func drawMagnifier() {
        let sample=CGRect(x:max(0,cursor.x-12),y:max(0,cursor.y-12),width:24,height:24)
            .intersection(CGRect(x:0,y:0,width:displayed.width,height:displayed.height))
        guard sample.width>0,sample.height>0,let crop=displayed.cropping(to:sample) else{return}
        let x=max(0,min(bounds.width-138,cursor.x/scale+20)),y=max(0,min(bounds.height-151,cursor.y/scale+24))
        background.setFill();CGRect(x:x,y:y,width:134,height:150).fill()
        NSGraphicsContext.saveGraphicsState();NSGraphicsContext.current?.imageInterpolation = .none
        NSImage(cgImage:crop,size:CGSize(width:120,height:120)).draw(in:CGRect(x:x+7,y:y+7,width:120,height:120),from:.zero,operation:.copy,fraction:1,respectFlipped:true,hints:nil)
        NSGraphicsContext.restoreGraphicsState()
        NSColor.white.setStroke();let cross=NSBezierPath();cross.move(to:CGPoint(x:x+67,y:y+7));cross.line(to:CGPoint(x:x+67,y:y+127))
        cross.move(to:CGPoint(x:x+7,y:y+67));cross.line(to:CGPoint(x:x+127,y:y+67));cross.stroke()
        drawCaption("\(Int(desktop.minX+cursor.x)), \(Int(desktop.minY+cursor.y))",CGPoint(x:x,y:y+127))
    }
    @objc func toggleLong(_ sender:Any?) {
        guard let r=selection,let image=displayed.cropping(to:r) else{return}
        if stitched != nil{stitched=nil;previous=nil;message(t("已結束長截圖模式","Scrolling mode ended"))}
        else{stitched=image;previous=image;message(t("長截圖：滾輪向下或按向下擷取；Enter 完成","Scroll down or choose Next page; Enter to finish"))}
        needsDisplay=true
    }
    override func scrollWheel(with event:NSEvent) {
        let now=ProcessInfo.processInfo.systemUptime
        if stitched != nil && event.scrollingDeltaY < -0.1 && now-lastScrollTime>0.6 && now-event.timestamp<0.3 {
            lastScrollTime=now;captureNext()
        }
    }
    @objc func nextPage(_ sender:Any?){if stitched==nil{toggleLong(nil)};captureNext()}
    func captureNext() {
        guard let r=selection,let previous=previous,let stitched=stitched else{return}
        let options=[kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary
        guard AXIsProcessTrustedWithOptions(options) else {
            message(t("請在系統設定允許 CaptureFlow 輔助使用，再重試","Allow Accessibility for CaptureFlow in System Settings, then retry"));return
        }
        let path=NSTemporaryDirectory()+"captureflow-scroll-"+UUID().uuidString+".png"
        defer{try? FileManager.default.removeItem(atPath:path)}
        let origin=CGPoint(x:(desktop.minX+r.midX)/scale,y:(desktop.minY+r.midY)/scale)
        NSColorPanel.shared.orderOut(nil)
        toolbar.orderOut(nil);overlay.orderOut(nil)
        defer{overlay.makeKeyAndOrderFront(nil);toolbar.orderFront(nil);needsDisplay=true}
        Thread.sleep(forTimeInterval:0.12);CGWarpMouseCursorPosition(origin)
        guard let wheel=CGEvent(scrollWheelEvent2Source:nil,units:.pixel,wheelCount:1,
            wheel1:-Int32(max(20,r.height/scale*0.45)),wheel2:0,wheel3:0) else{return}
        wheel.location=origin;wheel.post(tap:.cghidEventTap);Thread.sleep(forTimeInterval:0.55)
        do {
            let global=r.offsetBy(dx:desktop.minX,dy:desktop.minY).applying(CGAffineTransform(scaleX:1/scale,y:1/scale))
            let captured=try systemCapture(global,path)
            let normalized=try context(Int(r.width),Int(r.height));normalized.draw(captured,in:CGRect(origin:.zero,size:r.size))
            guard let current=normalized.makeImage() else{return}
            let shared=try overlap(previous,current)
            self.stitched=try appendImage(stitched,current,shared);self.previous=current
            // Keep the viewport in sync with the underlying page.
            let ctx=try context(displayed.width,displayed.height)
            ctx.draw(displayed,in:CGRect(x:0,y:0,width:displayed.width,height:displayed.height))
            ctx.draw(current,in:CGRect(x:r.minX,y:CGFloat(displayed.height)-r.maxY,width:r.width,height:r.height))
            if let updated=ctx.makeImage(){displayed=updated}
            message(shared==current.height ? t("畫面未變更或已到底","No change / end of page") : t("已接合；繼續向下擷取","Stitched; continue scrolling"))
        } catch{message(String(describing:error))}
    }
    @objc func ocr(_ sender:Any?) {
        guard let r=selection,let image=displayed.cropping(to:r) else{return}
        do {
            let text=try recognize(image),alert=NSAlert();alert.messageText=t("文字辨識","Recognized text")
            let scroll=NSScrollView(frame:CGRect(x:0,y:0,width:500,height:240));scroll.hasVerticalScroller=true
            let view=NSTextView(frame:scroll.bounds);view.string=text;view.isEditable=false;view.isSelectable=true
            scroll.documentView=view;alert.accessoryView=scroll
            alert.addButton(withTitle:t("複製文字","Copy text"));alert.addButton(withTitle:t("關閉","Close"))
            alert.window.level=NSWindow.Level(rawValue:NSWindow.Level.screenSaver.rawValue+2)
            if alert.runModal() == .alertFirstButtonReturn{NSPasteboard.general.clearContents();NSPasteboard.general.setString(text,forType:.string)}
        } catch {message(String(describing:error))}
    }
    func makeResult(_ pin:Bool)throws->J {
        guard let r=selection?.integral,r.width>=2,r.height>=2,
              let crop=displayed.cropping(to:r) else{throw NativeError.message(t("請先框選範圍","Select an area first"))}
        let base=stitched ?? crop,local=objects.map{moved($0,-r.minX,-r.minY)}
        let clipped=try composited(base,[],radius),preview=try composited(base,local,radius)
        try writePNG(clipped,str(request,"outputPath"));try writePNG(preview,str(request,"previewPath"))
        return ["selection":box(r.offsetBy(dx:desktop.minX,dy:desktop.minY)),
            "cornerRadius":Int(radius),"objects":local,"pin":pin,
            "imagePath":str(request,"outputPath"),"previewPath":str(request,"previewPath")]
    }
    func end(_ value:J) {
        if done{return};done=true
        try? saveJSON(["color":ink,"labelColor":labelInk ?? "#ffffff","labelAutomatic":labelAutomatic,
            "lineStyle":lineStyle,"strokeWidth":size,"fontSize":fontSize,"numberSize":numberSize,
            "number":numberValue,"radius":radius,"outline":outline],str(request,"preferencesPath"))
        toolbar.orderOut(nil);overlay.orderOut(nil);emit(value);NSApp.stop(nil)
    }
    @objc func doneAction(_ sender:Any?){do{end(try makeResult(false))}catch{message(String(describing:error))}}
    @objc func pinAction(_ sender:Any?){do{end(try makeResult(true))}catch{message(String(describing:error))}}
    @objc func cancelAction(_ sender:Any?){end(["cancelled":true])}
    @objc func copyAction(_ sender:Any?) {
        do {
            let result=try makeResult(false),image=NSImage(contentsOfFile:str(request,"previewPath"))!
            NSPasteboard.general.clearContents();NSPasteboard.general.writeObjects([image]);end(result)
        } catch{message(String(describing:error))}
    }
    @objc func saveAction(_ sender:Any?) {
        do {
            let result=try makeResult(false),panel=NSSavePanel()
            panel.nameFieldStringValue="CaptureFlow.png";panel.allowedContentTypes=[.png,.jpeg]
            let directory=str(request,"defaultSaveDirectory")
            if !directory.isEmpty{panel.directoryURL=URL(fileURLWithPath:directory,isDirectory:true)}
            panel.level=NSWindow.Level(rawValue:NSWindow.Level.screenSaver.rawValue+2)
            if panel.runModal() == .OK,let url=panel.url {
                let image=try cgImage(str(request,"previewPath"))
                let type=url.pathExtension.lowercased()=="jpg" || url.pathExtension.lowercased()=="jpeg" ? UTType.jpeg:UTType.png
                guard let dest=CGImageDestinationCreateWithURL(url as CFURL,type.identifier as CFString,1,nil) else{throw NativeError.message("無法建立圖片。")}
                CGImageDestinationAddImage(dest,image,nil);guard CGImageDestinationFinalize(dest) else{throw NativeError.message("儲存失敗。")}
                end(result)
            }
        } catch{message(String(describing:error))}
    }
}