import AppKit
import DewCore

/// Options for starting the Chromium engine.
public struct EngineOptions: Sendable {
  /// Root for Chromium profiles (shared profile + isolated workspace profiles).
  public var userDataDirectory: URL
  /// Use the mock keychain for cookie encryption (dev/test builds; avoids blocking Keychain prompts).
  public var useMockKeychain: Bool
  /// Run the GPU thread in-process (E2E only: lets window captures include web content).
  public var inProcessGPU: Bool
  /// Expose CDP on 127.0.0.1:port (tests only).
  public var remoteDebuggingPort: Int?
  /// Unpacked extensions to load at startup (tests / bundled extensions).
  public var unpackedExtensions: [URL]
  /// Extra Chromium switches (name → optional value).
  public var extraSwitches: [String: String?]
  public init(userDataDirectory: URL, useMockKeychain: Bool = false, inProcessGPU: Bool = false, remoteDebuggingPort: Int? = nil, unpackedExtensions: [URL] = [], extraSwitches: [String: String?] = [:]) {
    self.userDataDirectory = userDataDirectory
    self.useMockKeychain = useMockKeychain
    self.inProcessGPU = inProcessGPU
    self.remoteDebuggingPort = remoteDebuggingPort
    self.unpackedExtensions = unpackedExtensions
    self.extraSwitches = extraSwitches
  }
}

public enum DewEngineBootstrap {
  /// Initializes Chromium. Call from `main` after `DewApplication.shared` exists and before `NSApp.run()`.
  /// Returns nil if the engine could not start (the app should fall back / exit).
  @MainActor public static func start(options: EngineOptions) -> (any BrowserEngine)? {
    // Implemented by the engine track.
    return nil
  }
}
