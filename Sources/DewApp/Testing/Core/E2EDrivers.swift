import AppKit
import DewCore

// MARK: - Hooks the app implements for UI-level E2E
//
// The UI-level suites drive the REAL app with synthetic NSEvents; these hooks only expose model snapshots and
// geometry so tests know where to click and what to assert. Register once at launch (cheap, no behaviour change):
//
//   E2EDrivers.shell = appState          // UI track  (AppState conforms to E2EShellDriving)
//   E2EDrivers.commands = commandCenter  // Command-bar track (conforms to E2ECommandDriving)
//   E2EDrivers.engineIntrospection = engine  // Engine track (optional; exact ghost-window identification)
//
// Until a hook is registered, tests that need it report `skipped` with the missing hook named.

/// Snapshot of one tab (model order = the workspace's ordered tab array).
struct E2ETabSnapshot: Sendable, Equatable, Codable {
  enum Area: String, Sendable, Codable { case main, side }
  var id: String
  var title: String
  var url: URL?
  var parentID: String?
  var area: Area
  var isLocked: Bool = false
  var isLoading: Bool = false
}

struct E2EWorkspaceSnapshot: Sendable, Equatable, Codable {
  var id: String
  var title: String
  var isSpecial: Bool = false
  /// Every non-deleted tab in model order.
  var tabs: [E2ETabSnapshot]
  var primaryTabID: String?
  var secondaryTabID: String?
}

/// Projection shown during a sidebar drag: where the dragged tab(s) would land.
struct E2EDragProjection: Sendable, Equatable {
  var draggedTabIDs: [String]
  var anchorTabID: String?
  var above: Bool
  var indent: Bool?
  var targetWorkspaceID: String?
  var outsideWindow: Bool
}

struct E2ECommandBarRow: Sendable, Equatable {
  var id: String
  var title: String
  var subtitle: String?
  /// Section / kind ("goTo", "search", "command", "history", "tab", …).
  var kind: String
}

/// UI track: shell, sidebar, tabs, workspaces, mini-windows, persistence.
@MainActor protocol E2EShellDriving: AnyObject {
  var e2eMainWindow: NSWindow? { get }
  /// Returns once restored state is loaded and the UI is interactive.
  func e2eWaitUntilReady() async
  func e2eWorkspaces() -> [E2EWorkspaceSnapshot]
  func e2eCurrentWorkspaceID() -> String?
  /// Currently displayed (primary) tab.
  func e2eActiveTabID() -> String?
  func e2eCreateWorkspace(title: String) async -> String
  func e2eSelectWorkspace(id: String) async
  /// Creates a tab through the same use case as ⌘T/command bar. `parentID` makes it a sub-page.
  func e2eCreateTab(url: URL, workspaceID: String?, parentID: String?, select: Bool) async -> String
  func e2eSelectTab(id: String) async
  /// "Mark as done" (close) through the normal command path.
  func e2eCloseTab(id: String) async
  /// Undo the last undoable action (⌘Z / toast Undo).
  func e2eUndo() async
  /// Live engine browser for a tab (nil if not created / suspended).
  func e2eBrowser(tabID: String) -> (any BrowserHandle)?
  /// Sidebar row frame in `e2eMainWindow` coordinates (nil when not laid out / scrolled away).
  func e2eSidebarRowFrame(tabID: String) -> NSRect?
  /// Workspace tile/icon frame in window coordinates (drop target for cross-workspace drags).
  func e2eWorkspaceTileFrame(workspaceID: String) -> NSRect?
  func e2eSidebarScrollView() -> NSScrollView?
  /// Scrolls the sidebar so the row is visible.
  func e2eRevealTab(id: String) async
  /// Current drag projection while a sidebar drag is in flight (nil otherwise).
  func e2eDragProjection() -> E2EDragProjection?
  /// Tab currently presented as a modal popup (window.open with features), if any.
  func e2ePresentedPopupTabID() -> String?
  /// Mini-window (pop-out page) hosting the tab, if popped out.
  func e2eMiniWindow(tabID: String) -> NSWindow?
  /// Writes pending state to disk (called before a relaunch phase ends).
  func e2eFlushPersistence() async
  /// Optional: drive the drag engine directly (bypasses the row's drag-start gesture and the event queue) through
  /// the UI track's own hook. Path in window coordinates. Returns false when unsupported.
  func e2eSimulateDrag(tabID: String, path: [NSPoint]) async -> Bool
}

extension E2EShellDriving {
  func e2eSimulateDrag(tabID: String, path: [NSPoint]) async -> Bool { false }
}

/// Command bar, shortcuts and modals.
@MainActor protocol E2ECommandDriving: AnyObject {
  var e2eIsCommandBarOpen: Bool { get }
  var e2eCommandBarText: String { get }
  /// Increments whenever the visible result list changes (keystroke → results latency).
  var e2eCommandBarResultsVersion: Int { get }
  func e2eCommandBarResults() -> [E2ECommandBarRow]
  var e2eIsInsertMode: Bool { get }
  /// Identifier of the presented modal ("lazySearch", "popup", "jsDialog", …) or nil.
  var e2ePresentedModalID: String? { get }
  /// Last command executed through the shortcut pipeline / command bar (command id, e.g. "nextTab").
  var e2eLastExecutedCommandID: String? { get }
  /// Seeds N synthetic history rows (for command-bar latency stress).
  func e2eSeedHistory(count: Int) async
}

/// Engine track (optional): exact answers instead of class-name heuristics.
@MainActor protocol E2EEngineIntrospecting: AnyObject {
  func isEngineOwnedWindow(_ window: NSWindow) -> Bool
  /// Number of hidden "ghost" host windows currently alive.
  var ghostWindowCount: Int { get }
}

@MainActor
enum E2EDrivers {
  static weak var shell: (any E2EShellDriving)?
  static weak var commands: (any E2ECommandDriving)?
  static weak var engineIntrospection: (any E2EEngineIntrospecting)?
}
