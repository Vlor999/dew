import AppKit
import DewCore

/// Interim `E2EShellDriving` implementation over the UI track's AppState (main @ 2716dd4), so the UI suites run
/// before the UI track registers its own hook. Registered by the runner only when `E2EDrivers.shell` is nil.
/// It only READS model state/geometry and calls the same BrowserActions the commands use; all interactions in the
/// suites are still real posted NSEvents. If the UI track provides its own driver, this adapter is unused.
@MainActor
final class E2EShellAdapter: E2EShellDriving {
  private weak var delegate: AppDelegate?
  init(appDelegate: AppDelegate) { delegate = appDelegate }

  private var app: AppState? { delegate?.appState }
  private var library: BrowserLibrary? { app?.library }

  var e2eMainWindow: NSWindow? { delegate?.mainWindowController?.window }

  func e2eWaitUntilReady() async {
    for _ in 0..<200 {
      if app != nil, let w = e2eMainWindow, w.isVisible, app?.dragController.tabList?.table != nil { return }
      try? await Task.sleep(nanoseconds: 25_000_000)
    }
  }

  // MARK: Snapshots

  private func snapshot(_ t: BrowserTab) -> E2ETabSnapshot {
    E2ETabSnapshot(id: t.id.uuidString, title: t.overriddenTitle ?? t.title ?? "", url: t.url, parentID: t.parent?.id.uuidString,
                   area: t.displayInSideView ? .side : .main, isLocked: t.locked,
                   isLoading: t.liveState.isLoading)
  }

  func e2eWorkspaces() -> [E2EWorkspaceSnapshot] {
    (library?.workspaces ?? []).map { ws in
      E2EWorkspaceSnapshot(id: ws.id.uuidString, title: ws.title ?? "", isSpecial: ws.isSpecial,
                           tabs: ws.tabs.filter { !$0.liveState.pendingDeletion }.map(snapshot),
                           primaryTabID: ws.primaryTab?.id.uuidString, secondaryTabID: ws.secondaryTab?.id.uuidString)
    }
  }

  func e2eCurrentWorkspaceID() -> String? { library?.currentWorkspace?.id.uuidString }
  func e2eActiveTabID() -> String? { library?.currentWorkspace?.primaryTab?.id.uuidString }

  private func workspace(_ id: String?) -> Workspace? {
    guard let id else { return library?.currentWorkspace }
    return UUID(uuidString: id).flatMap { library?.workspace(withID: $0) }
  }
  private func tab(_ id: String) -> BrowserTab? { UUID(uuidString: id).flatMap { library?.tab(withID: $0) } }

  // MARK: Actions (same use cases as the commands)

  func e2eCreateWorkspace(title: String) async -> String {
    guard let app else { return "" }
    return app.actions.createWorkspace(title: title, icon: "star", goTo: false).id.uuidString
  }

  func e2eSelectWorkspace(id: String) async {
    guard let app, let ws = workspace(id) else { return }
    app.actions.goToWorkspace(ws)
    await settle()
  }

  func e2eCreateTab(url: URL, workspaceID: String?, parentID: String?, select: Bool) async -> String {
    guard let app else { return "" }
    let parent = parentID.flatMap(tab)
    let t = app.actions.createTab(in: workspace(workspaceID), url: url, switchToTab: select, parent: parent, createLastTab: parent == nil)
    await settle()
    return t?.id.uuidString ?? ""
  }

  func e2eSelectTab(id: String) async {
    guard let app, let t = tab(id) else { return }
    app.actions.goToTab(t)
    await settle(0.15)   // displayed-tab debounce is 0.1 s
  }

  func e2eCloseTab(id: String) async {
    guard let app, let t = tab(id) else { return }
    app.actions.removeTab(t)
    await settle()
  }

  func e2eUndo() async {
    app?.undo()
    await settle()
  }

  func e2eBrowser(tabID: String) -> (any BrowserHandle)? {
    if tabID.hasPrefix("popup:"), let raw = Int(tabID.dropFirst(6)), let app {
      for m in app.modals.stack { if case .popup(let b, _) = m, b.id.rawValue == raw { return b } }
      return nil
    }
    guard let app, let t = tab(tabID) else { return nil }
    return app.runtime.browser(for: t)
  }

  // MARK: Geometry

  func e2eSidebarRowFrame(tabID: String) -> NSRect? {
    guard let list = app?.dragController.tabList, let table = list.table else { return nil }
    for i in 0..<table.numberOfRows {
      if case .tab(let t, _) = list.row(at: i)?.kind, t.id.uuidString == tabID {
        let r = table.rect(ofRow: i)
        guard table.visibleRect.intersects(r) else { return nil }
        return table.convert(r.intersection(table.visibleRect), to: nil)
      }
    }
    return nil
  }

  func e2eWorkspaceTileFrame(workspaceID: String) -> NSRect? {
    guard let app, let id = UUID(uuidString: workspaceID), let f = app.sidebar.dropFrames.workspaces[id],
          let content = e2eMainWindow?.contentView else { return nil }
    // Registered in window top-left coordinates (SwiftUI .global) → AppKit window coordinates.
    let flipped = NSRect(x: f.minX, y: content.bounds.height - f.maxY, width: f.width, height: f.height)
    return content.convert(flipped, to: nil)
  }

  func e2eSidebarScrollView() -> NSScrollView? { app?.dragController.tabList?.table?.enclosingScrollView }

  func e2eRevealTab(id: String) async {
    guard let list = app?.dragController.tabList, let table = list.table else { return }
    for i in 0..<table.numberOfRows {
      if case .tab(let t, _) = list.row(at: i)?.kind, t.id.uuidString == id {
        table.scrollRowToVisible(i)
        break
      }
    }
    await settle(0.05)
  }

  func e2eDragProjection() -> E2EDragProjection? {
    guard let d = app?.sidebar.tabDrag else { return nil }
    var target: String?
    if case .workspace(let id) = d.hoveredTarget { target = id.uuidString }
    return E2EDragProjection(draggedTabIDs: d.selectedTabs.map { $0.id.uuidString }, anchorTabID: d.draggedPosition?.tab.id.uuidString,
                             above: d.draggedPosition?.above ?? false, indent: d.draggedIsSubTab, targetWorkspaceID: target,
                             outsideWindow: d.isOutsideWindow)
  }

  func e2ePresentedPopupTabID() -> String? {
    guard let app else { return nil }
    for m in app.modals.stack.reversed() { if case .popup(let b, _) = m { return "popup:\(b.id.rawValue)" } }
    return nil
  }

  func e2eMiniWindow(tabID: String) -> NSWindow? {
    NSApp.windows.first { ($0.windowController as? MiniWindowController)?.tab?.id.uuidString == tabID && $0.isVisible }
  }

  func e2eFlushPersistence() async {
    app?.session.flushSynchronously()
  }

  /// Last hook-driven drag trace (projection after each event) for diagnostics.
  private(set) var lastDragTrace: [String] = []

  /// Same sequence as DragController.simulateDrag (beginTabDrag → handleDragged… → handleMouseUp) with the
  /// projection recorded after every event; path in window coordinates, densified to ~8 pt steps.
  func e2eSimulateDrag(tabID: String, path: [NSPoint]) async -> Bool {
    guard let app, let t = tab(tabID), let window = e2eMainWindow else { return false }
    let dc = app.dragController!
    var points: [NSPoint] = []
    for (a, b) in zip(path, path.dropFirst()) {
      let n = max(1, Int(hypot(b.x - a.x, b.y - a.y) / 8))
      for i in 0..<n { points.append(NSPoint(x: a.x + (b.x - a.x) * CGFloat(i) / CGFloat(n), y: a.y + (b.y - a.y) * CGFloat(i) / CGFloat(n))) }
    }
    if let last = path.last { points.append(last) }
    func event(_ type: NSEvent.EventType, _ p: NSPoint) -> NSEvent? {
      NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                         windowNumber: window.windowNumber, context: nil, eventNumber: Int.random(in: 1...Int(Int32.max)),
                         clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)
    }
    lastDragTrace = []
    dc.beginTabDrag(t)
    guard app.sidebar.tabDrag != nil else { lastDragTrace.append("beginTabDrag refused"); return false }
    for p in points {
      if let e = event(.leftMouseDragged, p) { dc.handleDragged(e) }
      if let s = app.sidebar.tabDrag {
        let anchor = s.draggedPosition.map { "\($0.above ? "above" : "below") \($0.tab.url?.query ?? "?")" } ?? "nil"
        let entry = "(\(Int(p.x)),\(Int(p.y))) → \(anchor) sub=\(s.draggedIsSubTab.map { "\($0)" } ?? "nil") target=\(s.hoveredTarget.map { "\($0)" } ?? "nil") out=\(s.isOutsideWindow)"
        if lastDragTrace.last?.hasSuffix(entry.split(separator: "→").last.map(String.init) ?? "") != true { lastDragTrace.append(entry) }
      }
    }
    if let up = event(.leftMouseUp, points.last ?? .zero) { dc.handleMouseUp(up) }
    await settle(0.15)
    return true
  }

  private func settle(_ s: TimeInterval = 0.05) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
}
