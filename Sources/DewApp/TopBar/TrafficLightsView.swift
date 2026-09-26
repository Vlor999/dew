import AppKit
import DewCore
import SwiftUI

/// Custom stoplights:
/// three 12 pt circles, spacing 7 — raspberry (close), mandarin (minimize), fig (full screen; ⌥-click zooms).
/// Fill = colour with a 1 pt `colour@50%` multiply stroke; hovering a button reveals its heavy rounded glyph
/// (colour@50%, multiply). Window not key → fill `gray@50%`, stroke `secondary@50%`. `easeInOut(0.1)` hover.
/// The container hides it in full screen (native stoplights are shown there).
struct TrafficLightsView: View {
  @Environment(AppState.self) private var app

  var body: some View {
    let isKey = app.isKeyWindow
    HStack(spacing: Metrics.stoplightSpacing) {
      TrafficLightButton(color: .accentComplement, icon: "multiply", isKey: isKey, identifier: "topbar.trafficLights.close") {
        closeWindow()
      }
      TrafficLightButton(color: .accentMain, icon: "minus", isKey: isKey, identifier: "topbar.trafficLights.minimize") {
        mainWindow?.miniaturize(nil)
      }
      TrafficLightButton(color: .accentSide, icon: "arrow.up.backward.and.arrow.down.forward", isKey: isKey,
                         identifier: "topbar.trafficLights.fullScreen") {
        if NSApp.currentEvent?.modifierFlags.contains(.option) ?? false {
          mainWindow?.zoom(nil)
        } else {
          mainWindow?.toggleFullScreen(nil)
        }
      }
    }
    .contentShape(RoundedRectangle(cornerRadius: (Metrics.stoplightSize + 10) / 2))
    .frame(alignment: .leading)
  }

  private var mainWindow: NSWindow? {
    NSApp.windows.first { $0 is MainWindow } ?? NSApp.keyWindow
  }

  /// Old behaviour: close every other window first (mini-windows, PiP…), then the main one, so the app quits
  /// (`applicationShouldTerminateAfterLastWindowClosed`).
  private func closeWindow() {
    for tab in app.effects.miniWindowTabs { app.effects.miniWindows.close(tabID: tab.id) }
    let main = mainWindow
    for window in NSApp.windows where window !== main && window.isVisible && !(window is NSPanel) {
      window.close()
    }
    main?.performClose(nil)
  }
}

private struct TrafficLightButton: View {
  let color: Color
  let icon: String
  let isKey: Bool
  let identifier: String
  let action: () -> Void

  @Environment(AppState.self) private var app
  @State private var hovered = false

  private let size = Metrics.stoplightSize

  /// `minus` is drawn at (size / 2)·√2 so it reads as wide as the diagonal glyphs.
  private var glyphSize: CGFloat { icon == "minus" ? (size / 2) * 2.squareRoot() : size / 2 }

  var body: some View {
    Button(action: action) {
      ZStack(alignment: .center) {
        Circle()
          .fill(isKey ? color : Color.gray.opacity(0.5))
          .frame(width: size, height: size)
        Circle()
          .strokeBorder(isKey ? color.opacity(0.5) : Color.secondary.opacity(0.5), lineWidth: 1)
          .blendMode(.multiply)
          .frame(width: size, height: size)
        Image(systemName: icon)
          .resizable()
          .font(.system(size: 12, weight: .heavy, design: .rounded))
          .foregroundStyle(color.opacity(0.5))
          .opacity(hovered ? 1 : 0)
          .blendMode(.multiply)
          .aspectRatio(contentMode: .fit)
          .frame(width: glyphSize, height: glyphSize)
      }
    }
    .buttonStyle(.plain)
    .onHover { hovered = $0 && !app.sidebar.isDragging }
    .animationWrapper(.easeInOut(duration: 0.1), value: hovered)
    .accessibilityIdentifier(identifier)
  }
}
