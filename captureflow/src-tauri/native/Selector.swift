import AppKit
import CoreGraphics
import ApplicationServices
import ImageIO

// The capture overlay follows the shared toolbar and interaction spec, which
// takes the Windows 0.5.23 selector as its reference: one row of 44 pt icon
// buttons, a ten-colour palette, hover hints and wheel/keyboard shortcuts.
// The toolbar, palette and hints are drawn inside the overlay view, as the
// Windows selector draws them inside its single overlay window.

func rgb(_ value:UInt32)->NSColor {
    NSColor(srgbRed:CGFloat((value>>16)&255)/255,green:CGFloat((value>>8)&255)/255,blue:CGFloat(value&255)/255,alpha:1)
}
let toolSize:CGFloat=44
let paletteColors=["#ff3b30","#252525","#ffffff","#f5b818","#ffd700","#34cf60","#187bff","#8e5ad0","#a0a0a0","#9bdcff"]
let uiInk=rgb(0x252525),uiPaper=rgb(0xfafafa),uiHover=rgb(0xe0ede6),uiSelected=rgb(0x9bdcff)
let uiBorder=rgb(0x707582),uiDisabled=rgb(0x696969),selectionGreen=rgb(0xade774)

class OverlayWindow:KeyWindow {
    weak var canvas:SelectorView?
    override func keyDown(with event:NSEvent) {canvas?.keyDown(with:event)}
}
class BarView:NSView {
    override func draw(_ dirtyRect:NSRect) {uiPaper.setFill();bounds.fill()}
}

/// Strokes one of the Windows toolbar glyphs. Coordinates are the Windows
/// 44×44 icon coordinates, drawn at two thirds of their size and centred.
func drawToolbarGlyph(_ index:Int,_ cell:CGRect,_ ink:NSColor,swatch:NSColor?=nil,style:String="solid") {
    let scale:CGFloat=2.0/3.0,inset=toolSize*(1-scale)/2
    func p(_ x:CGFloat,_ y:CGFloat)->CGPoint {CGPoint(x:cell.minX+inset+x*scale,y:cell.minY+inset+y*scale)}
    func r(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat)->CGRect {CGRect(origin:p(x,y),size:CGSize(width:w*scale,height:h*scale))}
    let path=NSBezierPath();path.lineWidth=2;path.lineCapStyle = .round;path.lineJoinStyle = .round
    func poly(_ pts:[(CGFloat,CGFloat)],close:Bool=false) {
        guard let first=pts.first else{return}
        path.move(to:p(first.0,first.1));for q in pts.dropFirst(){path.line(to:p(q.0,q.1))}
        if close{path.close()}
    }
    switch index {
    case 0:path.appendRect(r(13,13,18,18))
    case 1:path.appendOval(in:r(12,12,20,20))
    case 2:poly([(13,31),(29,15),(33,19),(17,35),(12,36)],close:true)
    case 3:poly([(12,31),(32,11)]);poly([(20,11),(32,11),(32,23)])
    case 4:poly([(13,12),(31,12)]);poly([(22,12),(22,32)])
    case 5,15:
        if index==15{path.appendRoundedRect(r(9,12,26,20),xRadius:4*scale,yRadius:4*scale)}
        else{path.appendOval(in:r(12,12,20,20))}
        poly([(22,17),(22,27)]);poly([(19,19),(22,17)])
    case 6:for row in 0..<2{for column in 0..<2{path.appendRect(r(13+CGFloat(column)*10,13+CGFloat(row)*10,8,8))}}
    case 7:poly([(14,27),(25,14),(32,20),(21,33)],close:true);poly([(18,29),(27,29)])
    case 8:
        let box=r(13,13,18,18);(swatch ?? .red).setFill();box.fill()
        ink.setStroke();let border=NSBezierPath(rect:box);border.lineWidth=1;border.stroke();return
    case 9:path.move(to:p(33,31));path.curve(to:p(14,18),controlPoint1:p(33,20),controlPoint2:p(25,15))
        poly([(14,18),(20,12)]);poly([(14,18),(21,24)])
    case 10:poly([(12,22),(19,29),(33,14)])
    case 11:poly([(14,14),(30,30)]);poly([(30,14),(14,30)])
    case 12:poly([(14,13),(30,31)]);poly([(30,13),(14,31)]);path.appendOval(in:r(9,8,8,8));path.appendOval(in:r(9,28,8,8))
    case 13:poly([(15,12),(29,12),(26,15),(26,21),(30,25),(14,25),(18,21),(18,15)],close:true);poly([(22,25),(22,34)])
    case 14:poly([(13,31),(31,13)])
    case 18:
        poly([(10,22),(34,22)])
        switch style {
        case "dashed":path.setLineDash([8,5],count:2,phase:0)
        case "dotted":path.lineCapStyle = .round;path.setLineDash([0.1,5],count:2,phase:0)
        case "dashDot":path.setLineDash([8,4,0.1,4],count:4,phase:0)
        default:break
        }
    case 19:path.move(to:p(11,31));path.curve(to:p(30,18),controlPoint1:p(11,20),controlPoint2:p(19,15))
        poly([(30,18),(24,12)]);poly([(30,18),(23,24)])
    case 20:poly([(13,15),(31,15)]);poly([(18,15),(18,12),(26,12),(26,15)]);poly([(15,17),(17,32),(27,32),(29,17)]);poly([(22,20),(22,28)])
    case 30...34:
        // Same glyphs as the editor's style buttons (28 × 26 grid mapped onto the 44 grid).
        func e(_ x:CGFloat,_ y:CGFloat)->(CGFloat,CGFloat) {(2.4+1.4*x,3.8+1.4*y)}
        func circle(_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat) {let c=e(x,y);path.appendOval(in:r(c.0-radius*1.4,c.1-radius*1.4,radius*2.8,radius*2.8))}
        func lines(_ pts:[(CGFloat,CGFloat)]) {poly(pts.map{e($0.0,$0.1)})}
        func box(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ radius:CGFloat) {
            let o=e(x,y);path.appendRoundedRect(r(o.0,o.1,w*1.4,h*1.4),xRadius:radius*1.4*scale,yRadius:radius*1.4*scale)
        }
        switch index {
        case 30:circle(6,19,3);circle(18,9,7);lines([(4,17),(12,4.5)]);lines([(8.5,21),(23,12)])
        case 31:circle(5.5,19.5,3);lines([(8,17),(12.5,12.5)]);lines([(10,12.5),(13,12.5),(13,15.5)]);circle(19,8,6.5)
        case 32:circle(14,13,10);lines([(10,13),(18,13)]);lines([(14,9),(14,17)])
        case 33:box(2.5,16.5,6,5,1);box(12,2.5,13.5,11,2.5);lines([(2.5,16.5),(12,2.5)]);lines([(8.5,21.5),(25.5,13.5)])
        default:lines([(8,21.5),(9.5,14.5)]);circle(15,10,8.5)
        }
    case 21:path.appendOval(in:r(10,10,19,19));poly([(26.5,26.5),(34,34)]);poly([(15,19.5),(24,19.5)]);poly([(19.5,15),(19.5,24)])
    default:return
    }
    ink.setStroke();path.stroke()
}

final class SelectorView:NSView,NSTextFieldDelegate {
    override var isFlipped:Bool {true}
    override var acceptsFirstResponder:Bool {true}
    struct Layout {var bounds:CGRect;var properties:CGRect?;var monitor:CGRect;var columns:Int}
    static let allButtons=["capture","long","cancel","pin","rectangle","ellipse","line","pen","arrow","text",
        "number","rounded-number","mosaic","magnifier","eraser","color","thickness","style","undo","redo","delete"]
    static let tools=["rectangle","ellipse","line","pen","arrow","text","number","rounded-number","mosaic","magnifier","eraser"]
    let request:J
    let desktop:CGRect
    let scale:CGFloat
    let original:CGImage
    var displayed:CGImage
    var selection:CGRect?
    var overlay:OverlayWindow!
    var tool:String?
    var ink="#ff3b30",numberFill="#ff3b30",labelInk:Any?="#ffffff",outlineInk="#ffffff",lineStyle="solid"
    var size:Double=3,fontSize:Double=32,numberSize:Double=32,numberValue=1,radius:Double=0,outline:Double=1
    var objects=[J](),undoStack=[[J]](),redoStack=[[J]]()
    var selected:Int?,dragStart=CGPoint.zero,lastPoint=CGPoint.zero,cursor=CGPoint.zero,pointer=CGPoint.zero
    var startingRect:CGRect?,startingObject:J?,dragging=false,dragMode="",handle=""
    var draft:J?,done=false
    var lastScrollTime:TimeInterval=0,wheelAccumulator:CGFloat=0
    var stitched:CGImage?,previous:CGImage?,longOffset=0
    var scrollMonitors:[Any]=[],passTimer:Timer?,capturePending=false,lastWheel:TimeInterval=0
    var windows=[CGRect](),hoverWindow:CGRect?
    var colorTarget:String?
    var textField:NSTextField?,textIndex:Int?,textReplace=false
    var numberEdit:(index:Int,digits:String,replace:Bool)?
    var notice:String?
    var labelAutomatic=false
    var magnifierStyle="cone",magnifierScale=2.0,magnifierBadge=true,magnifierShadow=true,magnifierMenu=false
    var lensCache:(key:String,image:CGImage)?
    var english:Bool {b(request,"english")}
    var longActive:Bool {stitched != nil}
    var editingValue:Bool {textField != nil || numberEdit != nil}
    func t(_ zh:String,_ en:String)->String {english ? en : zh}
    init(_ request:J)throws {
        self.request=request;desktop=rect(request["virtualDesktop"]);scale=max(1,n(request,"scale",1))
        original=try cgImage(str(request,"imagePath"));displayed=original
        super.init(frame:CGRect(x:0,y:0,width:desktop.width/scale,height:desktop.height/scale))
        let preferences=loadJSON(str(request,"preferencesPath"))
        ink=str(preferences,"color","#ff3b30");numberFill=str(preferences,"numberColor",ink);lineStyle=str(preferences,"lineStyle","solid")
        labelAutomatic=b(preferences,"labelAutomatic");labelInk=labelAutomatic ? nil : str(preferences,"labelColor","#ffffff")
        outlineInk=str(preferences,"outlineColor","#ffffff")
        size=max(1,min(40,n(preferences,"strokeWidth",3)));fontSize=max(8,min(160,n(preferences,"fontSize",32)))
        numberSize=max(18,min(96,n(preferences,"numberSize",32)));numberValue=1
        radius=max(0,n(preferences,"radius"));outline=max(0,min(12,n(preferences,"outline",1)))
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
        overlay.isOpaque=false;overlay.backgroundColor = .clear
        addTrackingArea(NSTrackingArea(rect:bounds,options:[.mouseMoved,.activeAlways,.inVisibleRect],owner:self,userInfo:nil))
        NSApp.setActivationPolicy(.accessory);NSApp.activate(ignoringOtherApps:true)
        overlay.makeKeyAndOrderFront(nil);overlay.makeFirstResponder(self)
    }

    // MARK: Geometry shared with the Windows layout
    var screenRects:[CGRect] {
        let union=NSScreen.screens.reduce(CGRect.null){$0.union($1.frame)}
        let screens=NSScreen.screens.map{CGRect(x:$0.frame.minX-union.minX,y:union.maxY-$0.frame.maxY,width:$0.frame.width,height:$0.frame.height)}
            .map{$0.intersection(bounds)}.filter{!$0.isNull && $0.width>0 && $0.height>0}
        return screens.isEmpty ? [bounds] : screens
    }
    func points(_ r:CGRect)->CGRect {r.applying(CGAffineTransform(scaleX:1/scale,y:1/scale))}
    var toolbarButtons:[String] {longActive ? Array(Self.allButtons.prefix(4)) : Self.allButtons}
    func monitor(for r:CGRect)->CGRect {
        screenRects.max{a,c in
            let x=a.intersection(r),y=c.intersection(r)
            return (x.isNull ? 0 : x.width*x.height) < (y.isNull ? 0 : y.width*y.height)
        } ?? bounds
    }
    func toolbarLayout()->Layout? {
        guard let selection=selection,selection.width>=2,selection.height>=2 else{return nil}
        let r=points(selection),screen=monitor(for:r),count=toolbarButtons.count
        let columns=max(1,min(count,Int(screen.width/toolSize)))
        let width=CGFloat(columns)*toolSize,height=CGFloat((count+columns-1)/columns)*toolSize
        let showProperties = !longActive && (tool=="text" || magnifierPanelActive)
        let total=height+(showProperties ? toolSize:0)
        let left=min(max(r.minX,screen.minX),max(screen.minX,screen.maxX-width))
        let below=max(r.maxY+12,screen.minY),above=r.minY-12-total
        let top:CGFloat
        if below+total<=screen.maxY{top=below}
        else if above>=screen.minY && above+total<=screen.maxY{top=above}
        else{top=min(max(r.maxY-total,screen.minY),max(screen.minY,screen.maxY-total))}
        return Layout(bounds:CGRect(x:left,y:top,width:width,height:height),
            properties:showProperties ? CGRect(x:left,y:top+height,width:width,height:toolSize):nil,monitor:screen,columns:columns)
    }
    func cell(_ l:Layout,_ index:Int)->CGRect {
        CGRect(x:l.bounds.minX+CGFloat(index%l.columns)*toolSize,y:l.bounds.minY+CGFloat(index/l.columns)*toolSize,width:toolSize,height:toolSize)
    }
    func spinner(_ cell:CGRect)->(field:CGRect,up:CGRect,down:CGRect) {
        let field=CGRect(x:cell.minX+1,y:cell.minY+6,width:cell.width-2,height:cell.height-12)
        let splitX=field.maxX-15,splitY=field.midY
        return (field,CGRect(x:splitX,y:field.minY+1,width:field.maxX-1-splitX,height:splitY-field.minY-1),
            CGRect(x:splitX,y:splitY,width:field.maxX-1-splitX,height:field.maxY-1-splitY))
    }
    func propertyCells(_ panel:CGRect)->(CGRect,CGRect) {
        let top=panel.minY+4,height=panel.height-8,middle=min(panel.minX+108,panel.minX+panel.width/2)
        return (CGRect(x:panel.minX+4,y:top,width:middle-panel.minX-4,height:height),
            CGRect(x:middle+4,y:top,width:min(middle+164,panel.maxX-4)-middle-4,height:height))
    }
    func outlineSpinner(_ cell:CGRect)->CGRect {CGRect(x:max(cell.maxX-48,cell.minX),y:cell.minY,width:min(48,cell.width),height:cell.height)}
    func numberColorCells(_ cell:CGRect)->(label:CGRect,fill:CGRect) {
        (CGRect(x:cell.minX,y:cell.minY,width:cell.width/2,height:cell.height),CGRect(x:cell.midX,y:cell.minY,width:cell.width/2,height:cell.height))
    }
    var numberToolActive:Bool {tool=="number"||tool=="rounded-number"}
    var selectedMagnifier:Int? {
        guard let i=selected,objects.indices.contains(i),str(objects[i],"type")=="magnifier" else{return nil}
        return i
    }
    var magnifierPanelActive:Bool {tool=="magnifier" || (tool==nil && selectedMagnifier != nil)}
    /// The magnifier row, as on Windows: a "Style" label, five style buttons
    /// drawn like toolbar buttons, then the zoom, zoom-label and shadow cells.
    /// The magnifier row, as on Windows: a "Style" label and five style buttons
    /// drawn like toolbar buttons, a zoom drop-down, then plain check boxes.
    func magnifierPanel(_ panel:CGRect)->(label:CGRect,styles:[CGRect],zoomLabel:CGRect,select:CGRect,badge:CGRect,shadow:CGRect) {
        let label=CGRect(x:panel.minX+4,y:panel.minY,width:52,height:panel.height)
        let styles=(0..<5).map{CGRect(x:label.maxX+CGFloat($0)*toolSize,y:panel.minY,width:toolSize,height:panel.height)}
        func row(_ left:CGFloat,_ width:CGFloat)->CGRect {CGRect(x:left,y:panel.minY+8,width:width,height:panel.height-16)}
        let zoomLabel=row(styles[4].maxX+14,40),select=row(zoomLabel.maxX+4,64)
        let badge=row(select.maxX+18,104),shadow=row(badge.maxX+12,76)
        return (label,styles,zoomLabel,select,badge,shadow)
    }
    /// Rows of the open zoom menu, below the drop-down or above it near the display's bottom.
    func magnifierMenuItems(_ l:Layout)->[CGRect] {
        guard let panel=l.properties else{return []}
        let select=magnifierPanel(panel).select,item:CGFloat=24,height=item*CGFloat(magnifierScales.count)+2
        let top=select.maxY+2+height<=l.monitor.maxY ? select.maxY+2 : select.minY-2-height
        return magnifierScales.indices.map{CGRect(x:select.minX+1,y:top+1+CGFloat($0)*item,width:select.width-2,height:item)}
    }
    func hoveredMagnifierStyle(_ l:Layout)->String? {
        guard magnifierPanelActive,let panel=l.properties else{return nil}
        return magnifierPanel(panel).styles.firstIndex{$0.contains(pointer)}.map{magnifierStyles[$0]}
    }
    func magnifierObject(_ start:CGPoint,_ end:CGPoint)->J {
        var o:J=["id":UUID().uuidString,"type":"magnifier","style":magnifierStyle,"scale":magnifierScale,
            "badge":magnifierBadge,"shadow":magnifierShadow,"color":ink,"strokeWidth":min(32,size),
            "sx":((start.x+end.x)/2).rounded(),"sy":((start.y+end.y)/2).rounded(),
            "sw":max(8,abs(end.x-start.x)).rounded(),"sh":max(8,abs(end.y-start.y)).rounded()]
        let lens=placeMagnifierLens(o,selection ?? CGRect(origin:.zero,size:desktop.size))
        o["lx"]=lens.x;o["ly"]=lens.y
        return o
    }
    /// "style:<name>", "scale", "badge" or "shadow"; applies to the selected magnifier too.
    func changeMagnifier(_ change:String) {
        switch change {
        case "menu":magnifierMenu.toggle();needsDisplay=true;return
        case "badge":magnifierBadge.toggle()
        case "shadow":magnifierShadow.toggle()
        default:
            if change.hasPrefix("style:"){magnifierStyle=String(change.dropFirst(6))}
            if change.hasPrefix("scale:"),let value=Double(change.dropFirst(6)){magnifierScale=value}
        }
        guard let i=selectedMagnifier else{needsDisplay=true;return}
        remember()
        var o=objects[i]
        let relocate=(str(o,"style")=="inplace") != (magnifierStyle=="inplace") || n(o,"scale",2) != magnifierScale
        o.merge(["style":magnifierStyle,"scale":magnifierScale,"badge":magnifierBadge,"shadow":magnifierShadow]){_,v in v}
        if relocate,let area=selection {let lens=placeMagnifierLens(o,area);o["lx"]=lens.x;o["ly"]=lens.y}
        objects[i]=o;needsDisplay=true
    }
    func adoptMagnifier(_ o:J) {
        magnifierStyle=str(o,"style",magnifierStyle);magnifierScale=n(o,"scale",magnifierScale)
        magnifierBadge=o["badge"] as? Bool ?? true;magnifierShadow=o["shadow"] as? Bool ?? true
    }
    func magnifierHandles(_ o:J)->[(String,CGPoint)] {
        let g=MagnifierShape(o),resize=CGPoint(x:g.lx+g.lw/2,y:g.ly+g.lh/2)
        return g.style=="inplace" ? [("mag-resize",resize)] : [("mag-source",CGPoint(x:g.sx,y:g.sy)),("mag-resize",resize)]
    }
    /// The image a magnifier enlarges, with any mosaic applied; cached while the mosaics stay the same.
    func lensBase()->CGImage {
        let mosaics=objects.filter{str($0,"type")=="mosaic"}
        if mosaics.isEmpty{return displayed}
        let key=mosaics.map{"\(n($0,"x")),\(n($0,"y")),\(n($0,"width")),\(n($0,"height")),\(n($0,"blockSize"))"}.joined(separator:";")
        if let cache=lensCache,cache.key==key{return cache.image}
        let image=(try? composited(displayed,mosaics,0)) ?? displayed
        lensCache=(key,image);return image
    }
    func paletteRect(_ l:Layout)->CGRect {
        let width:CGFloat=122,height:CGFloat=colorTarget=="numberLabel" ? 84:58
        let colorCell=cell(l,Self.allButtons.firstIndex(of:"color")!)
        let anchor:CGRect
        switch colorTarget ?? "" {
        case "outline":anchor=l.properties.map{propertyCells($0).0} ?? colorCell
        case "numberLabel":anchor=numberColorCells(colorCell).label
        case "numberBackground":anchor=numberColorCells(colorCell).fill
        default:anchor=colorCell
        }
        let left=min(max(anchor.midX-width/2,l.monitor.minX),max(l.monitor.minX,l.monitor.maxX-width))
        let bottom=(l.properties ?? l.bounds).maxY
        let top=bottom+4+height<=l.monitor.maxY ? bottom+4 : max(l.monitor.minY,l.bounds.minY-4-height)
        return CGRect(x:left,y:top,width:width,height:height)
    }
    /// nil = outside the swatches; .some(nil) = automatic number ink.
    func paletteHit(_ p:CGPoint,_ l:Layout)->String?? {
        let palette=paletteRect(l)
        guard p.x>=palette.minX+6,p.x<palette.maxX-6,p.y>=palette.minY+6,p.y<palette.maxY-6 else{return nil}
        if colorTarget=="numberLabel" && p.y>=palette.minY+56 {return .some(nil)}
        let column=Int((p.x-palette.minX-6)/22),row=Int((p.y-palette.minY-6)/22)
        return column<5 && row<2 ? .some(paletteColors[row*5+column]) : nil
    }
    func hitToolbar(_ p:CGPoint,_ l:Layout)->String? {
        guard l.bounds.contains(p) else{return nil}
        let index=Int((p.y-l.bounds.minY)/toolSize)*l.columns+Int((p.x-l.bounds.minX)/toolSize)
        guard toolbarButtons.indices.contains(index) else{return nil}
        let button=toolbarButtons[index],c=cell(l,index)
        if button=="color" && numberToolActive && numberColorCells(c).label.contains(p){return "numberLabel"}
        if button=="thickness" {
            let s=spinner(c)
            if s.up.contains(p){return "thicker"}
            if s.down.contains(p){return "thinner"}
        }
        return button
    }
    func radiusButton(_ selection:CGRect)->CGRect {
        let r=points(selection),size:CGFloat=44,gap:CGFloat=12
        let left=r.maxX+gap+size<=bounds.width ? r.maxX+gap : (r.minX>=gap+size ? r.minX-gap-size : min(max(r.maxX-size,0),bounds.width-size))
        let top=r.minY+size<=bounds.height ? r.minY : max(0,bounds.height-size)
        return CGRect(x:left,y:top,width:size,height:size)
    }

    // MARK: Values shown on the toolbar
    func thicknessValue()->Int {
        if textField != nil{return Int(fontSize)}
        if let i=selected,objects.indices.contains(i) {
            let o=objects[i]
            switch str(o,"type") {
            case "text":return Int(n(o,"fontSize",fontSize))
            case "number":return Int(n(o,"size",numberSize))
            default:return Int(n(o,"strokeWidth",size))
            }
        }
        if tool=="text"{return Int(fontSize)}
        if numberToolActive{return Int(numberSize)}
        return Int(size)
    }
    func adjustThickness(_ step:Int) {
        if let field=textField {fontSize=max(8,min(160,fontSize+Double(step*2)));styleTextField(field);needsDisplay=true;return}
        if let i=selected,objects.indices.contains(i) {
            remember();objects[i]=resized(objects[i],step);needsDisplay=true;return
        }
        if tool=="text"{fontSize=max(8,min(160,fontSize+Double(step*2)))}
        else if numberToolActive{numberSize=max(18,min(96,numberSize+Double(step*2)))}
        else{size=max(1,min(40,size+Double(step)))}
        needsDisplay=true
    }
    func resized(_ object:J,_ step:Int)->J {
        var o=object
        switch str(o,"type") {
        case "text":o["fontSize"]=max(8,min(160,n(o,"fontSize",fontSize)+Double(step*2)))
        case "number":o["size"]=max(18,min(96,n(o,"size",numberSize)+Double(step*2)))
        case "mosaic":let w=max(1,min(40,n(o,"strokeWidth",size)+Double(step)));o["strokeWidth"]=w;o["blockSize"]=max(4,w*4)
        case "magnifier":o["strokeWidth"]=max(1,min(32,n(o,"strokeWidth",size)+Double(step)))
        default:o["strokeWidth"]=max(1,min(40,n(o,"strokeWidth",size)+Double(step)))
        }
        return o
    }
    func remember() {undoStack.append(objects);if undoStack.count>100{undoStack.removeFirst()};redoStack=[]}
    func updateSelected(_ patch:J) {
        if let index=selected,objects.indices.contains(index) {remember();objects[index].merge(patch){_,new in new};needsDisplay=true}
    }
    func applyColor(_ target:String,_ value:String?) {
        switch target {
        case "numberLabel":
            labelAutomatic=value==nil;labelInk=value
            if let i=selected,objects.indices.contains(i),str(objects[i],"type")=="number"{updateSelected(["labelColor":value ?? NSNull()])}
        case "numberBackground":
            numberFill=value ?? numberFill
            if let i=selected,objects.indices.contains(i),str(objects[i],"type")=="number"{updateSelected(["color":numberFill])}
        case "outline":
            outlineInk=value ?? outlineInk
            if let field=textField{styleTextField(field)}
            else if let i=selected,objects.indices.contains(i),str(objects[i],"type")=="text"{updateSelected(["outlineColor":outlineInk])}
        default:
            ink=value ?? ink
            if let field=textField{styleTextField(field)}
            else{updateSelected(["color":ink])}
        }
    }
    func cycleStyle() {
        let styles=["solid","dashed","dotted","dashDot"]
        lineStyle=styles[((styles.firstIndex(of:lineStyle) ?? 0)+1)%styles.count]
        if let i=selected,objects.indices.contains(i),["rectangle","ellipse","line","arrow"].contains(str(objects[i],"type")) {
            updateSelected(["lineStyle":lineStyle])
        }
    }
    @objc func undoAction(_ sender:Any?){if let last=undoStack.popLast(){redoStack.append(objects);objects=last;selected=nil;needsDisplay=true}}
    @objc func redoAction(_ sender:Any?){if let last=redoStack.popLast(){undoStack.append(objects);objects=last;selected=nil;needsDisplay=true}}
    @objc func deleteAction(_ sender:Any?){if let index=selected,objects.indices.contains(index){remember();objects.remove(at:index);selected=nil;needsDisplay=true}}
    func message(_ text:String){notice=text;needsDisplay=true}
    func press(_ button:String) {
        switch button {
        case "capture":doneAction(nil)
        case "cancel":cancelAction(nil)
        case "pin":pinAction(nil)
        case "long":commitValue();toggleLong(nil)
        case "color":
            let target=numberToolActive ? "numberBackground":"main"
            colorTarget=colorTarget==target ? nil:target
        case "numberLabel":colorTarget=colorTarget=="numberLabel" ? nil:"numberLabel"
        case "thicker":adjustThickness(1)
        case "thinner":adjustThickness(-1)
        case "thickness":break
        case "style":cycleStyle()
        case "undo":if editingValue{cancelValue()}else{undoAction(nil)}
        case "redo":redoAction(nil)
        case "delete":deleteAction(nil)
        default:
            if Self.tools.contains(button) {
                commitValue();tool=tool==button ? nil:button;selected=nil;draft=nil
            }
        }
        needsDisplay=true
    }

    // MARK: Pointer input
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
    func overControls(_ p:CGPoint)->Bool {
        guard let l=toolbarLayout() else{return false}
        if l.bounds.contains(p) || (l.properties?.contains(p) ?? false){return true}
        if colorTarget != nil && paletteRect(l).contains(p){return true}
        if magnifierMenu && magnifierMenuItems(l).contains(where:{$0.contains(p)}){return true}
        return !longActive && radiusButton(selection!).contains(p)
    }
    override func mouseMoved(with event:NSEvent) {
        cursor=local(event);pointer=convert(event.locationInWindow,from:nil)
        if selection==nil {hoverWindow=windows.first{$0.contains(cursor)}}
        if overControls(pointer) || longActive {NSCursor.arrow.set()}
        else if selection != nil && tool != "eraser" && objectUnderPointer(cursor) {NSCursor.openHand.set()}
        else {NSCursor.crosshair.set()}
        needsDisplay=true
    }
    override func mouseDown(with event:NSEvent) {
        let view=convert(event.locationInWindow,from:nil)
        dragStart=local(event);lastPoint=dragStart;startingRect=selection;draft=nil;notice=nil
        if let selection=selection,let l=toolbarLayout() {
            if event.clickCount==2 {
                if hitToolbar(view,l)==nil && tool != "eraser" {
                    commitValue()
                    if let i=objects.indices.reversed().first(where:{hitObject(objects[$0],dragStart,5*scale)}){editValue(i)}
                }
                return
            }
            if let target=colorTarget {
                if let hit=paletteHit(view,l) {
                    applyColor(target=="main" && tool=="text" && event.modifierFlags.contains(.shift) ? "outline":target,hit)
                    colorTarget=nil;needsDisplay=true;return
                }
                if paletteRect(l).contains(view){return}
            }
            if magnifierMenu {
                // Any click closes the zoom menu; a menu row also picks a zoom.
                magnifierMenu=false;needsDisplay=true
                if let index=magnifierMenuItems(l).firstIndex(where:{$0.contains(view)}) {
                    changeMagnifier("scale:\(magnifierScales[index])");return
                }
                if let panel=l.properties,magnifierPanel(panel).select.contains(view){return}
            }
            if let panel=l.properties,panel.contains(view),magnifierPanelActive {
                let cells=magnifierPanel(panel)
                if let index=cells.styles.firstIndex(where:{$0.contains(view)}){changeMagnifier("style:"+magnifierStyles[index])}
                else if cells.select.contains(view){changeMagnifier("menu")}
                else if cells.badge.contains(view){changeMagnifier("badge")}
                else if cells.shadow.contains(view){changeMagnifier("shadow")}
                needsDisplay=true;return
            }
            if let panel=l.properties,panel.contains(view) {
                let (first,second)=propertyCells(panel),s=spinner(outlineSpinner(second))
                if first.contains(view){colorTarget=colorTarget=="outline" ? nil:"outline"}
                else if s.up.contains(view){adjustOutline(1)}
                else if s.down.contains(view){adjustOutline(-1)}
                needsDisplay=true;return
            }
            if let button=hitToolbar(view,l) {
                if !["color","numberLabel"].contains(button){colorTarget=nil}
                press(button);return
            }
            colorTarget=nil
            if longActive{needsDisplay=true;return}
            commitValue()
            if radiusButton(selection).insetBy(dx:-8,dy:-8).contains(view) {
                radius=radius==0 ? min(32,Double(min(selection.width,selection.height))/2):0
                needsDisplay=true;return
            }
        }
        overlay.makeFirstResponder(self);dragging=true
        guard let r=selection else {dragMode="new";return}
        // As on Windows, an annotation under the pointer is adjusted or moved
        // whichever drawing tool is active; only empty space draws a new one.
        if tool != "eraser" && beginObjectDrag() {needsDisplay=true;return}
        if tool==nil || tool=="eraser" {
            selected=objects.indices.reversed().first{hitObject(objects[$0],dragStart,5*scale)}
            if tool=="eraser"{deleteAction(nil);dragging=false;return}
            handle=handleAt(dragStart,r)
            dragMode = !handle.isEmpty ? "resize" : (r.contains(dragStart) ? "move" : "new")
            if dragMode=="new"{selection=nil;objects=[];selected=nil}
        } else if r.contains(dragStart) {
            selected=nil
            if tool=="text"{beginText(nil,dragStart);dragging=false;return}
            var object:J=["id":UUID().uuidString,"type":tool!,"color":ink,"strokeWidth":size,"lineStyle":lineStyle]
            if ["rectangle","ellipse","mosaic"].contains(tool!) {
                object.merge(["x":dragStart.x,"y":dragStart.y,"width":0,"height":0,"blockSize":max(4,size*4)]){_,v in v}
            } else if ["arrow","line"].contains(tool!) {
                object.merge(["x1":dragStart.x,"y1":dragStart.y,"x2":dragStart.x,"y2":dragStart.y,
                    "cx":dragStart.x,"cy":dragStart.y]){_,v in v}
            } else if tool=="pen"{object["points"]=[["x":dragStart.x,"y":dragStart.y]]}
            else if tool=="magnifier"{object=magnifierObject(dragStart,dragStart)}
            else if numberToolActive {
                object.merge(["type":"number","shape":tool=="number" ? "circle":"roundedRectangle","color":numberFill,
                    "x":dragStart.x,"y":dragStart.y,"size":numberSize,"number":numberValue,
                    "labelColor":labelInk ?? NSNull()]){_,v in v}
                remember();objects.append(object);numberValue+=1;dragging=false;needsDisplay=true;return
            }
            draft=object;dragMode="draw"
        } else {dragging=false}
        needsDisplay=true
    }
    /// Starts adjusting the annotation under the pointer: a handle of the selected
    /// annotation, a magnifier handle, or the body of any annotation.
    func beginObjectDrag()->Bool {
        if let i=selected,objects.indices.contains(i) {
            let o=objects[i]
            if str(o,"type")=="arrow" && distance(point(o,"cx","cy"),dragStart)<=9*scale {
                remember();startingObject=o;dragMode="control";return true
            }
            if str(o,"type") != "magnifier" {
                handle=handleAt(dragStart,objectBounds(o))
                if !handle.isEmpty {remember();startingObject=o;dragMode="object-resize";return true}
            }
        }
        for i in objects.indices.reversed() where str(objects[i],"type")=="magnifier" {
            if let hit=magnifierHandles(objects[i]).first(where:{distance($0.1,dragStart)<=9*scale}) {
                selected=i;adoptSelection(objects[i]);remember();startingObject=objects[i];dragMode=hit.0;return true
            }
        }
        guard let i=objects.indices.reversed().first(where:{hitObject(objects[$0],dragStart,5*scale)}) else{return false}
        selected=i;adoptSelection(objects[i]);remember();startingObject=objects[i];dragMode="object"
        return true
    }
    /// Picks up the selected annotation's settings and, while a drawing tool is
    /// active, switches to that annotation's tool as the Windows selector does.
    func adoptSelection(_ o:J) {
        let type=str(o,"type")
        if type=="number"{numberSize=n(o,"size",numberSize)}
        if type=="magnifier"{adoptMagnifier(o)}
        if tool != nil {
            let match=type=="number" ? (str(o,"shape")=="roundedRectangle" ? "rounded-number":"number") : type
            if Self.tools.contains(match){tool=match}
        }
    }
    func objectUnderPointer(_ p:CGPoint)->Bool {
        if objects.contains(where:{str($0,"type")=="magnifier" && magnifierHandles($0).contains{distance($0.1,p)<=9*scale}}) {return true}
        return objects.contains{hitObject($0,p,5*scale)}
    }
    override func mouseDragged(with event:NSEvent) {
        let p=local(event);cursor=p;pointer=convert(event.locationInWindow,from:nil)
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
        case "object":
            if let i=selected,let o=startingObject {
                if str(o,"type")=="magnifier" && str(o,"style") != "inplace" {
                    // Dragging moves the callout lens; the magnified spot stays put.
                    objects[i]["lx"]=n(o,"lx")+p.x-dragStart.x;objects[i]["ly"]=n(o,"ly")+p.y-dragStart.y
                } else {objects[i]=moved(o,p.x-dragStart.x,p.y-dragStart.y)}
            }
        case "mag-source":
            if let i=selected,let o=startingObject {
                objects[i]["sx"]=p.x;objects[i]["sy"]=p.y
                if str(o,"style")=="inplace"{objects[i]["lx"]=p.x;objects[i]["ly"]=p.y}
            }
        case "mag-resize":
            if let i=selected,let o=startingObject {
                let g=MagnifierShape(o)
                let ratio=min(8,max(0.2,max(abs(p.x-g.lx)/max(1,g.lw/2),abs(p.y-g.ly)/max(1,g.lh/2))))
                objects[i]["sw"]=min(4000,max(8,(g.sw*ratio).rounded()));objects[i]["sh"]=min(4000,max(8,(g.sh*ratio).rounded()))
            }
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
                case "magnifier":o=magnifierObject(dragStart,p)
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
        if let o=draft {
            if str(o,"type") != "magnifier" || distance(p,dragStart)>3*scale {remember();objects.append(o)}
            draft=nil
        }
        if let r=selection,r.width<2||r.height<2{selection=nil}
        dragging=false;dragMode="";needsDisplay=true
    }

    // MARK: Editing text and numbers in place
    func styleTextField(_ field:NSTextField) {
        let pointSize=CGFloat(fontSize)/scale
        field.font=NSFont(name:"PingFang TC",size:pointSize) ?? NSFont.systemFont(ofSize:pointSize)
        field.textColor=color(ink)
        field.sizeToFit()
        field.frame.size.width=max(field.frame.width+pointSize,120)
    }
    func beginText(_ index:Int?,_ p:CGPoint) {
        commitValue()
        let field=NSTextField(string:"")
        field.isBordered=false;field.drawsBackground=false;field.focusRingType = .none;field.isEditable=true
        field.delegate=self;field.cell?.wraps=false;field.cell?.isScrollable=true
        var origin=CGPoint(x:p.x,y:p.y)
        if let i=index,objects.indices.contains(i) {
            let o=objects[i];field.stringValue=str(o,"text");fontSize=n(o,"fontSize",fontSize)
            ink=str(o,"color",ink);outlineInk=str(o,"outlineColor",outlineInk);outline=n(o,"outlineWidth",outline)
            origin=CGPoint(x:n(o,"x"),y:n(o,"y")-fontSize)
        }
        textIndex=index;textReplace=index != nil;textField=field
        styleTextField(field)
        field.setFrameOrigin(CGPoint(x:origin.x/scale,y:origin.y/scale))
        addSubview(field);overlay?.makeFirstResponder(field)
        if index != nil{field.selectText(nil)}
        needsDisplay=true
    }
    func editValue(_ index:Int) {
        guard objects.indices.contains(index) else{return}
        selected=index
        switch str(objects[index],"type") {
        case "text":beginText(index,.zero)
        case "number":numberEdit=(index,String(Int(n(objects[index],"number",1))),true)
        default:break
        }
        needsDisplay=true
    }
    func commitValue() {
        if let field=textField {
            let text=field.stringValue
            field.removeFromSuperview();textField=nil
            if let i=textIndex,objects.indices.contains(i) {
                remember()
                if text.isEmpty{objects.remove(at:i);selected=nil}
                else{objects[i].merge(["text":text,"fontSize":fontSize,"color":ink,"outlineColor":outlineInk,"outlineWidth":outline]){_,v in v}}
            } else if !text.isEmpty {
                let origin=CGPoint(x:field.frame.minX*scale,y:field.frame.minY*scale)
                remember()
                objects.append(["id":UUID().uuidString,"type":"text","x":origin.x,"y":origin.y+fontSize,
                    "text":text,"fontSize":fontSize,"fontFamily":"PingFang TC","color":ink,"strokeWidth":size,
                    "bold":false,"italic":false,"outlineColor":outlineInk,"outlineWidth":outline])
            }
            textIndex=nil;overlay?.makeFirstResponder(self)
        }
        if let edit=numberEdit {
            numberEdit=nil
            if let value=Int(edit.digits),value>0,objects.indices.contains(edit.index) {
                remember();objects[edit.index]["number"]=value;numberValue=max(numberValue,value+1)
            }
        }
        needsDisplay=true
    }
    func cancelValue() {
        textField?.removeFromSuperview();textField=nil;textIndex=nil;numberEdit=nil
        overlay?.makeFirstResponder(self);needsDisplay=true
    }
    func control(_ control:NSControl,textView:NSTextView,doCommandBy selector:Selector)->Bool {
        if selector==#selector(NSResponder.insertNewline(_:)){commitValue();return true}
        if selector==#selector(NSResponder.cancelOperation(_:)){cancelValue();return true}
        return false
    }
    func controlTextDidChange(_ obj:Notification) {
        textReplace=false
        if let field=textField{styleTextField(field)}
        needsDisplay=true
    }
    func adjustOutline(_ step:Int) {
        outline=max(0,min(12,outline+Double(step)))
        if textField==nil,let i=selected,objects.indices.contains(i),str(objects[i],"type")=="text"{updateSelected(["outlineWidth":outline])}
        needsDisplay=true
    }

    // MARK: Keyboard and wheel
    override func keyDown(with event:NSEvent) {
        let text=event.charactersIgnoringModifiers ?? "",command=event.modifierFlags.contains(.command)
        if var edit=numberEdit {
            switch event.keyCode {
            case 53:cancelValue()
            case 36,76:commitValue()
            case 51:if edit.replace{edit.digits=""};edit.replace=false;edit.digits=String(edit.digits.dropLast());numberEdit=edit
            case 117:if edit.replace{edit.digits="";edit.replace=false;numberEdit=edit}
            default:
                if let c=event.characters,c.count==1,c.allSatisfy({$0.isASCII && $0.isNumber}) {
                    if edit.replace{edit.digits="";edit.replace=false}
                    if edit.digits.count<4{edit.digits+=c};numberEdit=edit
                }
            }
            needsDisplay=true;return
        }
        if event.keyCode==53{cancelAction(nil);return}
        if event.keyCode==36||event.keyCode==76{doneAction(nil);return}
        if longActive{return}
        if event.keyCode==120 {if dragMode.isEmpty,let i=selected{editValue(i)};return}
        if command && text.lowercased()=="z"{event.modifierFlags.contains(.shift) ? redoAction(nil) : undoAction(nil);return}
        if command && text.lowercased()=="y"{redoAction(nil);return}
        if event.keyCode==51 || event.keyCode==117{deleteAction(nil);return}
        if [123,124,125,126].contains(Int(event.keyCode)),dragMode.isEmpty,let r=selection {
            let step:CGFloat=event.modifierFlags.contains(.shift) ? 10:1
            let dx:CGFloat=event.keyCode==123 ? -step : (event.keyCode==124 ? step:0)
            let dy:CGFloat=event.keyCode==126 ? -step : (event.keyCode==125 ? step:0)
            let next=r.offsetBy(dx:dx,dy:dy)
            if CGRect(origin:.zero,size:desktop.size).contains(next){selection=next;objects=objects.map{moved($0,dx,dy)}}
            needsDisplay=true
        }
    }
    override func scrollWheel(with event:NSEvent) {
        let now=ProcessInfo.processInfo.systemUptime
        if longActive {
            _=now
            message(t("請把滑鼠移到綠框內再滾動","Move the pointer inside the green frame, then scroll"))
            return
        }
        // Trackpads report many small deltas; treat every 10 points as one wheel notch.
        wheelAccumulator+=event.hasPreciseScrollingDeltas ? event.scrollingDeltaY/10 : event.scrollingDeltaY
        guard abs(wheelAccumulator)>=1 else{return}
        let step=wheelAccumulator>0 ? 1:-1;wheelAccumulator=0
        let shift=event.modifierFlags.contains(.shift)
        if numberEdit != nil{return}
        if let field=textField {
            if shift{adjustOutline(step)}else{fontSize=max(8,min(160,fontSize+Double(step*2)));styleTextField(field)}
            needsDisplay=true;return
        }
        let p=local(event)
        var target=objects.indices.reversed().first{hitObject(objects[$0],p,5*scale)}
        if target==nil,let i=selected,objects.indices.contains(i),str(objects[i],"type")=="number",selection?.contains(p) ?? false {target=i}
        if let i=target {
            remember()
            if shift && str(objects[i],"type")=="text" {
                objects[i]["outlineWidth"]=max(0,min(12,n(objects[i],"outlineWidth",outline)+Double(step)));outline=n(objects[i],"outlineWidth")
            } else{objects[i]=resized(objects[i],step)}
            selected=i
        } else if let r=selection {
            radius=max(0,min(Double(min(r.width,r.height))/2,radius+Double(step*4)))
        }
        needsDisplay=true
    }

    // MARK: Drawing
    override func draw(_ dirtyRect:NSRect) {
        NSImage(cgImage:displayed,size:bounds.size).draw(in:bounds,from:.zero,operation:.copy,fraction:1,respectFlipped:true,hints:nil)
        NSColor.black.withAlphaComponent(0.48).setFill()
        let corner=radius/scale
        if let r=selection {
            let local=points(r)
            let shade=NSBezierPath(rect:bounds)
            shade.append(NSBezierPath(roundedRect:local,xRadius:corner,yRadius:corner))
            shade.windingRule = .evenOdd;shade.fill()
            if !longActive {
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(roundedRect:local,xRadius:corner,yRadius:corner).addClip()
                NSGraphicsContext.current?.cgContext.scaleBy(x:1/scale,y:1/scale)
                for (i,object) in objects.enumerated() where !(textField != nil && i==textIndex) {
                    drawObject(object,str(object,"type")=="magnifier" ? lensBase():displayed)
                }
                if let object=draft{drawObject(object,str(object,"type")=="magnifier" ? lensBase():displayed)}
                NSGraphicsContext.restoreGraphicsState()
            }
            if longActive {
                // The page shows through the frame and receives the user's own
                // wheel; the border sits outside so it is never captured.
                NSGraphicsContext.current?.compositingOperation = .clear
                NSBezierPath(rect:local).fill()
                NSGraphicsContext.current?.compositingOperation = .sourceOver
                selectionGreen.setStroke();let border=NSBezierPath(rect:local.insetBy(dx:-2.5,dy:-2.5));border.lineWidth=3;border.stroke()
            } else {
                selectionGreen.setStroke();let border=NSBezierPath(roundedRect:local,xRadius:corner,yRadius:corner);border.lineWidth=3;border.stroke()
            }
            if !longActive {
                NSColor.white.setFill()
                for p in corners(r).values{CGRect(x:p.x/scale-5,y:p.y/scale-5,width:11,height:11).fill()}
                drawRadiusButton(radiusButton(r))
                drawSelectedObject()
            }
            if let stitched=stitched{drawLongPreview(stitched,local)}
            let caption=stitched.map{t("長擷圖：在綠框內向下滾動 · \($0.width) × \($0.height) px","Scroll inside the green frame · \($0.width) × \($0.height) px")}
                ?? t("\(Int(r.width)) × \(Int(r.height)) px · 圓角 \(Int(radius)) px","\(Int(r.width)) × \(Int(r.height)) px · radius \(Int(radius)) px")
            let labelY=local.minY>=34 ? local.minY-28 : min(local.maxY+10,bounds.height-22)
            drawLabel(caption,CGPoint(x:local.minX,y:labelY),height:22)
            drawEditField()
            if let l=toolbarLayout() {
                drawToolbar(l)
                if colorTarget != nil{drawPalette(l)}
                else if magnifierMenu && magnifierPanelActive{drawMagnifierMenu(l)}
                else if !dragging,let style=hoveredMagnifierStyle(l){drawHint("magnifier-style:"+style,l)}
                else if !dragging,let button=hitToolbar(pointer,l){drawHint(button,l)}
            }
            drawEditHint()
        } else {
            bounds.fill()
            if let r=hoverWindow {
                selectionGreen.setStroke();let border=NSBezierPath(rect:points(r));border.lineWidth=3;border.stroke()
            }
            let instructions=t("移動游標偵測視窗 · 拖曳自由框選 · 滾輪調整圓角 · 方向鍵微調 · Enter 確認",
                "Move to detect windows · Drag to select · Scroll for corner radius · Arrow keys nudge · Enter to confirm")
            (instructions as NSString).draw(at:CGPoint(x:24,y:24),withAttributes:[.font:NSFont.systemFont(ofSize:14),.foregroundColor:rgb(0xfffff0)])
            if !dragging{drawMagnifier()}
        }
        if let notice=notice {
            let anchor=toolbarLayout().map{CGPoint(x:$0.bounds.minX,y:($0.properties ?? $0.bounds).maxY+34)} ?? CGPoint(x:24,y:48)
            drawLabel(notice,anchor,height:24)
        }
    }
    func drawLabel(_ text:String,_ origin:CGPoint,height:CGFloat=24) {
        let attrs:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:13),.foregroundColor:uiPaper]
        let size=(text as NSString).size(withAttributes:attrs)
        let x=min(max(0,origin.x),max(0,bounds.width-size.width-16))
        uiInk.setFill();CGRect(x:x,y:origin.y,width:size.width+16,height:height).fill()
        (text as NSString).draw(at:CGPoint(x:x+8,y:origin.y+(height-size.height)/2),withAttributes:attrs)
    }
    func drawSelectedObject() {
        guard let i=selected,objects.indices.contains(i),textField==nil else{return}
        let o=objects[i],b=points(objectBounds(o))
        NSColor.white.setStroke();NSBezierPath(rect:b).stroke()
        if str(o,"type") != "magnifier" {
            for p in corners(b).values{NSColor.white.setFill();CGRect(x:p.x-3,y:p.y-3,width:6,height:6).fill()}
        }
        if str(o,"type")=="arrow" {
            let p=point(o,"cx","cy");NSColor.white.setFill()
            NSBezierPath(ovalIn:CGRect(x:p.x/scale-5,y:p.y/scale-5,width:10,height:10)).fill()
        }
        if str(o,"type")=="magnifier" {
            for (_,p) in magnifierHandles(o) {
                let dot=NSBezierPath(ovalIn:CGRect(x:p.x/scale-6,y:p.y/scale-6,width:12,height:12))
                NSColor.white.setFill();dot.fill();uiInk.setStroke();dot.lineWidth=1.5;dot.stroke()
            }
        }
    }
    func drawRadiusButton(_ button:CGRect) {
        rgb(0x187bff).setFill();NSColor.white.setStroke()
        let outer=NSBezierPath(roundedRect:button,xRadius:6,yRadius:6);outer.lineWidth=2;outer.fill();outer.stroke()
        let inner=NSBezierPath(roundedRect:button.insetBy(dx:11,dy:11),xRadius:4,yRadius:4);inner.lineWidth=2;inner.stroke()
    }
    func drawEditField() {
        guard let field=textField else{return}
        let frame=field.frame.insetBy(dx:-3,dy:-2)
        NSColor.white.setStroke();let box=NSBezierPath(rect:frame);box.setLineDash([4,3],count:2,phase:0);box.stroke()
    }
    func drawLongPreview(_ stitched:CGImage,_ r:CGRect) {
        var width=min(180,bounds.width-r.maxX-20),left=r.maxX+12
        if width<90 {width=min(180,r.minX-20);left=r.minX-width-12}
        guard width>=60 else{return}
        let height=max(60,min(bounds.height-40,CGFloat(stitched.height)/CGFloat(stitched.width)*width))
        let top=max(10,(bounds.height-height)/2)
        NSImage(cgImage:stitched,size:CGSize(width:width,height:height)).draw(in:CGRect(x:left,y:top,width:width,height:height),
            from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
    }
    func drawToolbar(_ l:Layout) {
        uiPaper.setFill();l.bounds.fill()
        let glyphs:[String:Int]=["capture":10,"long":12,"cancel":11,"pin":13,"rectangle":0,"ellipse":1,"pen":2,"arrow":3,"text":4,
            "number":5,"rounded-number":15,"mosaic":6,"magnifier":21,"eraser":7,"line":14,"color":8,"style":18,"undo":9,"redo":19,"delete":20]
        for (index,button) in toolbarButtons.enumerated() {
            let c=cell(l,index)
            if button=="thickness"{drawSpinner(c,thicknessValue());continue}
            if button=="color" && numberToolActive{drawNumberColorCells(c);continue}
            let capture=index<4
            let selectedState:Bool,enabled:Bool
            switch button {
            case "long":selectedState=longActive;enabled=true
            case "color":selectedState=colorTarget=="main";enabled=true
            case "undo":selectedState=false;enabled = !undoStack.isEmpty || editingValue
            case "redo":selectedState=false;enabled = !redoStack.isEmpty
            case "delete":selectedState=false;enabled=selected != nil
            default:selectedState=tool==button;enabled=true
            }
            let hovered=enabled && c.contains(pointer)
            let fill:NSColor
            switch (capture,selectedState,hovered) {
            case (true,true,_):fill=rgb(0xc6c6c6)
            case (true,false,true):fill=rgb(0xcccccc)
            case (true,false,false):fill=rgb(0xdadada)
            case (false,true,_):fill=uiSelected
            case (false,false,true):fill=uiHover
            default:fill=uiPaper
            }
            fill.setFill();c.fill()
            drawToolbarGlyph(glyphs[button] ?? -1,c,enabled ? uiInk:uiDisabled,swatch:color(ink),style:lineStyle)
            if capture && selectedState{uiInk.setFill();CGRect(x:c.minX+14,y:c.minY+36,width:16,height:2).fill()}
        }
        if !longActive {
            let first=cell(l,4)
            uiBorder.setFill()
            if 4%l.columns==0{CGRect(x:l.bounds.minX+7,y:first.minY,width:l.bounds.width-14,height:1).fill()}
            else{CGRect(x:first.minX,y:first.minY+8,width:1,height:toolSize-16).fill()}
        }
        if let panel=l.properties{drawProperties(panel)}
    }
    func drawSpinner(_ cell:CGRect,_ value:Int) {
        let s=spinner(cell)
        uiBorder.setFill();s.field.fill()
        NSColor.white.setFill();CGRect(x:s.field.minX+1,y:s.field.minY+1,width:s.up.minX-s.field.minX-1,height:s.field.height-2).fill()
        for (arrow,direction) in [(s.up,CGFloat(-1)),(s.down,CGFloat(1))] {
            (arrow.contains(pointer) ? uiHover:rgb(0xf2f4f1)).setFill();arrow.fill()
            let glyph=NSBezierPath()
            glyph.move(to:CGPoint(x:arrow.midX-4,y:arrow.midY-direction*2));glyph.line(to:CGPoint(x:arrow.midX+4,y:arrow.midY-direction*2))
            glyph.line(to:CGPoint(x:arrow.midX,y:arrow.midY+direction*3));glyph.close();uiInk.setFill();glyph.fill()
        }
        uiBorder.setFill();CGRect(x:s.up.minX-1,y:s.up.minY,width:1,height:s.field.height-2).fill()
        CGRect(x:s.down.minX,y:s.down.minY,width:s.down.width,height:1).fill()
        let attrs:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:13),.foregroundColor:uiInk]
        let text=String(value) as NSString,size=text.size(withAttributes:attrs)
        text.draw(at:CGPoint(x:s.field.minX+(s.up.minX-s.field.minX-size.width)/2,y:s.field.midY-size.height/2),withAttributes:attrs)
    }
    func drawNumberColorCells(_ cell:CGRect) {
        let cells=numberColorCells(cell)
        var fill=numberFill,label=labelInk as? String
        if let i=selected,objects.indices.contains(i),str(objects[i],"type")=="number" {
            fill=str(objects[i],"color",numberFill);label=objects[i]["labelColor"] as? String
        }
        for (bounds,target,swatch) in [(cells.label,"numberLabel",numberInk(label,fill)),(cells.fill,"numberBackground",fill)] {
            let isSelected=colorTarget==target
            (isSelected ? uiSelected : (bounds.contains(pointer) ? uiHover:uiPaper)).setFill();bounds.fill()
            let box=CGRect(x:bounds.midX-7,y:bounds.midY-7,width:14,height:14)
            uiInk.setFill();box.fill();color(swatch).setFill();box.insetBy(dx:1,dy:1).fill()
            if isSelected{uiInk.setFill();CGRect(x:bounds.midX-5,y:bounds.midY+12,width:10,height:2).fill()}
            if target=="numberLabel" {
                color(numberInk(nil,swatch)).setStroke()
                let a=NSBezierPath();a.lineWidth=1
                a.move(to:CGPoint(x:bounds.midX-4,y:bounds.midY+4));a.line(to:CGPoint(x:bounds.midX,y:bounds.midY-4))
                a.line(to:CGPoint(x:bounds.midX+4,y:bounds.midY+5));a.move(to:CGPoint(x:bounds.midX-2,y:bounds.midY+1))
                a.line(to:CGPoint(x:bounds.midX+3,y:bounds.midY+1));a.stroke()
            }
        }
    }
    func drawProperties(_ panel:CGRect) {
        rgb(0xf5f5f5).setFill();panel.fill()
        if magnifierPanelActive {drawMagnifierProperties(panel);return}
        let (first,second)=propertyCells(panel)
        rgb(0x767676).setFill();first.fill()
        (colorTarget=="outline" ? uiSelected : (first.contains(pointer) ? uiHover:NSColor.white)).setFill();first.insetBy(dx:1,dy:1).fill()
        let swatch=CGRect(x:first.maxX-23,y:first.minY+8,width:18,height:first.height-16)
        rgb(0x767676).setFill();swatch.fill();color(outlineInk).setFill();swatch.insetBy(dx:1,dy:1).fill()
        let attrs:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:13),.foregroundColor:uiInk]
        (t("外框色","Outline") as NSString).draw(at:CGPoint(x:first.minX+6,y:first.minY+8),withAttributes:attrs)
        (t("外框粗細","Outline width") as NSString).draw(at:CGPoint(x:second.minX+5,y:second.minY+8),withAttributes:attrs)
        drawSpinner(outlineSpinner(second),Int(outline))
    }
    /// Text #252525 on white (15.3:1) or hover #E0EDE6 (12.6:1), as on Windows.
    func drawMagnifierProperties(_ panel:CGRect) {
        let cells=magnifierPanel(panel)
        let attrs:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:13),.foregroundColor:uiInk]
        (t("樣式","Style") as NSString).draw(at:CGPoint(x:cells.label.minX+4,y:cells.label.midY-8),withAttributes:attrs)
        for (index,cell) in cells.styles.enumerated() {
            let chosen=magnifierStyles[index]==magnifierStyle
            (chosen ? uiSelected : (cell.contains(pointer) ? uiHover:uiPaper)).setFill();cell.fill()
            drawToolbarGlyph(30+index,cell,uiInk)
        }
        (t("倍率","Zoom") as NSString).draw(at:CGPoint(x:cells.zoomLabel.minX,y:cells.zoomLabel.midY-8),withAttributes:attrs)
        // Zoom drop-down: #252525 on white (15.3:1) or hover #E0EDE6 (12.6:1).
        let select=cells.select
        (magnifierMenu ? rgb(0x1d5fb4):rgb(0x767676)).setFill();select.fill()
        (!magnifierMenu && select.contains(pointer) ? uiHover:NSColor.white).setFill()
        select.insetBy(dx:magnifierMenu ? 2:1,dy:magnifierMenu ? 2:1).fill()
        (formatMagnifierScale(magnifierScale) as NSString).draw(at:CGPoint(x:select.minX+8,y:select.midY-8),withAttributes:attrs)
        let caret=NSBezierPath(),cx=select.maxX-12,cy=select.midY-2
        caret.move(to:CGPoint(x:cx-4,y:cy));caret.line(to:CGPoint(x:cx+4,y:cy));caret.line(to:CGPoint(x:cx,y:cy+4));caret.close()
        uiInk.setFill();caret.fill()
        // Plain check boxes without a frame around them.
        for (cell,text,on) in [(cells.badge,t("倍率標籤","Zoom label"),magnifierBadge),(cells.shadow,t("陰影","Shadow"),magnifierShadow)] {
            let box=CGRect(x:cell.minX,y:cell.midY-7,width:14,height:14)
            (on ? rgb(0x1d5fb4):rgb(0x767676)).setFill();box.fill()
            if on {
                let check=NSBezierPath();check.lineWidth=2;NSColor.white.setStroke()
                check.move(to:CGPoint(x:box.minX+3,y:box.midY));check.line(to:CGPoint(x:box.minX+6,y:box.midY+3))
                check.line(to:CGPoint(x:box.maxX-3,y:box.midY-4));check.stroke()
            } else {NSColor.white.setFill();box.insetBy(dx:1,dy:1).fill()}
            (text as NSString).draw(at:CGPoint(x:box.maxX+6,y:cell.midY-8),withAttributes:attrs)
        }
    }
    /// Open zoom menu: the current zoom is white on #1D5FB4 (6.7:1), the hovered row #252525 on #E0EDE6.
    func drawMagnifierMenu(_ l:Layout) {
        let items=magnifierMenuItems(l)
        guard let first=items.first,let last=items.last else{return}
        rgb(0x767676).setFill();CGRect(x:first.minX-1,y:first.minY-1,width:first.width+2,height:last.maxY-first.minY+2).fill()
        for (item,value) in zip(items,magnifierScales) {
            let current=abs(value-magnifierScale)<0.01
            (current ? rgb(0x1d5fb4) : (item.contains(pointer) ? uiHover:NSColor.white)).setFill();item.fill()
            (formatMagnifierScale(value) as NSString).draw(at:CGPoint(x:item.minX+7,y:item.midY-8),
                withAttributes:[.font:NSFont.systemFont(ofSize:13),.foregroundColor:current ? NSColor.white:uiInk])
        }
    }
    func drawPalette(_ l:Layout) {
        let palette=paletteRect(l)
        uiPaper.setFill();rgb(0xb8b8b8).setStroke()
        let frame=NSBezierPath(roundedRect:palette.insetBy(dx:0.5,dy:0.5),xRadius:4,yRadius:4);frame.fill();frame.stroke()
        for (index,value) in paletteColors.enumerated() {
            let swatch=CGRect(x:palette.minX+7+CGFloat(index%5)*22,y:palette.minY+7+CGFloat(index/5)*22,width:18,height:18)
            color(value).setFill();swatch.fill();rgb(0xb8b8b8).setStroke();NSBezierPath(rect:swatch).stroke()
        }
        if colorTarget=="numberLabel" {
            (t("自動","Automatic") as NSString).draw(at:CGPoint(x:palette.minX+10,y:palette.minY+57),
                withAttributes:[.font:NSFont.systemFont(ofSize:13),.foregroundColor:uiInk])
        }
    }
    func hintText(_ button:String)->String {
        switch button {
        case "capture":return t("確認擷取","Capture")
        case "long":return t("長擷圖","Scrolling capture")
        case "cancel":return t("取消","Cancel")
        case "pin":return t("擷取並釘選到螢幕","Capture and pin to screen")
        case "rectangle":return t("矩形","Rectangle")
        case "ellipse":return t("橢圓","Ellipse")
        case "line":return t("直線","Line")
        case "pen":return t("畫筆","Freehand")
        case "arrow":return t("箭頭","Arrow")
        case "text":return t("文字 · 點兩下物件可重編","Text · Double-click an object to edit")
        case "number":return t("編號 · 點兩下物件可重編","Number · Double-click an object to edit")
        case "rounded-number":return t("圓角矩形編號 · 點兩下物件可重編","Rounded rectangle number · Double-click an object to edit")
        case "mosaic":return t("馬賽克","Mosaic")
        case let style where style.hasPrefix("magnifier-style:"):return magnifierStyleLabel(String(style.dropFirst(16)),english)
        case "magnifier":return t("局部放大鏡 · 拖曳框選要放大的區域","Magnifier · Drag over the area to magnify")
        case "eraser":return t("橡皮擦","Eraser")
        case "color":return numberToolActive ? t("選擇編號背景色","Choose number background") : t("選擇顏色","Choose color")
        case "numberLabel":return labelInk==nil ? t("編號文字色（自動）","Number text color (automatic)") : t("編號文字色","Number text color")
        case "thinner":return t("縮小筆寬或字級","Decrease width or size")
        case "thickness":return t("粗細／大小","Stroke width or size")
        case "thicker":return t("增加筆寬或字級","Increase width or size")
        case "style":
            switch lineStyle {
            case "dashed":return t("虛線 · 點按切換","Dashed · Click to cycle")
            case "dotted":return t("點線 · 點按切換","Dotted · Click to cycle")
            case "dashDot":return t("點劃線 · 點按切換","Dash-dot · Click to cycle")
            default:return t("實線 · 點按切換","Solid · Click to cycle")
            }
        case "undo":return t("復原","Undo")
        case "redo":return t("重做","Redo")
        default:return t("刪除選取的標註","Delete selected annotation")
        }
    }
    func drawHint(_ button:String,_ l:Layout) {
        let text=hintText(button)
        let attrs:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:13),.foregroundColor:uiPaper]
        let width=(text as NSString).size(withAttributes:attrs).width+16
        let left=min(max(pointer.x-width/2,l.monitor.minX),max(l.monitor.minX,l.monitor.maxX-width))
        let toolbar=l.properties ?? l.bounds
        let top=toolbar.maxY+29<=l.monitor.maxY ? toolbar.maxY+5 : max(l.monitor.minY,l.bounds.minY-29)
        drawLabel(text,CGPoint(x:left,y:top),height:24)
    }
    func drawEditHint() {
        var anchor:CGRect?,text=""
        if let edit=numberEdit,objects.indices.contains(edit.index) {
            anchor=points(objectBounds(objects[edit.index]))
            text=t("編輯編號：\(edit.digits.isEmpty ? "–":edit.digits)　·　Enter 確認　·　Esc 取消","Number: \(edit.digits.isEmpty ? "–":edit.digits)  ·  Enter: Apply  ·  Esc: Cancel")
        } else if let field=textField {
            anchor=field.frame
            text=textReplace ? t("已全選　·　Delete 清除","All text selected  ·  Delete: Clear")
                : t("⌘A 全選　·　Enter 確認　·　Esc 取消","⌘A: Select all  ·  Enter: Apply  ·  Esc: Cancel")
        }
        guard let a=anchor,let selection=selection else{return}
        let limit=min(points(selection).maxY,monitor(for:a).maxY)
        let top=a.maxY+7+24<=limit ? a.maxY+7 : max(0,a.minY-31)
        drawLabel(text,CGPoint(x:a.minX,y:top),height:24)
    }
    func drawMagnifier() {
        let panelWidth:CGFloat=240,panelHeight:CGFloat=158,columns=11,rows=5,pixel:CGFloat=20,padding:CGFloat=10
        let p=CGPoint(x:cursor.x/scale,y:cursor.y/scale)
        let x=p.x+28+panelWidth<=bounds.width ? p.x+28 : max(0,p.x-28-panelWidth)
        let y=p.y+28+panelHeight<=bounds.height ? p.y+28 : max(0,p.y-28-panelHeight)
        let panel=CGRect(x:x,y:y,width:panelWidth,height:panelHeight)
        rgb(0x10231c).setFill();panel.fill()
        // Sample whole desktop pixels so each enlarged cell is one captured pixel.
        let px=Int(cursor.x),py=Int(cursor.y)
        let sx=min(max(px-columns/2,0),max(0,displayed.width-columns)),sy=min(max(py-rows/2,0),max(0,displayed.height-rows))
        if let crop=displayed.cropping(to:CGRect(x:sx,y:sy,width:columns,height:rows)) {
            NSGraphicsContext.saveGraphicsState();NSGraphicsContext.current?.imageInterpolation = .none
            NSImage(cgImage:crop,size:CGSize(width:CGFloat(columns)*pixel,height:CGFloat(rows)*pixel)).draw(
                in:CGRect(x:x+padding,y:y+padding,width:CGFloat(columns)*pixel,height:CGFloat(rows)*pixel),
                from:.zero,operation:.copy,fraction:1,respectFlipped:true,hints:nil)
            NSGraphicsContext.restoreGraphicsState()
        }
        let fx=x+padding+CGFloat(px-sx)*pixel,fy=y+padding+CGFloat(py-sy)*pixel
        selectionGreen.setStroke()
        let focus=NSBezierPath(rect:CGRect(x:fx,y:fy,width:pixel+1,height:pixel+1));focus.lineWidth=2
        focus.move(to:CGPoint(x:fx+pixel/2,y:fy-4));focus.line(to:CGPoint(x:fx+pixel/2,y:fy+pixel+4))
        focus.move(to:CGPoint(x:fx-4,y:fy+pixel/2));focus.line(to:CGPoint(x:fx+pixel+4,y:fy+pixel/2));focus.stroke()
        var red=0,green=0,blue=0
        if let one=displayed.cropping(to:CGRect(x:min(px,displayed.width-1),y:min(py,displayed.height-1),width:1,height:1)),
           let values=try? pixels(one),values.count>=3 {red=Int(values[0]);green=Int(values[1]);blue=Int(values[2])}
        let attrs:[NSAttributedString.Key:Any]=[.font:NSFont.monospacedDigitSystemFont(ofSize:13,weight:.regular),.foregroundColor:rgb(0xf4f7f5)]
        ("X \(Int(desktop.minX)+px)  Y \(Int(desktop.minY)+py)" as NSString).draw(at:CGPoint(x:x+padding,y:y+116),withAttributes:attrs)
        (String(format:"#%02X%02X%02X  RGB %d, %d, %d",red,green,blue,red,green,blue) as NSString).draw(at:CGPoint(x:x+padding,y:y+136),withAttributes:attrs)
        selectionGreen.setStroke();NSBezierPath(rect:panel.insetBy(dx:0.5,dy:0.5)).stroke()
    }

    // MARK: Scrolling capture
    func sized(_ image:CGImage,_ size:CGSize)throws->CGImage {
        let w=max(1,Int(size.width.rounded())),h=max(1,Int(size.height.rounded()))
        if image.width==w && image.height==h {return image}
        let ctx=try context(w,h);ctx.interpolationQuality = .high
        ctx.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
        guard let out=ctx.makeImage() else{throw NativeError.message("無法處理長截圖片段。")}
        return out
    }
    @objc func toggleLong(_ sender:Any?) {
        if stitched != nil{stopLong();stitched=nil;previous=nil;needsDisplay=true;return}
        // Snap to whole pixels so every scrolled frame has exactly the same size
        // as the first one; fractional selections (window snap, scaled displays)
        // otherwise differ by a pixel and look like a display change.
        guard let s=selection else{return}
        let r=s.integral.intersection(CGRect(x:0,y:0,width:displayed.width,height:displayed.height))
        guard r.width>=2,r.height>=2,let crop=displayed.cropping(to:r),let image=try? sized(crop,r.size) else{return}
        selection=r;stitched=image;previous=image;longOffset=0;selected=nil;colorTarget=nil;notice=nil
        startLong()
        needsDisplay=true
    }
    // Long capture lets the user scroll the real page: synthetic wheel events
    // and cursor warps are unreliable (virtual machines, browsers), so the frame
    // becomes see-through, mouse events pass through it while the pointer is
    // inside, and a frame is captured shortly after each burst of scrolling.
    func startLong() {
        stopLong()
        passTimer=Timer.scheduledTimer(withTimeInterval:0.05,repeats:true){[weak self] _ in self?.updatePassThrough()}
        if let m=NSEvent.addGlobalMonitorForEvents(matching:.scrollWheel,handler:{[weak self] _ in self?.wheelSeen()}) {scrollMonitors.append(m)}
    }
    func stopLong() {
        passTimer?.invalidate();passTimer=nil
        for m in scrollMonitors{NSEvent.removeMonitor(m)};scrollMonitors=[]
        overlay?.ignoresMouseEvents=false
    }
    func pointerInsideFrame()->Bool {
        guard let window=overlay,let r=selection else{return false}
        let p=convert(window.convertPoint(fromScreen:NSEvent.mouseLocation),from:nil)
        return points(r).insetBy(dx:1,dy:1).contains(p)
    }
    func updatePassThrough() {
        guard longActive else{stopLong();return}
        let inside=pointerInsideFrame()
        if overlay.ignoresMouseEvents != inside {overlay.ignoresMouseEvents=inside}
    }
    func wheelSeen() {
        guard longActive else{return}
        lastWheel=ProcessInfo.processInfo.systemUptime
        if notice != nil{notice=nil;needsDisplay=true}
        scheduleCapture()
    }
    func scheduleCapture() {
        guard !capturePending else{return}
        capturePending=true
        DispatchQueue.main.asyncAfter(deadline:.now()+0.3) {
            self.capturePending=false
            let started=ProcessInfo.processInfo.systemUptime
            self.captureFrame()
            // Keep following while the user is still scrolling.
            if self.longActive && self.lastWheel>started-0.3 {self.scheduleCapture()}
        }
    }
    func captureFrame() {
        guard let r=selection,let previous=previous,let stitched=stitched else{return}
        let path=NSTemporaryDirectory()+"captureflow-scroll-"+UUID().uuidString+".png"
        defer{try? FileManager.default.removeItem(atPath:path);needsDisplay=true}
        do {
            let global=r.offsetBy(dx:desktop.minX,dy:desktop.minY).applying(CGAffineTransform(scaleX:1/scale,y:1/scale))
            let captured=try systemCapture(global,path)
            let current=try sized(captured,CGSize(width:previous.width,height:previous.height))
            guard let offset=try locate(stitched,current,longOffset) else {
                message(t("對不齊畫面：請往回捲一點再慢慢往下捲","Could not align: scroll back a little, then scroll down slowly"));return
            }
            if offset+current.height>stitched.height {self.stitched=try appendImage(stitched,current,stitched.height-offset)}
            longOffset=offset;self.previous=current
            notice=nil
        } catch {
            message(t("對不齊畫面：請慢一點滾動，或往回捲一點再繼續","Could not align: scroll more slowly, or scroll back a little and continue"))
        }
    }

    // MARK: Results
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
        stopLong()
        try? saveJSON(["color":ink,"numberColor":numberFill,"labelColor":labelInk ?? "#ffffff","labelAutomatic":labelAutomatic,
            "outlineColor":outlineInk,"lineStyle":lineStyle,"strokeWidth":size,"fontSize":fontSize,"numberSize":numberSize,
            "number":numberValue,"radius":radius,"outline":outline],str(request,"preferencesPath"))
        overlay?.orderOut(nil);emit(value);NSApp.stop(nil)
    }
    @objc func doneAction(_ sender:Any?){commitValue();do{end(try makeResult(false))}catch{message(String(describing:error))}}
    @objc func pinAction(_ sender:Any?){commitValue();do{end(try makeResult(true))}catch{message(String(describing:error))}}
    @objc func cancelAction(_ sender:Any?){end(["cancelled":true])}
}
