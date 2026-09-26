import AppKit
import DewCore
import SwiftUI

/// Entry point the shell uses to host the command system: keyboard pipeline + monitors, modals (incl. Lazy Search),
/// menus. Create one per app with the app's `CommandContext`, call `install(mainWindow:)`, put `modalLayer` above the
/// window content, and forward the engine's unconsumed keys to `handleEngineKeyEvent`.
@MainActor
final class CommandSystem {
  let env: CommandEnvironment
  let pipeline: KeyEventPipeline
  let resolver: KeyboardFocusResolver
  let monitor: KeyboardMonitor
  let imageCache: CommandImageCache
  var suggestionsClient: any SearchSuggestionsFetching

  /// - Parameters:
  ///   - userDataDirectory: settings persist to `<dir>/commands.json` (isolated per `--user-data-dir`).
  ///   - networkSuggestions: fetch Google suggestions (disabled for tests/snapshots).
  init(context: any CommandContext, userDataDirectory: URL, networkSuggestions: Bool = true) {
    let translator = SystemKeyTranslator()
    let env = CommandEnvironment(context: context,
                                 settingsPersistence: JSONFileSettingsPersistence(url: userDataDirectory.appendingPathComponent("commands.json")),
                                 keyboardLayoutID: translator.currentLayoutID)
    if let custom = try? Data(contentsOf: userDataDirectory.appendingPathComponent("KeyboardMappings/custom.json")) {
      env.shortcuts.customLayoutTables = KeyboardLayouts.parseCustom(custom)
      env.shortcuts.rebuild()
    }
    self.env = env
    self.pipeline = KeyEventPipeline(env: env, translator: translator)
    self.resolver = KeyboardFocusResolver(context: context)
    self.monitor = KeyboardMonitor(pipeline: pipeline, resolver: resolver, translator: translator)
    self.imageCache = CommandImageCache { [weak context] url in await context?.image(for: url) }
    self.suggestionsClient = networkSuggestions ? GoogleSuggestionsClient() : NoSuggestionsClient()
    env.focusSnapshotProvider = { [weak resolver] in
      resolver?.snapshot(for: NSApp.keyWindow) ?? KeyboardFocusSnapshot()
    }
  }

  /// Install the NSEvent monitors. `mainWindow` identifies the Dew window (other windows get only ⌘W/PiP).
  func install(mainWindow: NSWindow?) {
    resolver.mainWindow = mainWindow
    monitor.install()
  }

  /// Forward `BrowserHandleDelegate.browser(_:handleKeyEvent:isPreDispatch:)` here.
  func handleEngineKeyEvent(_ event: NSEvent, isPreDispatch: Bool) -> Bool {
    monitor.handleEngineKeyEvent(event, isPreDispatch: isPreDispatch)
  }

  func run(_ id: CommandID) { env.run(id) }
}
