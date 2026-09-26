import AppKit

/// In-memory engine for UI development, previews and unit tests (owned by the UI track; keep contract-complete).
@MainActor
public final class MockBrowserEngine: BrowserEngine {
  public weak var delegate: (any BrowserEngineDelegate)?
  public let extensions: any ExtensionsController = MockExtensionsController()
  public var versionDescription: String { "Mock engine" }
  public init() {}
  public func createBrowser(_ config: BrowserConfig) -> any BrowserHandle { MockBrowserHandle(config: config) }
  public func setUserScripts(_ scripts: [UserScript]) {}
  public func clearBrowsingData(profile: ProfileKind, since: Date?) async {}
  public func setCookies(_ cookies: [HTTPCookie], profile: ProfileKind) async -> Int { cookies.count }
  public func setContentSetting(_ kind: ContentSettingKind, origin: URL, value: ContentSettingValue, profile: ProfileKind) {}
  public func deleteProfileData(_ profile: ProfileKind) async {}
  public func shutdown() async {}
}

@MainActor
public final class MockExtensionsController: ExtensionsController {
  public var installed: [ExtensionInfo] = []
  public var onChange: (@MainActor () -> Void)?
  public init() {}
  public func refresh() async {}
  public func setEnabled(_ id: String, enabled: Bool) async throws {}
  public func uninstall(_ id: String) async throws {}
  public func loadUnpacked(at url: URL) async throws -> String { url.lastPathComponent }
  public func actionState(_ id: String, for tab: any BrowserHandle) -> ExtensionActionState? { nil }
  public var onInstallRequest: (@MainActor (any ExtensionInstallRequest) -> Void)?
  public func openAction(_ id: String, for tab: any BrowserHandle, presentation: ExtensionPopupPresentation) async throws -> (any BrowserHandle)? { nil }
  public var webStoreURL: URL { URL(string: "https://chromewebstore.google.com/")! }
}

@MainActor
public final class MockBrowserHandle: BrowserHandle {
  private static var nextID = 1
  public let id: BrowserID
  public let profile: ProfileKind
  public let view: NSView
  public weak var delegate: (any BrowserHandleDelegate)?
  public private(set) var state = BrowserState()
  private var history: [URL] = []
  private var index = -1

  public init(config: BrowserConfig) {
    id = BrowserID(Self.nextID); Self.nextID += 1
    profile = config.profile
    let v = NSView()
    v.wantsLayer = true
    v.layer?.backgroundColor = config.backgroundColor.nsColor.cgColor
    view = v
    if let url = config.initialURL { load(url) }
  }

  public func load(_ url: URL) {
    history = Array(history.prefix(index + 1)) + [url]
    index = history.count - 1
    commit()
  }
  private func commit() {
    let url = history[index]
    state.url = url
    state.title = url.host() ?? url.absoluteString
    state.canGoBack = index > 0
    state.canGoForward = index < history.count - 1
    state.isLoading = false
    state.progress = 1
    delegate?.browserDidUpdateState(self, changed: [.url, .title, .navigation, .loading])
  }
  public func goBack() { if index > 0 { index -= 1; commit() } }
  public func goForward() { if index < history.count - 1 { index += 1; commit() } }
  public func goToHistoryOffset(_ offset: Int) { let t = index + offset; if history.indices.contains(t) { index = t; commit() } }
  public func navigationHistory() async -> [NavigationEntry] {
    history.enumerated().map { NavigationEntry(offset: $0.offset - index, url: $0.element, title: $0.element.host() ?? "") }
  }
  public func reload(ignoringCache: Bool) { if index >= 0 { commit() } }
  public func stopLoading() {}
  public func setVisible(_ visible: Bool) { view.isHidden = !visible }
  public func activate() {}
  public func setIgnoresMouseMoves(_ ignore: Bool) {}
  public func exitFullscreen() {}
  public func focusContent() { view.window?.makeFirstResponder(view) }
  public func find(_ text: String, forward: Bool, matchCase: Bool, findNext: Bool) {
    delegate?.browser(self, findResult: FindResult(matchCount: 0, activeMatchOrdinal: 0, isFinal: true))
  }
  public func stopFinding(clearSelection: Bool) {}
  public func setZoomLevel(_ level: Double) { state.zoomLevel = level; delegate?.browserDidUpdateState(self, changed: .zoom) }
  public func setAudioMuted(_ muted: Bool) { state.isMuted = muted; delegate?.browserDidUpdateState(self, changed: .audio) }
  public func evaluateJavaScript(_ script: String) async throws -> String? { nil }
  public func evaluateJavaScript(_ script: String, userGesture: Bool) async throws -> String? { nil }
  public func showDevTools() {}
  public func printPage() {}
  public func viewSource() {}
  public func togglePictureInPicture() {}
  public func captureSnapshot() async -> NSImage? { nil }
  public func close(force: Bool) { delegate?.browserDidClose(self) }
}
