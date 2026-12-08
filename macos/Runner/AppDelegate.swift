import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private var bridgeActivity: NSObjectProtocol?
  private var accessedBookmarkUrls: [URL] = []
  private let bookmarkPrefKey = "thl_macos_security_bookmarks_v1"

  override func applicationDidFinishLaunching(_ notification: Notification) {
    // 防止 macOS App Nap 在窗口处于后台时挂起桌面端 LAN HostBridge 服务
    bridgeActivity = ProcessInfo.processInfo.beginActivity(
      options: .userInitiatedAllowingIdleSystemSleep,
      reason: "Keep Antigravity LAN HostBridge responsive"
    )
    restoreSecurityScopedBookmarks()
    registerBookmarkChannel()
    super.applicationDidFinishLaunching(notification)
  }

  override func applicationWillTerminate(_ notification: Notification) {
    for url in accessedBookmarkUrls {
      url.stopAccessingSecurityScopedResource()
    }
    accessedBookmarkUrls.removeAll()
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
    return false
  }

  private func registerBookmarkChannel() {
    guard let controller = mainFlutterWindow?.contentViewController as? FlutterViewController else {
      return
    }
    let channel = FlutterMethodChannel(
      name: "com.never88gone.antigravitymobile/sandbox_bookmark",
      binaryMessenger: controller.engine.binaryMessenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      switch call.method {
      case "isSandboxed":
        let env = ProcessInfo.processInfo.environment
        result(env["APP_SANDBOX_CONTAINER_ID"] != nil)
      case "pickAndBookmark":
        let args = call.arguments as? [String: Any] ?? [:]
        self.handlePickAndBookmark(args: args, result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func handlePickAndBookmark(args: [String: Any], result: @escaping FlutterResult) {
    let canChooseDirs = args["canChooseDirectories"] as? Bool ?? true
    let canChooseFiles = args["canChooseFiles"] as? Bool ?? false
    let initialDir = args["initialDirectory"] as? String ?? ""
    let title = args["title"] as? String ?? "选择目录或文件"

    let panel = NSOpenPanel()
    panel.canChooseDirectories = canChooseDirs
    panel.canChooseFiles = canChooseFiles
    panel.allowsMultipleSelection = false
    panel.showsHiddenFiles = true
    panel.message = title
    panel.prompt = "选择并授权"
    if !initialDir.isEmpty {
      panel.directoryURL = URL(fileURLWithPath: initialDir)
    }

    let handler: (NSApplication.ModalResponse) -> Void = { [weak self] response in
      guard response == .OK, let url = panel.url else {
        result(nil)
        return
      }
      self?.saveSecurityScopedBookmark(for: url)
      result(url.path)
    }

    if let window = mainFlutterWindow {
      panel.beginSheetModal(for: window, completionHandler: handler)
    } else {
      handler(panel.runModal())
    }
  }

  private func saveSecurityScopedBookmark(for url: URL) {
    _ = url.startAccessingSecurityScopedResource()
    accessedBookmarkUrls.append(url)
    guard let data = try? url.bookmarkData(
      options: .withSecurityScope,
      includingResourceValuesForKeys: nil,
      relativeTo: nil
    ) else {
      return
    }
    var list = UserDefaults.standard.array(forKey: bookmarkPrefKey) as? [Data] ?? []
    list.append(data)
    if list.count > 20 {
      list.removeFirst(list.count - 20)
    }
    UserDefaults.standard.set(list, forKey: bookmarkPrefKey)
  }

  private func restoreSecurityScopedBookmarks() {
    let list = UserDefaults.standard.array(forKey: bookmarkPrefKey) as? [Data] ?? []
    var refreshed: [Data] = []
    for raw in list {
      var isStale = false
      if let url = try? URL(
        resolvingBookmarkData: raw,
        options: .withSecurityScope,
        relativeTo: nil,
        bookmarkDataIsStale: &isStale
      ) {
        if url.startAccessingSecurityScopedResource() {
          accessedBookmarkUrls.append(url)
        }
        if isStale, let updated = try? url.bookmarkData(
          options: .withSecurityScope,
          includingResourceValuesForKeys: nil,
          relativeTo: nil
        ) {
          refreshed.append(updated)
        } else {
          refreshed.append(raw)
        }
      }
    }
    if refreshed.count != list.count {
      UserDefaults.standard.set(refreshed, forKey: bookmarkPrefKey)
    }
  }
}
