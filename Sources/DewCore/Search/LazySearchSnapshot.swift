import Foundation

/// Everything Lazy Search reads from the app, captured once per presentation (old: per-keystroke Core Data fetches on a
/// private context). History is pre-sorted and pre-tokenised, so a keystroke only scans prepared candidates.
public struct LazySearchSnapshot: Sendable {
  public struct CommandRowSnapshot: Sendable {
    public var id: CommandID
    public var row: CommandRow
    public var keycaps: [String]
    /// `"{title lowercased} {keywords}"` tokens (palette matching).
    public var tokens: SearchTokens
    /// Lowercased title tokens ("New Features" matching).
    public var titleTokens: SearchTokens

    public init(id: CommandID, row: CommandRow, keycaps: [String]) {
      self.id = id; self.row = row; self.keycaps = keycaps
      tokens = SearchTokens(row.searchText)
      titleTokens = SearchTokens(row.title.lowercased())
    }
  }

  /// A top-hit candidate mapped back to its page (and open tab).
  public struct TopHit: Sendable, Equatable {
    public var entry: HistoryEntry?
    public var tab: TabSummary?
    public var title: String
    public var url: URL
  }

  /// Every workspace (hidden ones included, for "already open in …").
  public var workspaces: [WorkspaceSummary]
  public var currentWorkspaceID: UUID?
  /// Open tabs of every workspace (pending-deletion ones included).
  public var tabs: [TabSummary]
  /// Recently closed ("limbo") tabs.
  public var recentlyClosedTabs: [TabSummary]
  public var primaryTabID: UUID?
  public var secondaryTabID: UUID?
  /// History items sorted by `visitScore` descending.
  public var history: [HistoryEntry]
  public var currentWorkspaceTopHits: [HistoryEntry]
  public var commands: [CommandRowSnapshot]
  public var extensions: [ExtensionSummary]
  public var searchEngine: SearchEngine
  public var walkthroughOnPagesStep: Bool

  // Derived indexes.
  public private(set) var tabByID: [UUID: TabSummary] = [:]
  public private(set) var workspaceByID: [UUID: WorkspaceSummary] = [:]
  /// Tabs that are recently closed or pending deletion.
  public private(set) var pendingTabIDs: Set<UUID> = []
  public private(set) var tabCandidates: [LazySearchRanking.SearchCandidate] = []
  public private(set) var historyCandidates: [LazySearchRanking.SearchCandidate] = []
  /// Candidate key → the page it stands for.
  public private(set) var topHitByKey: [String: TopHit] = [:]
  /// Ranked domains for inline autocompletion.
  public private(set) var domains: [String] = []
  public private(set) var domainSet: Set<String> = []

  public init(workspaces: [WorkspaceSummary] = [], currentWorkspaceID: UUID? = nil, tabs: [TabSummary] = [], recentlyClosedTabs: [TabSummary] = [],
              primaryTabID: UUID? = nil, secondaryTabID: UUID? = nil, history: [HistoryEntry] = [],
              currentWorkspaceTopHits: [HistoryEntry] = [], commands: [CommandRowSnapshot] = [], extensions: [ExtensionSummary] = [],
              searchEngine: SearchEngine = .google, walkthroughOnPagesStep: Bool = false,
              now: Date = Date()) {
    self.workspaces = workspaces; self.currentWorkspaceID = currentWorkspaceID; self.tabs = tabs; self.recentlyClosedTabs = recentlyClosedTabs
    self.primaryTabID = primaryTabID; self.secondaryTabID = secondaryTabID
    self.history = LazySearchRanking.stableSorted(history) { $0.visitScore > $1.visitScore }
    self.currentWorkspaceTopHits = currentWorkspaceTopHits; self.commands = commands; self.extensions = extensions
    self.searchEngine = searchEngine; self.walkthroughOnPagesStep = walkthroughOnPagesStep
    buildIndexes(now: now)
  }

  /// Captures the app state for a new Lazy Search presentation.
  @MainActor
  public static func capture(_ env: CommandEnvironment) -> LazySearchSnapshot {
    let ctx = env.context
    let commands = env.paletteCommands().map { CommandRowSnapshot(id: $0.id, row: $0.row, keycaps: $0.shortcutStrings) }
    return LazySearchSnapshot(
      workspaces: ctx.workspaces, currentWorkspaceID: ctx.currentWorkspaceID, tabs: ctx.tabs, recentlyClosedTabs: ctx.recentlyClosedTabs,
      primaryTabID: ctx.primaryTabID, secondaryTabID: ctx.secondaryTabID, history: ctx.historyEntries(),
      currentWorkspaceTopHits: ctx.currentWorkspaceID.map { ctx.workspaceTopHits($0) } ?? [], commands: commands,
      extensions: ctx.activeExtensions, searchEngine: env.settings.settings.preferredSearchEngine,
      walkthroughOnPagesStep: ctx.chrome.walkthroughOnPagesStep,
      now: env.now())
  }

  public var currentWorkspace: WorkspaceSummary? { currentWorkspaceID.flatMap { workspaceByID[$0] } }
  public var visibleWorkspaces: [WorkspaceSummary] { workspaces }
  public var isPrivateWorkspace: Bool { currentWorkspace?.isPrivate ?? false }

  /// A history row's title: tab custom title › tab title › history custom title › last non-empty visit title.
  public static func title(tab: TabSummary?, entry: HistoryEntry?) -> String {
    if let tab {
      if let overridden = tab.overriddenTitle { return overridden }
      if !tab.title.isEmpty || entry == nil { return tab.title }
    }
    return entry?.displayTitle ?? ""
  }

  /// A history item is "open" while one of its visits belongs to a tab that isn't pending deletion.
  public func isOpen(_ entry: HistoryEntry) -> Bool {
    entry.linkedTabIDs.contains { !pendingTabIDs.contains($0) }
  }

  /// The most recent tab (open or recently closed) showing a history item.
  public func linkedTab(of entry: HistoryEntry) -> TabSummary? {
    entry.linkedTabIDs.reversed().lazy.compactMap { tabByID[$0] }.first
  }

  private mutating func buildIndexes(now: Date) {
    tabByID = Dictionary((tabs + recentlyClosedTabs).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    workspaceByID = Dictionary(workspaces.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    pendingTabIDs = Set(tabs.filter(\.isPendingDeletion).map(\.id)).union(recentlyClosedTabs.map(\.id))
    var entryByID: [UUID: HistoryEntry] = [:]
    var entryByURL: [URL: HistoryEntry] = [:]
    for entry in history {
      entryByID[entry.id] = entry
      if entryByURL[entry.url] == nil { entryByURL[entry.url] = entry }
    }

    var topHitByKey: [String: TopHit] = [:]
    // Tabs showing a page with a history item (tabs the app didn't link fall back to their URL); new pages never match.
    tabCandidates = tabs.compactMap { tab in
      guard !tab.isNewPage else { return nil }
      let entry = tab.historyEntryID.flatMap { entryByID[$0] } ?? tab.url.flatMap { entryByURL[$0] }
      guard let url = entry?.url ?? tab.url else { return nil }
      let key = "tab:\(tab.id.uuidString)"
      let title = Self.title(tab: tab, entry: entry)
      topHitByKey[key] = TopHit(entry: entry, tab: tab, title: title, url: url)
      return LazySearchRanking.SearchCandidate(
        url: url, title: title, visitCountScore: entry?.visitScore ?? 0,
        hasOverriddenTitle: tab.overriddenTitle != nil, isInCurrentWorkspace: tab.workspaceID == currentWorkspaceID, isOpenTab: true, key: key)
    }
    func candidate(_ entry: HistoryEntry) -> LazySearchRanking.SearchCandidate {
      let key = "history:\(entry.id.uuidString)"
      topHitByKey[key] = TopHit(entry: entry, tab: nil, title: entry.displayTitle, url: entry.url)
      return LazySearchRanking.SearchCandidate(
        url: entry.url, title: entry.displayTitle, visitCountScore: entry.visitScore,
        hasOverriddenTitle: entry.overriddenTitle != nil, isInCurrentWorkspace: false, isOpenTab: false, key: key)
    }
    var pages: [LazySearchRanking.SearchCandidate] = []
    for entry in history where !isOpen(entry) {
      pages.append(candidate(entry))
    }
    historyCandidates = pages
    self.topHitByKey = topHitByKey

    domains = LazySearchRanking.rankDomains(history: LazySearchRanking.domainInputs(from: history), defaults: LazySearchRanking.defaultDomains,
                                            now: now)
    domainSet = Set(domains)
  }
}
