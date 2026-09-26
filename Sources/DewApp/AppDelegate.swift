import AppKit
import SwiftUI
import DewCore

/// Owned by the UI track.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  let engine: any BrowserEngine
  let options: LaunchOptions
  private var window: NSWindow?

  init(engine: any BrowserEngine, options: LaunchOptions) {
    self.engine = engine
    self.options = options
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
    window.titlebarAppearsTransparent = true
    window.contentView = NSHostingView(rootView: Text("Dew skeleton — \(engine.versionDescription)").padding())
    window.center()
    window.makeKeyAndOrderFront(nil)
    self.window = window
  }
}
