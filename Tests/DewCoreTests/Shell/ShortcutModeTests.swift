import XCTest
@testable import DewCore

/// `ShortcutMode` and `ShortcutMode.Preference`.
@MainActor
final class ShortcutModeTests: XCTestCase {
  // MARK: - inverse

  func testInverse_preferDew() {
    XCTAssertEqual(ShortcutMode.preferDew.inverse, .preferWebsite)
  }

  func testInverse_preferWebsite() {
    XCTAssertEqual(ShortcutMode.preferWebsite.inverse, .preferDew)
  }

  // MARK: - invert(if:)

  func testInvertIf_true_returnsInverse() {
    XCTAssertEqual(ShortcutMode.preferDew.invert(if: true), .preferWebsite)
    XCTAssertEqual(ShortcutMode.preferWebsite.invert(if: true), .preferDew)
  }

  func testInvertIf_false_returnsSelf() {
    XCTAssertEqual(ShortcutMode.preferDew.invert(if: false), .preferDew)
    XCTAssertEqual(ShortcutMode.preferWebsite.invert(if: false), .preferWebsite)
  }

  // MARK: - Preference raw values

  func testPreference_rawValues() {
    XCTAssertEqual(ShortcutMode.Preference.preferDew.rawValue, 1)
    XCTAssertEqual(ShortcutMode.Preference.preferWebsite.rawValue, -1)
    XCTAssertEqual(ShortcutMode.Preference.preferWebsiteInFocusMode.rawValue, 0)
  }

  // MARK: - Preference init(mode:)

  func testPreference_fromMode_preferDew() {
    XCTAssertEqual(ShortcutMode.Preference(mode: .preferDew), .preferDew)
  }

  func testPreference_fromMode_preferWebsite() {
    XCTAssertEqual(ShortcutMode.Preference(mode: .preferWebsite), .preferWebsite)
  }
}
