import XCTest
@testable import DewCore

/// The `nextFocus` truth table (`AppFocusState.FocusTarget`).
@MainActor
final class FocusWindowTests: XCTestCase {
  func testPrimary_includeSecondaryTrue_returnsSecondary() {
    XCTAssertEqual(AppFocusState.FocusTarget.primary.nextFocus(includePrimary: true, includeSecondary: true), .secondary)
  }

  func testPrimary_includeSecondaryFalse_returnsPrimary() {
    XCTAssertEqual(AppFocusState.FocusTarget.primary.nextFocus(includePrimary: true, includeSecondary: false), .primary)
  }

  func testSecondary_includePrimaryTrue_returnsPrimary() {
    XCTAssertEqual(AppFocusState.FocusTarget.secondary.nextFocus(includePrimary: true, includeSecondary: false), .primary)
  }

  func testSecondary_includePrimaryFalse_returnsSecondary() {
    XCTAssertEqual(AppFocusState.FocusTarget.secondary.nextFocus(includePrimary: false, includeSecondary: false), .secondary)
  }

  func testApp_includePrimaryTrue_returnsPrimary() {
    XCTAssertEqual(AppFocusState.FocusTarget.app.nextFocus(includePrimary: true, includeSecondary: false), .primary)
  }

  func testApp_includePrimaryFalse_returnsSecondary() {
    XCTAssertEqual(AppFocusState.FocusTarget.app.nextFocus(includePrimary: false, includeSecondary: false), .secondary)
  }
}
