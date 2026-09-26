import AppKit
import Observation
import DewCore
import SwiftUI

/// Remote image cache for favicons / extension icons (loads through `CommandContext.image(for:)`, then URLSession).
@MainActor
@Observable
final class CommandImageCache {
  private var images: [URL: NSImage] = [:]
  @ObservationIgnored private var inFlight: Set<URL> = []
  @ObservationIgnored private var failed: Set<URL> = []
  @ObservationIgnored var loader: ((URL) async -> NSImage?)?
  /// Allow direct network loads (favicons from Google's s2 service); disabled for snapshots/tests.
  @ObservationIgnored var allowsNetwork = true

  init(loader: ((URL) async -> NSImage?)? = nil) { self.loader = loader }

  func image(for url: URL) -> NSImage? {
    if let image = images[url] { return image }
    load(url)
    return nil
  }

  func store(_ image: NSImage, for url: URL) { images[url] = image }

  private func load(_ url: URL) {
    guard !inFlight.contains(url), !failed.contains(url) else { return }
    inFlight.insert(url)
    Task { @MainActor [weak self] in
      guard let self else { return }
      var image = await self.loader?(url)
      if image == nil, self.allowsNetwork, url.scheme == "https" || url.scheme == "http" {
        if let (data, response) = try? await URLSession.shared.data(from: url), (response as? HTTPURLResponse)?.statusCode == 200 {
          image = NSImage(data: data)
        }
      }
      self.inFlight.remove(url)
      if let image { self.images[url] = image } else { self.failed.insert(url) }
    }
  }
}

private struct CommandImageCacheKey: EnvironmentKey {
  static let defaultValue: CommandImageCache? = nil
}

extension EnvironmentValues {
  var commandImageCache: CommandImageCache? {
    get { self[CommandImageCacheKey.self] }
    set { self[CommandImageCacheKey.self] = newValue }
  }
}

/// Old `IconView` rules for a string icon.
enum IconTextKind: Equatable {
  case emoji(String)
  case symbol(String)

  static func classify(_ icon: String) -> IconTextKind {
    if isSingleEmoji(icon) { return .emoji(icon) }
    if icon.count == 1, let c = icon.first, c.isLetter || c.isNumber { return .symbol("\(icon.lowercased()).circle.fill") }
    if IconText.isSFSymbol(icon) { return .symbol(icon) }
    return .symbol("circle.dashed")
  }

  static func isSingleEmoji(_ s: String) -> Bool {
    guard s.count == 1, let character = s.first else { return false }
    return character.unicodeScalars.contains { $0.properties.isEmojiPresentation || ($0.properties.isEmoji && $0.value > 0x238C) }
  }
}

/// Renders an `IconSpec`.
struct IconGlyph: View {
  @Environment(\.commandImageCache) private var cache
  let icon: IconSpec
  var color: Color?
  var font: Font?
  var size: CGFloat? = 40
  var overrideHeight: CGFloat?
  var applyCircleMask = false
  var templateRendering = false

  var body: some View {
    Group {
      switch icon {
      case .symbol(let name):
        textIcon(name)
      case .custom(let name):
        if let image = NSImage(named: name) {
          Image(nsImage: image).renderingMode(.template).resizable().aspectRatio(contentMode: .fit)
            .foregroundColor(color).frame(width: size, height: overrideHeight ?? size)
        } else {
          // Custom asset symbol not bundled (e.g. `dew.sparkle.filled`): closest SF Symbol.
          textIcon(name == "dew.sparkle.filled" || name == "dew.sparkle" ? "sparkles" : "circle.dashed")
        }
      case .favicon(let page, let fallback):
        remote(FaviconURL.forPage(page), fallback: fallback)
      case .image(let url, let fallback):
        remote(url, fallback: fallback)
      case .shortcuts(let keys, let changedTo):
        shortcuts(keys, changedTo: changedTo)
      }
    }
    .clipShape(applyCircleMask ? AnyShape(Circle()) : AnyShape(Rectangle()))
  }

  @ViewBuilder private func textIcon(_ name: String) -> some View {
    switch IconTextKind.classify(name) {
    case .emoji(let emoji):
      Text(emoji)
        .font(font)
        .frame(width: size, height: overrideHeight ?? size)
    case .symbol(let symbol):
      Image(systemName: symbol)
        .font(font)
        .foregroundColor(color)
        .frame(width: size, height: overrideHeight ?? size, alignment: .center)
    }
  }

  @ViewBuilder private func remote(_ url: URL?, fallback: String) -> some View {
    if let url, let image = cache?.image(for: url) {
      Image(nsImage: image)
        .resizable()
        .aspectRatio(contentMode: .fill)
        .frame(width: size, height: overrideHeight ?? size)
    } else {
      textIcon(fallback)
    }
  }

  @ViewBuilder private func shortcuts(_ keys: [String], changedTo: [String]?) -> some View {
    let keySize = (size ?? 24) * (2 / 3)
    HStack(spacing: 2) {
      ForEach(Array(keys.enumerated()), id: \.offset) { _, key in KeycapView(token: key, size: keySize, style: .primary) }
      if let changedTo {
        Text("is now")
          .font(.system(size: keySize * 0.5, weight: .semibold, design: .rounded))
          .foregroundColor(.secondary)
          .padding(.horizontal, 4)
        ForEach(Array(changedTo.enumerated()), id: \.offset) { _, key in KeycapView(token: key, size: keySize, style: .primary) }
      }
    }
    .padding(.vertical, keySize / 6)
  }
}
