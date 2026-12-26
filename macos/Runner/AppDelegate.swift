import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  // The control window and overlays must not keep the app running, so
  // MainFlutterWindow ends it instead.
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  override func applicationWillTerminate(_ notification: Notification) {
    (mainFlutterWindow as? MainFlutterWindow)?.releaseNativeResources()
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
