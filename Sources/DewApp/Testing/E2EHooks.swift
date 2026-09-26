import AppKit
import DewCore

/// Owned by the E2E track: installs the in-app E2E runner when `--e2e` is passed.
@MainActor
enum E2EHooks {
  static func install(options: LaunchOptions, appDelegate: AppDelegate) {}
}
