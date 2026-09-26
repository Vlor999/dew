import AppKit
import DewCore
import DewEngine

/// Owned by the Engine track: builds the BrowserEngine for this launch.
@MainActor
enum EngineWiring {
  static func makeEngine(_ options: LaunchOptions) -> any BrowserEngine {
    if options.mockEngine { return MockBrowserEngine() }
    let engineOptions = EngineOptions(
      userDataDirectory: options.resolvedUserDataDirectory.appendingPathComponent("Chromium", isDirectory: true),
      useMockKeychain: options.useMockKeychain,
      inProcessGPU: options.inProcessGPU,
      remoteDebuggingPort: options.remoteDebuggingPort,
      unpackedExtensions: options.unpackedExtensions,
      extraSwitches: options.passthroughSwitches)
    return DewEngineBootstrap.start(options: engineOptions) ?? MockBrowserEngine()
  }
}
