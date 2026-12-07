import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private var bridgeActivity: NSObjectProtocol?

  override func applicationDidFinishLaunching(_ notification: Notification) {
    // 防止 macOS App Nap 在窗口处于后台时挂起桌面端 LAN HostBridge 服务
    bridgeActivity = ProcessInfo.processInfo.beginActivity(
      options: .userInitiatedAllowingIdleSystemSleep,
      reason: "Keep Antigravity LAN HostBridge responsive"
    )
    super.applicationDidFinishLaunching(notification)
  }

  override func applicationWillTerminate(_ notification: Notification) {
    if let activity = bridgeActivity {
      ProcessInfo.processInfo.endActivity(activity)
      bridgeActivity = nil
    }
    super.applicationWillTerminate(notification)
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
