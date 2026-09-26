import AppKit
import DewCore
import SwiftUI

/// `NSVisualEffectView` with a blur-radius tweak: keeps only the backdrop's gaussian blur
/// (radius configurable) and, when `toned`, re-tints the tone layer to grey 0.5 @ 0.3 with a lighten blend.
private final class GlassEffectNSView: NSVisualEffectView {
  var toned = true
  var blurRadius: CGFloat = 30

  override func updateLayer() {
    super.updateLayer()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    guard let activeLayer = layer?.sublayers?.first, activeLayer.name?.hasPrefix("kCUIVariant") == true else { return }
    for sublayer in activeLayer.sublayers ?? [] {
      switch sublayer.name {
      case "backdrop":
        for filter in sublayer.filters ?? [] {
          let object = filter as AnyObject
          if object.value(forKey: "name") as? String == "gaussianBlur" {
            object.setValue(blurRadius, forKey: "inputRadius")
          } else {
            sublayer.filters?.removeAll { ($0 as AnyObject).isEqual(object) }
          }
        }
      case "tone":
        guard toned else { activeLayer.sublayers?.removeAll { $0.name == "tone" }; continue }
        sublayer.compositingFilter = CIFilter(name: "lightenBlendMode")
        sublayer.backgroundColor = CGColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 0.3)
      default:
        activeLayer.sublayers?.removeAll { $0.name == sublayer.name }
      }
    }
  }
}

struct GlassEffect: NSViewRepresentable {
  var blendingMode: NSVisualEffectView.BlendingMode = .withinWindow
  var toned = true
  var blurRadius: CGFloat = 30

  func makeNSView(context: Context) -> NSVisualEffectView {
    let view = GlassEffectNSView()
    view.toned = toned
    view.blurRadius = blurRadius
    view.material = .fullScreenUI
    view.blendingMode = blendingMode
    view.state = .active
    view.isEmphasized = false
    return view
  }

  func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

/// Tiled 3 % noise texture (old `Image(.noise)` asset, generated once).
enum NoiseTexture {
  @MainActor static let image: NSImage = {
    let size = 128
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 1,
                                     hasAlpha: false, isPlanar: false, colorSpaceName: .deviceWhite, bytesPerRow: size, bitsPerPixel: 8),
          let data = rep.bitmapData else { return NSImage(size: NSSize(width: 1, height: 1)) }
    var generator = SystemRandomNumberGenerator()
    for i in 0..<(size * size) { data[i] = UInt8.random(in: 0...255, using: &generator) }
    let image = NSImage(size: NSSize(width: size, height: size))
    image.addRepresentation(rep)
    return image
  }()
}

/// Old `GlassPanel`: glass blur + noise + background tint (luminosity for near-white/black backgrounds, else hardLight + color).
struct GlassPanelSurface: View {
  @Environment(\.commandTheme) private var theme
  @Environment(\.colorScheme) private var colorScheme
  var overrideBackground: Color?
  var blendingMode: NSVisualEffectView.BlendingMode = .withinWindow
  var toned = true
  var blurRadius: CGFloat?

  private var backgroundColor: Color { overrideBackground ?? theme.background }

  private var luminosityOpacity: Double? {
    guard let rgb = backgroundColor.cmdResolvedRGB(appearance: NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)!) else { return nil }
    let (_, pastel, lightness) = HSLuv.hpluv(from: rgb)
    guard pastel < 100, lightness < 15 || lightness > 90 else { return nil }
    return 0.6 + (0.8 - 0.6) * pow(abs((2 * lightness / 100) - 1), 0.5)
  }

  var body: some View {
    ZStack {
      if blendingMode == .behindWindow {
        GlassEffect(blendingMode: .behindWindow, toned: toned, blurRadius: blurRadius ?? 30)
      } else {
        GlassEffect(blendingMode: .withinWindow, toned: toned, blurRadius: blurRadius ?? 10)
        Image(nsImage: NoiseTexture.image)
          .resizable(resizingMode: .tile)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .opacity(0.03)
          .blendMode(.overlay)
      }
      if let luminosityOpacity {
        backgroundColor.opacity(luminosityOpacity).blendMode(.luminosity)
      } else {
        backgroundColor.opacity(0.4).blendMode(.hardLight)
        backgroundColor.opacity(0.3).blendMode(.color)
      }
    }
  }
}

/// `Surface(.modal)`: within-window glass, blur 30, background tint, saturation 1.3.
struct ModalGlassSurface: View {
  var body: some View {
    GlassPanelSurface(blendingMode: .withinWindow, toned: false, blurRadius: 30)
      .saturation(1.3)
  }
}

/// `DarkerView`.
struct DarkerSurface: View {
  var body: some View {
    ZStack {
      Color.black.opacity(0.08).blendMode(.luminosity)
      Color(nsColor: NSColor(srgbHex: "#D6D6D6")).opacity(0.45).blendMode(.colorBurn)
    }
  }
}

/// `Surface(.hovered(tint:))`: highlighted row background.
struct HoveredSurface: View {
  @Environment(\.colorScheme) private var colorScheme
  var tint: Color?

  var body: some View {
    ZStack {
      if let tint {
        tint.cmdMonochromeSafe.opacity(0.3).blendMode(.color)
      }
      if colorScheme == .dark {
        DarkerSurface()
      } else {
        Color(nsColor: NSColor(srgbHex: "#5E5E5E")).opacity(0.17).blendMode(.colorDodge)
        if let tint, !tint.cmdIsMonochrome() {
          tint.opacity(0.15)
        } else {
          Color.black.opacity(0.1).blendMode(.luminosity)
        }
      }
    }
  }
}

extension View {
  /// Old `panelOverlay(showShadow:showOverlay:cornerRadius:)`: circular-corner clip (inset 1), 1 pt `primary 0.05`
  /// continuous stroke (inset 0.5) and the resting shadow `white0.1 @3% r3 y1`.
  func cmdPanelOverlay(cornerRadius: CGFloat = 8, showOverlay: Bool = true, showShadow: Bool = false, highlighted: Bool = false,
                       accent: Color = CommandColors.mandarin) -> some View {
    clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .circular).inset(by: 1))
      .overlay {
        if showOverlay {
          RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .inset(by: highlighted ? 1 : 0.5)
            .stroke(highlighted ? accent : Color.primary.opacity(0.05), lineWidth: highlighted ? 2 : 1)
        }
      }
      .compositingGroup()
      .shadow(color: Color(white: 0.1).opacity(!highlighted && showOverlay ? 0.03 : 0), radius: 3, y: 1)
      .shadow(color: Color(white: 0.1).opacity(showOverlay && showShadow ? 0.045 : 0), radius: 5)
  }

  /// `withElevation(.high)` (Apple "big" shadow, reversed alphas): black 30 % r10 y7 + black 9 % r80 y4.
  func cmdElevationHigh() -> some View {
    compositingGroup()
      .shadow(color: .black.opacity(0.3), radius: 10, x: 0, y: 7)
      .shadow(color: .black.opacity(0.09), radius: 80, x: 0, y: 4)
  }

  /// Old `whenHovered`: hover tracking that also reports exit when the view disappears.
  func cmdHover(_ action: @escaping (Bool) -> Void) -> some View {
    onHover(perform: action).onDisappear { action(false) }
  }
}
