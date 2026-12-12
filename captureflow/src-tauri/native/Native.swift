import AppKit
import CoreGraphics
import Vision
import ImageIO
import UniformTypeIdentifiers
import Darwin

typealias J = [String: Any]
enum NativeError: Error, CustomStringConvertible {
    case message(String)
    var description: String { if case let .message(s) = self { return s }; return "Native error" }
}
func n(_ object: J, _ key: String, _ fallback: Double = 0) -> Double { (object[key] as? NSNumber)?.doubleValue ?? fallback }
func b(_ object: J, _ key: String) -> Bool { object[key] as? Bool ?? false }
func str(_ object: J, _ key: String, _ fallback: String = "") -> String { object[key] as? String ?? fallback }
func rect(_ value: Any?) -> CGRect {
    let v = value as? J ?? [:]
    return CGRect(x:n(v,"x"),y:n(v,"y"),width:n(v,"width"),height:n(v,"height"))
}
func box(_ r: CGRect) -> J { ["x":Int(r.minX.rounded()),"y":Int(r.minY.rounded()),"width":Int(r.width.rounded()),"height":Int(r.height.rounded())] }
func emit(_ value: J) {
    if let data = try? JSONSerialization.data(withJSONObject:value,options:[.sortedKeys]),
       let text = String(data:data,encoding:.utf8) { print(text); fflush(stdout) }
}
func readRequest() throws -> J {
    guard let line = readLine(), let data = line.data(using:.utf8),
          let object = try JSONSerialization.jsonObject(with:data) as? J else {
        throw NativeError.message("無法讀取 Mac 原生操作資料。")
    }
    return object
}
func saveJSON(_ object: J, _ path: String) throws {
    try JSONSerialization.data(withJSONObject:object,options:[.sortedKeys]).write(to:URL(fileURLWithPath:path),options:.atomic)
}
func loadJSON(_ path:String) -> J {
    guard let data=try? Data(contentsOf:URL(fileURLWithPath:path)),
          let object=try? JSONSerialization.jsonObject(with:data) as? J else {return [:]}
    return object
}
func cgImage(_ path: String) throws -> CGImage {
    guard let source=CGImageSourceCreateWithURL(URL(fileURLWithPath:path) as CFURL,nil),
          let image=CGImageSourceCreateImageAtIndex(source,0,nil) else {throw NativeError.message("無法讀取圖片：\(path)")}
    return image
}
func writePNG(_ image:CGImage,_ path:String) throws {
    guard let target=CGImageDestinationCreateWithURL(URL(fileURLWithPath:path) as CFURL,UTType.png.identifier as CFString,1,nil)
    else {throw NativeError.message("無法建立 PNG。")}
    CGImageDestinationAddImage(target,image,nil)
    guard CGImageDestinationFinalize(target) else {throw NativeError.message("PNG 寫入失敗。")}
}
func context(_ w:Int,_ h:Int) throws -> CGContext {
    guard w>0,h>0,w<=40000,h<=80000,Int64(w)*Int64(h)<=160_000_000,
          let ctx=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
              space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
    else {throw NativeError.message("影像過大或無法配置記憶體，請縮小擷取範圍。")}
    return ctx
}
func screenInfo() throws -> J {
    let screens=NSScreen.screens
    guard !screens.isEmpty else {throw NativeError.message("找不到顯示器。")}
    let scale=screens.map{$0.backingScaleFactor}.max() ?? 1
    var union=CGRect.null
    var monitors=[J]()
    for screen in screens {
        let id=(screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? CGMainDisplayID()
        let bounds=CGDisplayBounds(id)
        union=union.union(bounds)
        let points=screen.visibleFrame
        let primaryTop=CGDisplayBounds(CGMainDisplayID()).height
        let work=CGRect(x:points.minX,y:primaryTop-points.maxY,width:points.width,height:points.height)
        monitors.append(["deviceName":"CGDisplay-\(id)","bounds":box(bounds.applying(CGAffineTransform(scaleX:scale,y:scale))),
            "workArea":box(work.applying(CGAffineTransform(scaleX:scale,y:scale))),
            "dpiX":Int(72*screen.backingScaleFactor),"dpiY":Int(72*screen.backingScaleFactor),
            "scaleFactor":screen.backingScaleFactor,"isPrimary":id==CGMainDisplayID()])
    }
    return ["virtualDesktop":box(union.applying(CGAffineTransform(scaleX:scale,y:scale))),
        "logicalBounds":box(union),"monitors":monitors,"scale":scale]
}
func ensureScreenAccess() throws {
    guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
        throw NativeError.message("請到系統設定 → 隱私權與安全性 → 螢幕錄製，允許 CaptureFlow（或 captureflow-native），然後完全退出並重新開啟。")
    }
}
func systemCapture(_ area:CGRect,_ path:String) throws -> CGImage {
    let process=Process();process.executableURL=URL(fileURLWithPath:"/usr/sbin/screencapture")
    process.arguments=["-x","-t","png","-R\(Int(area.minX)),\(Int(area.minY)),\(Int(area.width)),\(Int(area.height))",path]
    let errors=Pipe();process.standardError=errors
    try process.run();process.waitUntilExit()
    let details=String(data:errors.fileHandleForReading.readDataToEndOfFile(),encoding:.utf8) ?? ""
    guard process.terminationStatus==0 else {throw NativeError.message("螢幕擷取失敗，請檢查螢幕錄製權限。\(details)")}
    return try cgImage(path)
}
func snapshot(_ request:J) throws -> J {
    try ensureScreenAccess()
    var info=try screenInfo()
    let desktop=rect(info["virtualDesktop"]),scale=n(info,"scale",1)
    let ctx=try context(Int(desktop.width),Int(desktop.height))
    ctx.setFillColor(NSColor.black.cgColor);ctx.fill(CGRect(origin:.zero,size:desktop.size))
    for monitor in info["monitors"] as? [J] ?? [] {
        let r=rect(monitor["bounds"])
        let path=NSTemporaryDirectory()+"captureflow-screen-"+UUID().uuidString+".png"
        defer{try? FileManager.default.removeItem(atPath:path)}
        let image=try systemCapture(r.applying(CGAffineTransform(scaleX:1/scale,y:1/scale)),path)
        ctx.interpolationQuality = .high
        ctx.draw(image,in:CGRect(x:r.minX-desktop.minX,y:desktop.height-(r.maxY-desktop.minY),width:r.width,height:r.height))
    }
    guard let image=ctx.makeImage() else {throw NativeError.message("無法合成桌面。")}
    let output=str(request,"imagePath")
    try writePNG(image,output)
    info["imagePath"]=output
    return info
}
func color(_ value:String) -> NSColor {
    let raw=UInt32(value.trimmingCharacters(in:CharacterSet(charactersIn:"#")),radix:16) ?? 0xff3b30
    return NSColor(srgbRed:CGFloat((raw>>16)&255)/255,green:CGFloat((raw>>8)&255)/255,blue:CGFloat(raw&255)/255,alpha:1)
}
func hex(_ color:NSColor) -> String {
    let c=color.usingColorSpace(.sRGB) ?? .white
    return String(format:"#%02x%02x%02x",Int((c.redComponent*255).rounded()),Int((c.greenComponent*255).rounded()),Int((c.blueComponent*255).rounded()))
}
let background=NSColor(srgbRed:20/255,green:38/255,blue:30/255,alpha:1)
let selectedBackground=NSColor(srgbRed:24/255,green:85/255,blue:62/255,alpha:1)
class CFButton:NSButton {
    var marked=false {didSet{needsDisplay=true}}
    override func draw(_ dirtyRect:NSRect) {
        (marked ? selectedBackground : background).setFill()
        NSBezierPath(roundedRect:bounds.insetBy(dx:1,dy:1),xRadius:4,yRadius:4).fill()
        (marked ? NSColor.white : NSColor(srgbRed:0.48,green:0.65,blue:0.55,alpha:1)).setStroke()
        NSBezierPath(roundedRect:bounds.insetBy(dx:1,dy:1),xRadius:4,yRadius:4).stroke()
        let attrs:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:12,weight:.medium),
            .foregroundColor:isEnabled ? NSColor.white : NSColor(srgbRed:0.75,green:0.81,blue:0.77,alpha:1)]
        let caption=marked ? "✓ "+title : title
        let size=caption.size(withAttributes:attrs)
        caption.draw(at:NSPoint(x:(bounds.width-size.width)/2,y:(bounds.height-size.height)/2),withAttributes:attrs)
    }
}
func button(_ title:String,_ target:AnyObject,_ action:Selector,_ width:CGFloat=65)->CFButton {
    let button=CFButton(frame:NSRect(x:0,y:0,width:width,height:28))
    button.title=title;button.target=target;button.action=action;button.setAccessibilityLabel(title)
    return button
}
func label(_ text:String)->NSTextField {
    let f=NSTextField(labelWithString:text);f.textColor = .white
    f.font = .systemFont(ofSize:12);f.backgroundColor=background;return f
}
class KeyWindow:NSWindow {
    override var canBecomeKey:Bool {true}
    override var canBecomeMain:Bool {true}
}
func pixels(_ image:CGImage) throws -> [UInt8] {
    let ctx=try context(image.width,image.height)
    ctx.draw(image,in:CGRect(x:0,y:0,width:image.width,height:image.height))
    guard let data=ctx.data else {throw NativeError.message("無法讀取像素。")}
    return Array(UnsafeBufferPointer(start:data.assumingMemoryBound(to:UInt8.self),count:image.width*image.height*4))
}
func overlap(_ previous:CGImage,_ next:CGImage) throws -> Int {
    guard previous.width==next.width,previous.height==next.height else {
        throw NativeError.message("顯示器配置已變更，請重新開始長截圖。")
    }
    let a=try pixels(previous),c=try pixels(next),w=next.width,h=next.height
    var total=0.0,count=0
    for i in stride(from:0,to:min(a.count,c.count),by:64) {total+=Double(abs(Int(a[i])-Int(c[i])));count+=1}
    if total/Double(max(1,count))<1.2 {return h}
    // Score the unscrolled position too, so a page that barely changed (a
    // clock, a hover, a caret) is not matched to a false shift on mostly white
    // pages, which duplicated content in the stitched image.
    func score(_ rows:Int)->Double {
        var difference=0.0,samples=0
        for y in stride(from:0,to:rows,by:max(1,min(8,rows/24))) {
            for x in stride(from:w/10,to:max(w/10+1,w*9/10),by:12) {
                let i=((h-rows+y)*w+x)*4,j=(y*w+x)*4
                for k in 0..<3 {difference+=Double(abs(Int(a[i+k])-Int(c[j+k])));samples+=1}
            }
        }
        return difference/Double(max(1,samples))
    }
    var bestScore=score(h),best=h
    // Coarse pass every 4 rows, then refine to the exact row: detailed images
    // only line up at the exact shift, so a 2-row miss used to fail alignment.
    for rows in stride(from:max(1,h/20),to:h,by:4) {
        let value=score(rows)
        if value<bestScore-0.5 {bestScore=value;best=rows}
    }
    if best<h {
        for rows in max(1,best-4)...min(h-1,best+4) {
            let value=score(rows)
            if value<bestScore {bestScore=value;best=rows}
        }
    }
    // Never silently append unmatched content: protect against animation,
    // fixed headers and scrolling the wrong window.
    guard bestScore<=22 else {throw NativeError.message("無法可靠對齊畫面，請縮小捲動距離或避開固定標頭。")}
    return best
}
/// Finds where the live viewport sits inside the stitched image, in rows from
/// its top, or nil when it cannot be matched reliably. The search first covers
/// both directions around `last`, so scrolling back up and down again
/// re-locates the page; when that fails (a fast scroll or a lost position) the
/// whole stitched image is searched. Positions are scored by the share of
/// clearly differing pixels, so animated ads or lazy images only cost their
/// area. Mirrors locate_frame in the Windows selector.
func locate(_ stitched:CGImage,_ current:CGImage,_ last:Int) throws -> Int? {
    guard stitched.width==current.width else {throw NativeError.message("顯示器配置已變更，請重新開始長截圖。")}
    let w=current.width,h=current.height,total=stitched.height
    guard w>=2,h>=2 else{return nil}
    // Tiny overlaps match noise, so a frame must share at least a tenth.
    let minOverlap=max(1,h/10)
    guard total>=minOverlap else{return nil}
    let a=try pixels(stitched),c=try pixels(current),columns=max(4,w/40)
    func score(_ offset:Int,_ step:Int)->Double {
        let rows=min(h,total-offset)
        var mismatched=0,difference=0,samples=0
        for y in stride(from:0,to:rows,by:step) {
            for x in stride(from:w/10,to:max(w/10+1,w*9/10),by:columns) {
                let i=((offset+y)*w+x)*4,j=(y*w+x)*4
                let r=abs(Int(a[i])-Int(c[j])),g=abs(Int(a[i+1])-Int(c[j+1])),b=abs(Int(a[i+2])-Int(c[j+2]))
                if max(r,g,b)>32 {mismatched+=1}
                difference+=r+g+b;samples+=1
            }
        }
        let n=Double(max(1,samples))
        return Double(mismatched)/n+Double(difference)/n/3000
    }
    let highest=total-minOverlap,last=min(max(0,last),highest)
    // Coarse pass with about 200 sampled rows, then a dense pass near the winner.
    let coarse=max(1,h/200)
    func search(_ low:Int,_ high:Int,_ stride_:Int)->(Double,Int) {
        var best=(Double.greatestFiniteMagnitude,low)
        for offset in stride(from:low,through:high,by:stride_) {let v=score(offset,coarse);if v<best.0{best=(v,offset)}}
        let span=coarse*2+stride_+2
        var fine=(Double.greatestFiniteMagnitude,best.1)
        for offset in max(low,best.1-span)...min(high,best.1+span) {let v=score(offset,1);if v<fine.0{fine=(v,offset)}}
        return fine
    }
    let reach=h-minOverlap
    var best=search(max(0,last-reach),min(last+reach,highest),1)
    let unmoved=score(last,1)
    if best.0>unmoved-0.01 {best=(unmoved,last)}
    if best.0>0.25 {best=search(0,highest,2)}
    return best.0<=0.25 ? best.1 : nil
}
func appendImage(_ stitched:CGImage,_ current:CGImage,_ shared:Int)throws->CGImage {
    if shared==current.height {return stitched}
    let extra=current.height-shared
    let ctx=try context(stitched.width,stitched.height+extra)
    ctx.draw(stitched,in:CGRect(x:0,y:extra,width:stitched.width,height:stitched.height))
    guard let tail=current.cropping(to:CGRect(x:0,y:shared,width:current.width,height:extra)) else {
        throw NativeError.message("無法裁切長截圖片段。")
    }
    ctx.draw(tail,in:CGRect(x:0,y:0,width:tail.width,height:tail.height))
    guard let output=ctx.makeImage() else {throw NativeError.message("無法接合長截圖。")}
    return output
}
func diagnostics()throws->J {
    let request=VNRecognizeTextRequest();request.recognitionLevel = .accurate
    let languages=try request.supportedRecognitionLanguages()
    return ["screenCapture":CGPreflightScreenCaptureAccess(),"accessibility":AXIsProcessTrusted(),
        "ocrLanguages":languages.map{["languageTag":$0,"displayName":Locale.current.localizedString(forIdentifier:$0) ?? $0]},
        "traditionalChineseOcr":languages.contains{$0.lowercased().hasPrefix("zh-hant")},
        "englishOcr":languages.contains{$0.lowercased().hasPrefix("en")}]
}
func startup(_ request:J)throws->J {
    let executable=str(request,"executable")
    guard executable.hasSuffix(".app/Contents/MacOS/captureflow"),
        FileManager.default.isExecutableFile(atPath:executable) else {
        throw NativeError.message("請先將完整 CaptureFlow.app 移到應用程式，再設定登入自啟動。")
    }
    let directory=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents",isDirectory:true)
    try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
    let destination=directory.appendingPathComponent("tw.harmonica80.captureflow.mactest.plist")
    if b(request,"enabled") {
        let plist:J=["Label":"tw.harmonica80.captureflow.mactest","ProgramArguments":[executable],
            "RunAtLoad":true,"KeepAlive":false,"LimitLoadToSessionType":"Aqua","ProcessType":"Interactive"]
        try PropertyListSerialization.data(fromPropertyList:plist,format:.xml,options:0).write(to:destination,options:.atomic)
    } else if FileManager.default.fileExists(atPath:destination.path) {
        try FileManager.default.removeItem(at:destination)
    }
    return ["enabled":b(request,"enabled")]
}
var performedChecks=0
func check(_ condition:Bool,_ message:String)throws {
    performedChecks+=1
    if !condition {throw NativeError.message("self-test: "+message)}
}
func selfTest()throws->J {
    let logical=CGRect(x:-1920,y:-400,width:5760,height:2560),scale:CGFloat=2
    let raster=logical.applying(CGAffineTransform(scaleX:scale,y:scale))
    try check(rect(box(raster))==raster,"negative desktop serialization")
    let local=CGPoint(x:100,y:180)
    let global=CGPoint(x:raster.minX+local.x,y:raster.minY+local.y)
    try check(global.x/scale == -1870 && global.y/scale == -310,"mixed DPI coordinate mapping")
    let ctx=try context(40,80);ctx.setFillColor(NSColor.red.cgColor);ctx.fill(CGRect(x:0,y:0,width:40,height:80))
    let image=ctx.makeImage()!
    try check(try overlap(image,image)==80,"unchanged scroll must not duplicate")
    let joined=try appendImage(image,image,40)
    try check(joined.width==40 && joined.height==120,"stitch dimension")
    var object:J=["type":"pen","points":[["x":0.0,"y":0.0],["x":100.0,"y":100.0]]]
    try check(!hitObject(object,CGPoint(x:10,y:80),3),"pen empty bounding area must not select")
    try check(hitObject(object,CGPoint(x:50,y:50),3),"pen actual stroke must select")
    object=["type":"arrow","x1":0.0,"y1":0.0,"x2":100.0,"y2":0.0,"cx":50.0,"cy":100.0]
    try check(hitObject(object,CGPoint(x:50,y:50),4),"curved arrow hit testing")
    let number=numberInk(nil,"#ffffff")
    try check(number == "#111111","automatic number contrast")
    return ["passed":true,"checks":performedChecks]
}
func applicationState(_ request:J)throws->J {
    let pid=Int(n(request,"processId"))
    let raw=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [J] ?? []
    let windows=raw.filter{($0[kCGWindowOwnerPID as String] as? Int)==pid}.compactMap{item->J? in
        guard let dictionary=item[kCGWindowBounds as String] as? NSDictionary,
              let bounds=CGRect(dictionaryRepresentation:dictionary) else{return nil}
        return ["bounds":box(bounds),"layer":item[kCGWindowLayer as String] ?? 0]
    }
    guard windows.contains(where:{rect($0["bounds"]).width>=800 && rect($0["bounds"]).height>=500}) else {
        throw NativeError.message("Mac 主程式未顯示預期的主要視窗。")
    }
    return ["passed":true,"processId":pid,"windows":windows]
}
