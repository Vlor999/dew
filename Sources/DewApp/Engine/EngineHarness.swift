import AppKit
import DewCore

/// Owned by the Engine track: a bare AppKit window to exercise the engine without the Dew UI.
@MainActor
enum EngineHarness {
  static func run(engine: any BrowserEngine, options: LaunchOptions) {}
}
