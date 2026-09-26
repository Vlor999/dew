import AppKit
import Observation
import SwiftUI

/// Shared favicon/image cache: one observable entry per URL, decoded off the main
/// thread, bounded (500 entries). Rows prefer the engine-provided `liveState.faviconImage`.
@MainActor
@Observable
final class FaviconLoader {
  @MainActor
  @Observable
  final class Entry {
    var image: NSImage?
    var failed = false
    init() {}
  }

  @ObservationIgnored private var entries: [URL: Entry] = [:]
  @ObservationIgnored private var order: [URL] = []
  @ObservationIgnored private let limit = 500
  @ObservationIgnored private let session: URLSession = {
    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForRequest = 10
    config.urlCache = URLCache(memoryCapacity: 8 << 20, diskCapacity: 0)
    return URLSession(configuration: config)
  }()

  nonisolated init() {}

  /// The observable entry for `url`, starting a fetch the first time.
  func entry(for url: URL) -> Entry {
    if let e = entries[url] { return e }
    let e = Entry()
    entries[url] = e
    order.append(url)
    if order.count > limit, let old = order.first {
      order.removeFirst()
      entries[old] = nil
    }
    guard ["http", "https", "file"].contains(url.scheme?.lowercased() ?? "") else {
      e.failed = true
      return e
    }
    let session = self.session
    Task.detached(priority: .utility) {
      let data: Data?
      if url.isFileURL {
        data = try? Data(contentsOf: url)
      } else {
        data = try? await session.data(from: url).0
      }
      let image = data.flatMap { NSImage(data: $0) }
      await MainActor.run {
        e.image = image
        e.failed = image == nil
      }
    }
    return e
  }

  /// Google's S2 favicon service URL for a site.
  nonisolated static func faviconURL(forSite site: URL) -> URL? {
    guard let host = site.host() else { return nil }
    return URL(string: "https://www.google.com/s2/favicons?sz=64&domain=\(host)")
  }
}

private struct FaviconLoaderKey: EnvironmentKey {
  static let defaultValue = FaviconLoader()
}

extension EnvironmentValues {
  var faviconLoader: FaviconLoader {
    get { self[FaviconLoaderKey.self] }
    set { self[FaviconLoaderKey.self] = newValue }
  }
}
