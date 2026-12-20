import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    appearance = NSAppearance(named: .darkAqua)
    // Leave AppKit in charge of the title bar, including dragging, zoom,
    // full-screen transitions and the user's native traffic-light controls.
    styleMask.remove(.fullSizeContentView)
    titleVisibility = .hidden
    titlebarAppearsTransparent = false
    backgroundColor = NSColor(white: 0.09, alpha: 1)
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    // Home can greet the local user without an account or network request.
    let profile = FlutterMethodChannel(
      name: "plus2stop/desktop",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    profile.setMethodCallHandler { call, result in
      guard call.method == "givenName" else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(PersonNameComponentsFormatter().personNameComponents(from: NSFullUserName())?.givenName)
    }

    super.awakeFromNib()
  }
}
