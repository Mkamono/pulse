import AppKit

@MainActor enum WindowSize {
    private static var previous: NSRect?

    static func toggleFill() {
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain }), let screen = window.screen else { return }
        if window.styleMask.contains(.fullScreen) {
            window.toggleFullScreen(nil)
            return
        }
        let target = screen.visibleFrame
        let frame = window.frame
        let filled = abs(target.width-frame.width)<3 && abs(target.height-frame.height)<3
        if filled {
            let fallback = NSRect(x:target.midX-565,y:target.midY-370,width:1130,height:740)
            var restore = previous ?? fallback
            restore.size.width = min(restore.width,target.width)
            restore.size.height = min(restore.height,target.height)
            restore.origin.x = min(max(restore.minX,target.minX),target.maxX-restore.width)
            restore.origin.y = min(max(restore.minY,target.minY),target.maxY-restore.height)
            window.setFrame(restore,display:true)
            previous = nil
        } else {
            previous = frame
            window.setFrame(target,display:true)
        }
    }
}
