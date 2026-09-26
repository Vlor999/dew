import AppKit
import DewCore

/// Owned by the E2E track: installs the in-app E2E runner when `--e2e=<suite>` is passed.
///
///   --e2e=<spec>            suites to run: "selftest", "engine", "ui", "perf", "all", "engine,selftest",
///                           "engine/popup*" (glob on test names), or "list" (writes catalog.json and exits)
///   --e2e-output=<dir>      results.json, progress.json, done, pid, artifacts/ (PNGs), crash/
///   --fixtures-url=<url>    base URL of scripts/fixture-server.mjs
///   --e2e-delivery=send     inject input with NSApp.sendEvent instead of postEvent (diagnostics only)
///   --e2e-exit-timeout=<s>  hard exit deadline after the run (default 20 s)
///
/// Without `--e2e` this is a no-op (zero cost in normal launches).
@MainActor
enum E2EHooks {
  private static var runner: E2ERunner?
  private static var observers: [NSObjectProtocol] = []

  static func install(options: LaunchOptions, appDelegate: AppDelegate) {
    guard options.e2eSuite != nil else { return }
    let timeline = E2ELaunchTimeline()
    timeline.mark("hooksInstalled")
    if options.passthroughSwitches["e2e-delivery"].flatMap({ $0 }) == "send" { E2EInput.delivery = .send }
    let runner = E2ERunner(options: options, appDelegate: appDelegate, timeline: timeline)
    self.runner = runner
    let nc = NotificationCenter.default
    observers.append(nc.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { note in
      let window = note.object as? NSWindow
      MainActor.assumeIsolated {
        guard let w = window, !runner.environment.isEngineOwned(w) else { return }
        timeline.mark("firstWindowKey")
      }
    })
    observers.append(nc.addObserver(forName: NSApplication.didFinishLaunchingNotification, object: nil, queue: .main) { _ in
      MainActor.assumeIsolated {
        timeline.mark("didFinishLaunching")
        if let key = NSApp.keyWindow, !runner.environment.isEngineOwned(key) { timeline.mark("firstWindowKey") }
        // Let the shell finish its first layout pass before driving it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { MainActor.assumeIsolated { runner.start() } }
      }
    })
  }
}
