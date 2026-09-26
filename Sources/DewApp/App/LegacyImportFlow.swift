import AppKit
import DewCore

/// "Import from SigmaOS…": copy SigmaOS's store (+WAL/SHM) to a temp dir, read it off the main actor,
/// merge into the library, toast a summary. Falls back to an open panel when the container isn't readable (TCC).
@MainActor
enum LegacyImportFlow {
  static func run(app: AppState, storeURL explicit: URL? = nil) {
    let locator = LegacyStoreLocator()
    let candidates = explicit.map { [$0] } ?? locator.candidateStoreURLs()
    for candidate in candidates where FileManager.default.fileExists(atPath: candidate.path) {
      if let copy = try? locator.copyToTemporaryDirectory(candidate) {
        importCopy(copy, app: app, locator: locator)
        return
      }
    }
    let panel = NSOpenPanel()
    panel.title = "Choose your SigmaOS data (Model.sqlite)"
    panel.message = "Select Model.sqlite in ~/Library/Containers/com.sigmaos.sigmaos.macos/Data/Library/Application Support/SigmaOS"
    panel.allowedContentTypes = []
    panel.directoryURL = candidates.first?.deletingLastPathComponent()
    panel.begin { response in
      MainActor.assumeIsolated {
        guard response == .OK, let url = panel.url, let copy = try? locator.copyToTemporaryDirectory(url) else { return }
        importCopy(copy, app: app, locator: locator)
      }
    }
  }

  private static func importCopy(_ copy: URL, app: AppState, locator: LegacyStoreLocator) {
    app.toasts.post(Toast(id: "legacy.import", title: "Importing from SigmaOS…", text: "", icon: "square.and.arrow.down", iconColorRole: .accent, sticky: true))
    Task { @MainActor in
      let result = await Task.detached(priority: .userInitiated) { () -> Result<LegacySnapshot, Error> in
        Result { try LegacyStoreReader(storeURL: copy).read() }
      }.value
      try? locator.removeTemporaryCopy(copy)
      app.toasts.dismiss(id: "legacy.import")
      switch result {
      case .success(let snapshot):
        do {
          let s = try LegacyImportService(library: app.library, database: app.database).apply(snapshot)
          let title = s.alreadyImported ? "Already imported" : "Imported \(s.workspaces + s.archivedWorkspaces) workspaces, \(s.tabs) pages"
          app.toasts.post(Toast(title: title, text: s.alreadyImported ? "" : "\(s.historyItems) history items", icon: "checkmark.circle.fill", iconColorRole: .success))
          app.refreshDisplayedTabs(immediately: true)
        } catch {
          app.toasts.post(Toast(title: "Import failed", text: String(describing: error), icon: "exclamationmark.triangle.fill", iconColorRole: .failure))
        }
      case .failure(let error):
        app.toasts.post(Toast(title: "Couldn't read your SigmaOS data", text: String(describing: error), icon: "exclamationmark.triangle.fill", iconColorRole: .failure))
      }
    }
  }
}
