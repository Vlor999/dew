import AppKit
import Carbon.HIToolbox

/// A key event, decoupled from `NSEvent` so the pipeline is testable and can be fed from the NSEvent monitor or from
/// the engine's unconsumed-key callback. Modifiers are read from the event itself (never from hardware state).
public struct KeyEvent: Sendable, Equatable {
  public var keyCode: UInt16
  /// Raw `NSEvent.modifierFlags` bits.
  public var modifiers: ShortcutModifiers
  public var characters: String?
  public var charactersIgnoringModifiers: String?
  public var isARepeat: Bool
  public var timestamp: TimeInterval

  public init(keyCode: UInt16, modifiers: ShortcutModifiers = [], characters: String?, charactersIgnoringModifiers: String? = nil,
              isARepeat: Bool = false, timestamp: TimeInterval) {
    self.keyCode = keyCode; self.modifiers = modifiers; self.characters = characters
    self.charactersIgnoringModifiers = charactersIgnoringModifiers ?? characters; self.isARepeat = isARepeat; self.timestamp = timestamp
  }

  /// From a `.keyDown` / `.keyUp` NSEvent (don't call with `.flagsChanged`: `characters` would throw).
  public init(_ event: NSEvent) {
    self.keyCode = event.keyCode
    self.modifiers = ShortcutModifiers(rawValue: event.modifierFlags.rawValue)
    self.characters = event.characters
    self.charactersIgnoringModifiers = event.charactersIgnoringModifiers
    self.isARepeat = event.isARepeat
    self.timestamp = event.timestamp
  }

  /// Modifiers that matter for shortcuts (⌘⌃⌥⇧fn).
  public var relevantModifiers: ShortcutModifiers { modifiers.intersection(.flagsThatMatter) }

  /// Rebuild an NSEvent (used for the override pass-through replacement).
  public func nsEvent(type: NSEvent.EventType, windowNumber: Int) -> NSEvent? {
    NSEvent.keyEvent(with: type, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: modifiers.rawValue), timestamp: timestamp,
                     windowNumber: windowNumber, context: nil, characters: characters ?? "", charactersIgnoringModifiers: charactersIgnoringModifiers ?? "",
                     isARepeat: isARepeat, keyCode: keyCode)
  }
}

public enum KeyCode {
  public static let escape: UInt16 = 53
  public static let leftArrow: UInt16 = 123
  public static let rightArrow: UInt16 = 124
  public static let downArrow: UInt16 = 125
  public static let upArrow: UInt16 = 126
  public static let arrows: Set<UInt16> = [123, 124, 125, 126]
}

/// Translates a virtual key code to the base character of the physical key (no modifiers, dead keys off, lowercased).
@MainActor
public protocol KeyTranslating: AnyObject {
  /// `useABCLayout`: translate with the US/ABC layout (when no layout table applies → physical US positions match).
  func baseCharacter(forKeyCode keyCode: UInt16, useABCLayout: Bool) -> Character?
  /// Current keyboard layout input source id (e.g. `com.apple.keylayout.French`).
  var currentLayoutID: String? { get }
}

/// Bundled US/ABC table (tests, and fallback).
@MainActor
public final class USKeyTranslator: KeyTranslating {
  public init() {}
  public func baseCharacter(forKeyCode keyCode: UInt16, useABCLayout: Bool) -> Character? { USKeyLayout.characters[keyCode] }
  public var currentLayoutID: String? { "com.apple.keylayout.US" }
}

/// `UCKeyTranslate` with the current (or ABC) keyboard layout.
@MainActor
public final class SystemKeyTranslator: KeyTranslating {
  private var cache: [String: [UInt16: Character]] = [:]
  public init() {}

  public var currentLayoutID: String? {
    guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
          let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return nil }
    return Unmanaged<CFString>.fromOpaque(pointer).takeUnretainedValue() as String
  }

  /// Drop cached translations (keyboard input source changed).
  public func invalidate() { cache = [:] }

  public func baseCharacter(forKeyCode keyCode: UInt16, useABCLayout: Bool) -> Character? {
    let key = useABCLayout ? "ABC" : (currentLayoutID ?? "current")
    if let character = cache[key]?[keyCode] { return character }
    let character = translate(keyCode, useABCLayout: useABCLayout) ?? USKeyLayout.characters[keyCode]
    if let character { cache[key, default: [:]][keyCode] = character }
    return character
  }

  private func translate(_ keyCode: UInt16, useABCLayout: Bool) -> Character? {
    let source: TISInputSource?
    if useABCLayout {
      source = TISCopyInputSourceForLanguage("ABC" as CFString)?.takeRetainedValue() ?? TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue()
    } else {
      source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue()
    }
    guard let source, let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
    let layoutData = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
    var deadKeys: UInt32 = 0
    var length = 0
    var buffer = [UniChar](repeating: 0, count: 4)
    let status = layoutData.withUnsafeBytes { bytes -> OSStatus in
      guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return -1 }
      return UCKeyTranslate(layout, keyCode, UInt16(kUCKeyActionDown), (UInt32(alphaLock) >> 8) & 0xFF, UInt32(LMGetKbdType()),
                            OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, 4, &length, &buffer)
    }
    guard status == noErr, length > 0 else { return nil }
    return String(utf16CodeUnits: buffer, count: length).lowercased().first
  }
}
