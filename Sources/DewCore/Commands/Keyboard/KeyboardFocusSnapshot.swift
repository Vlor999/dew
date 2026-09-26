import Foundation

/// What has keyboard focus when a key event arrives. Built by the AppKit monitor from `NSApp.keyWindow` /
/// `firstResponder` (tests construct it directly).
public struct KeyboardFocusSnapshot: Sendable, Equatable {
  public enum Window: Sendable, Equatable {
    /// The main Dew window.
    case main
    /// A pop-out mini-window showing `tabID`.
    case miniWindow(tabID: UUID)
    /// Any other window (settings sheet, DevTools, HTML5 fullscreen video…). `htmlFullscreenTabID` is set for a
    /// page's fullscreen window (the PiP shortcut still works there).
    case other(htmlFullscreenTabID: UUID?)
    /// No key window.
    case none
  }

  public enum Responder: Sendable, Equatable {
    /// A page web view of the given area.
    case webContent(FocusArea)
    /// The window itself (or a non-text native view): "app chrome".
    case window
    /// A native text field. `isCommandBar` for the Lazy Search field (with its emptiness).
    case textField(isCommandBar: Bool, isEmpty: Bool)
    /// A DevTools (inspector) view: no shortcuts at all.
    case devTools
    /// An extension popup hosted in the side panel.
    case extensionPopup
  }

  public var window: Window
  public var responder: Responder
  /// The responding web view has an editable element focused.
  public var editableFocused: Bool

  public init(window: Window = .main, responder: Responder = .window, editableFocused: Bool = false) {
    self.window = window; self.responder = responder; self.editableFocused = editableFocused
  }

  public var isWebContent: Bool { if case .webContent = responder { return true }; return false }
  public var miniWindowTabID: UUID? { if case .miniWindow(let id) = window { return id }; return nil }
}
