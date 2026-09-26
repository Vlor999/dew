import AppKit
import DewCore
import SwiftUI

/// Owned by the UI track. Builds `AppState` with the engine it is given (CEF or mock), restores the session,
/// owns the single main window, the menu bar and default-browser URL handling.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  let engine: any BrowserEngine
  let options: LaunchOptions
  private(set) var appState: AppState?
  private(set) var mainWindowController: MainWindowController?
  private var pendingURLs: [URL] = []
  private var lastQuitRequest: Date?

  init(engine: any BrowserEngine, options: LaunchOptions) {
    self.engine = engine
    self.options = options
  }

  func applicationWillFinishLaunching(_ notification: Notification) {
    NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(handleGetURL(_:withReply:)),
                                                 forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    _ = DewFont.registerBundledFonts()
    NSApp.mainMenu = MainMenuBuilder.build(target: self)
    do {
      let defaults = options.userDataDirectory.flatMap { UserDefaults(suiteName: "com.dewbrowser.macos.profile.\(abs($0.path.hashValue))") } ?? .standard
      let app = try AppState(engine: engine, userDataDirectory: options.resolvedUserDataDirectory, defaults: defaults)
      appState = app
      app.start()
      let controller = MainWindowController(app: app)
      mainWindowController = controller
      app.dragController.window = controller.window
      if let window = controller.window { app.edgeReveal.install(on: window) }
      app.commandHold.install()
      controller.showAndRestoreFullScreen()
      NSApp.activate()
      if let window = controller.window { UIScenarios.run(app: app, window: window, options: options) }
      if let path = options.passthroughSwitches["ui-import-legacy"].flatMap({ $0 }) {
        LegacyImportFlow.run(app: app, storeURL: URL(fileURLWithPath: path))
      }
      for url in pendingURLs { open(url) }
      pendingURLs = []
    } catch {
      let alert = NSAlert()
      alert.messageText = "Dew couldn't open its database"
      alert.informativeText = String(describing: error)
      alert.runModal()
      NSApp.terminate(nil)
    }
  }

  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    guard let app = appState, app.defaults.object(forKey: "blockAccidentalQuitProtection") as? Bool ?? true else { return .terminateNow }
    // Hold or double-tap ⌘Q: the first request shows "Quitting Dew?", a second within 1 s quits.
    if let last = lastQuitRequest, Date().timeIntervalSince(last) < 1.0 { return .terminateNow }
    guard NSApp.currentEvent?.type == .keyDown else { return .terminateNow }
    lastQuitRequest = Date()
    app.modals.present(.confirmation(ConfirmationRequest(title: "Quitting Dew?", message: "Hold or double tap ⌘Q to quit the app.",
                                                         icon: "👋", buttons: [])))
    Task { @MainActor [weak app] in
      do { try await Task.sleep(for: .seconds(1)) } catch { return }
      app?.modals.remove(id: "confirm.Quitting Dew?")
    }
    return .terminateCancel
  }

  func applicationWillTerminate(_ notification: Notification) {
    appState?.shutdown()
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    mainWindowController?.window?.makeKeyAndOrderFront(nil)
    return true
  }

  // MARK: Default browser / external URLs

  func application(_ application: NSApplication, open urls: [URL]) {
    for url in urls { open(url) }
  }

  @objc private func handleGetURL(_ event: NSAppleEventDescriptor, withReply reply: NSAppleEventDescriptor) {
    guard let string = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue, let url = URL(string: string) else { return }
    open(url)
  }

  /// External link (Dew as default browser): the site's page preference picks the workspace
  /// ("Shared with me" by default); with pop-outs on (default) the page opens in a mini-window, otherwise it is shown
  /// in the main window.
  func open(_ url: URL) {
    guard let app = appState else { pendingURLs.append(url); return }
    let plan = OpenInWorkspaceUseCase.plan(for: url, in: app.library)
    let target = plan.targetWorkspace ?? app.actions.ensureSharedWithMe()
    guard let tab = app.actions.createTab(in: target, url: url, switchToTab: false, createLastTab: true) else { return }
    if plan.closePopOut {
      app.actions.goToTab(tab)
      mainWindowController?.window?.makeKeyAndOrderFront(nil)
    } else {
      app.effects.openMiniWindows(for: [tab])
    }
    NSApp.activate()
  }

  // MARK: Menu actions (first-responder chain fallbacks)

  @objc func newPage(_ sender: Any?) { appState?.newPage() }
  @objc func newWorkspace(_ sender: Any?) { appState?.actions.createWorkspace(title: "", icon: "", editTitle: true) }
  @objc func closePage(_ sender: Any?) {
    guard let app = appState, let tab = app.focusedTab else { return }
    app.actions.removeTab(tab)
  }
  @objc func undo(_ sender: Any?) { appState?.undo() }
  @objc func reloadPage(_ sender: Any?) {
    guard let app = appState, let tab = app.focusedTab else { return }
    app.runtime.reload(tab)
  }
  @objc func toggleSidebar(_ sender: Any?) {
    guard let app = appState else { return }
    withAnimation(.fastSnap) { app.layout.toggleLeftPanel(focusMode: app.focus.focusMode) }
  }
  @objc func toggleSplitScreen(_ sender: Any?) {
    guard let app = appState else { return }
    withAnimation(.fastSnap) {
      if !app.rightPanel.showing, app.currentWorkspace?.secondaryTab != nil { app.rightPanel.sideViewType = .sideWebView }
      app.rightPanel.showing.toggle()
    }
    app.refreshDisplayedTabs()
  }
  @objc func findInPage(_ sender: Any?) {
    guard let tab = appState?.focusedTab else { return }
    if let s = NSPasteboard(name: .find).string(forType: .string), tab.liveState.findQuery.isEmpty { tab.liveState.findQuery = s }
    tab.liveState.isFinding = true
  }
  @objc func findNext(_ sender: Any?) { find(forward: true) }
  @objc func findPrevious(_ sender: Any?) { find(forward: false) }
  private func find(forward: Bool) {
    guard let app = appState, let tab = app.focusedTab, !tab.liveState.findQuery.isEmpty else { return }
    tab.liveState.isFinding = true
    app.runtime.browser(for: tab)?.find(tab.liveState.findQuery, forward: forward, matchCase: false, findNext: true)
  }
  @objc func toggleFullScreenWindow(_ sender: Any?) { mainWindowController?.window?.toggleFullScreen(nil) }
  @objc func showDownloads(_ sender: Any?) {
    guard let app = appState else { return }
    app.rightPanel.sideViewType = .downloadManager
    app.rightPanel.showing = true
  }
  @objc func importFromSigmaOS(_ sender: Any?) {
    guard let app = appState else { return }
    LegacyImportFlow.run(app: app)
  }
  @objc func showExtensions(_ sender: Any?) {
    guard let app = appState else { return }
    app.rightPanel.sideViewType = .extensions
    app.rightPanel.showing = true
  }
}

/// Menu bar: App (About, Preferences, Hide, Quit), File (New Page ⌘T, New Workspace ⌘N,
/// Close Page ⌘W), standard Edit (so copy/paste work in pages and fields) with Paste and Match Style and Find,
/// View (sidebar, split screen, full screen), Window, Help.
@MainActor
enum MainMenuBuilder {
  static func build(target: AppDelegate) -> NSMenu {
    let main = NSMenu()

    let appItem = NSMenuItem()
    let appMenu = NSMenu(title: "Dew")
    appMenu.addItem(withTitle: "About Dew", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
    appMenu.addItem(.separator())
    appMenu.addItem(withTitle: "Preferences…", action: nil, keyEquivalent: ",")
    appMenu.addItem(.separator())
    appMenu.addItem(withTitle: "Hide Dew", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    let hideOthers = appMenu.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
    hideOthers.keyEquivalentModifierMask = [.command, .option]
    appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
    appMenu.addItem(.separator())
    appMenu.addItem(withTitle: "Quit Dew", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    appItem.submenu = appMenu
    main.addItem(appItem)

    let fileItem = NSMenuItem()
    let file = NSMenu(title: "File")
    item(file, "New Page", #selector(AppDelegate.newPage(_:)), "t", target: target)
    item(file, "New Workspace", #selector(AppDelegate.newWorkspace(_:)), "n", target: target)
    file.addItem(.separator())
    item(file, "Close Page", #selector(AppDelegate.closePage(_:)), "w", target: target)
    file.addItem(.separator())
    item(file, "Import from SigmaOS…", #selector(AppDelegate.importFromSigmaOS(_:)), "", target: target)
    fileItem.submenu = file
    main.addItem(fileItem)

    let editItem = NSMenuItem()
    let edit = NSMenu(title: "Edit")
    edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
    let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
    redo.keyEquivalentModifierMask = [.command, .shift]
    edit.addItem(.separator())
    edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    let pasteMatch = edit.addItem(withTitle: "Paste and Match Style", action: #selector(NSTextView.pasteAsPlainText(_:)), keyEquivalent: "v")
    pasteMatch.keyEquivalentModifierMask = [.command, .option, .shift]
    let pastePlain = edit.addItem(withTitle: "Paste without formatting", action: #selector(NSTextView.pasteAsPlainText(_:)), keyEquivalent: "v")
    pastePlain.keyEquivalentModifierMask = [.command, .shift]
    edit.addItem(withTitle: "Delete", action: #selector(NSText.delete(_:)), keyEquivalent: "")
    edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    edit.addItem(.separator())
    let findItem = NSMenuItem(title: "Find", action: nil, keyEquivalent: "")
    let find = NSMenu(title: "Find")
    item(find, "Find…", #selector(AppDelegate.findInPage(_:)), "f", target: target)
    item(find, "Find Next", #selector(AppDelegate.findNext(_:)), "g", target: target)
    let prev = item(find, "Find Previous", #selector(AppDelegate.findPrevious(_:)), "g", target: target)
    prev.keyEquivalentModifierMask = [.command, .shift]
    findItem.submenu = find
    edit.addItem(findItem)
    editItem.submenu = edit
    main.addItem(editItem)

    let viewItem = NSMenuItem()
    let view = NSMenu(title: "View")
    item(view, "Toggle Sidebar", #selector(AppDelegate.toggleSidebar(_:)), "", target: target)
    item(view, "Toggle Split Screen", #selector(AppDelegate.toggleSplitScreen(_:)), "", target: target)
    item(view, "Reload Page", #selector(AppDelegate.reloadPage(_:)), "r", target: target)
    view.addItem(.separator())
    item(view, "Downloads", #selector(AppDelegate.showDownloads(_:)), "", target: target)
    item(view, "Extensions", #selector(AppDelegate.showExtensions(_:)), "", target: target)
    view.addItem(.separator())
    let fs = item(view, "Enter Full Screen", #selector(AppDelegate.toggleFullScreenWindow(_:)), "f", target: target)
    fs.keyEquivalentModifierMask = [.command, .control]
    viewItem.submenu = view
    main.addItem(viewItem)

    let windowItem = NSMenuItem()
    let window = NSMenu(title: "Window")
    window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
    window.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
    windowItem.submenu = window
    main.addItem(windowItem)
    NSApp.windowsMenu = window

    let helpItem = NSMenuItem()
    let help = NSMenu(title: "Help")
    helpItem.submenu = help
    main.addItem(helpItem)
    NSApp.helpMenu = help
    return main
  }

  @discardableResult
  private static func item(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String, target: AnyObject) -> NSMenuItem {
    let i = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
    i.target = target
    return i
  }
}
