import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var nativeChannel: NativeChannel?

  override func awakeFromNib() {
    let controller = FlutterViewController()
    contentViewController = controller
    title = "Albino"
    setContentSize(NSSize(width: 1280, height: 800))
    center()

    RegisterGeneratedPlugins(registry: controller)
    nativeChannel = NativeChannel(
      messenger: controller.engine.binaryMessenger, window: self)

    super.awakeFromNib()
  }

  override func close() {
    super.close()
    NSApp.terminate(nil)
  }

  func releaseNativeResources() {
    nativeChannel?.close()
    nativeChannel = nil
  }
}
