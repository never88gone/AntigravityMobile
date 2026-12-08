import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    self.minSize = NSSize(width: 960, height: 640)
    self.isRestorable = false
    self.titlebarAppearsTransparent = true

    RegisterGeneratedPlugins(registry: flutterViewController)
    super.awakeFromNib()

    let screenFrame = NSScreen.main?.visibleFrame
      ?? NSScreen.screens.first?.visibleFrame
      ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    let targetWidth = min(1380.0, max(1160.0, screenFrame.width - 80.0))
    let targetHeight = min(880.0, max(720.0, screenFrame.height - 60.0))
    let originX = screenFrame.origin.x + (screenFrame.width - targetWidth) / 2.0
    let originY = screenFrame.origin.y + (screenFrame.height - targetHeight) / 2.0
    self.setFrame(
      NSRect(x: originX, y: originY, width: targetWidth, height: targetHeight),
      display: true
    )
  }
}
