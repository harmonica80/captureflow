import AppKit
import Foundation
import Darwin

let mode=CommandLine.arguments.dropFirst().first ?? ""
do {
    if mode=="ui-test" {
        let app=NSApplication.shared
        app.setActivationPolicy(.accessory)
        emit(try renderingTests())
    } else if mode=="self-test" {
        emit(try selfTest())
    } else {
        let request=try readRequest()
        let app=NSApplication.shared
        app.setActivationPolicy(.prohibited)
        switch mode {
        case "application-state":emit(try applicationState(request))
        case "monitors":emit(try screenInfo())
        case "snapshot":emit(try snapshot(request))
        case "diagnostics":emit(try diagnostics())
        case "startup":emit(try startup(request))
        case "select":
            let canvas=try SelectorView(request)
            let parent=getppid()
            let timer=Timer.scheduledTimer(withTimeInterval:1,repeats:true){_ in
                if kill(parent,0) != 0 {canvas.cancelAction(nil)}
            }
            canvas.show()
            withExtendedLifetime(canvas){app.run()}
            timer.invalidate()
        case "sticker":
            let sticker=try StickerController(request)
            let parent=getppid()
            let timer=Timer.scheduledTimer(withTimeInterval:1,repeats:true){_ in
                if kill(parent,0) != 0 {sticker.shutdown()}
            }
            withExtendedLifetime(sticker){app.run()}
            timer.invalidate()
        default:throw NativeError.message("未知的 Mac 原生操作。")
        }
    }
} catch {
    emit(["error":String(describing:error)])
    exit(1)
}