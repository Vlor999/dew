import XCTest
@testable import DewCore

/// `SideViewType` tests: sizes (`maxFraction`), raw value and equality.
@MainActor
final class SideViewTypeTests: ShellTestCase {
  // MARK: - maxFraction (old getSize)

  func testHomeSizeIsFourTenths() {
    XCTAssertEqual(SideViewType.home.maxFraction, 0.4)
  }

  func testSideWebViewSizeIs45Percent() {
    XCTAssertEqual(SideViewType.sideWebView.maxFraction, 0.45)
  }

  func testExtensionsSizeIsFourTenths() {
    XCTAssertEqual(SideViewType.extensions.maxFraction, 0.4)
  }

  func testCheatSheetSizeIsFourTenths() {
    XCTAssertEqual(SideViewType.cheatSheet.maxFraction, 0.4)
  }

  func testDownloadManagerSizeIs22Percent() {
    XCTAssertEqual(SideViewType.downloadManager.maxFraction, 0.22)
  }

  func testAssistantSizeIsFourTenths() {
    XCTAssertEqual(SideViewType.assistant.maxFraction, 0.4)
  }

  func testModalSizeIsFourTenths() {
    XCTAssertEqual(SideViewType.modal(.other(screenName: "preferencesList")).maxFraction, 0.4)
  }

  // MARK: - UserDefaults persistence (read side)

  func testSideViewTypeIsRestoredFromUserDefaults() {
    testDefaults.set(SideViewType.assistant.rawValue, forKey: "sideViewType")
    let state = RightPanelState(defaults: testDefaults, scheduler: scheduler)
    XCTAssertEqual(state.sideViewType, .assistant)
  }

  func testSideViewTypeDefaultsToHome_whenNoSavedValue() {
    let state = RightPanelState(defaults: testDefaults, scheduler: scheduler)
    XCTAssertEqual(state.sideViewType, .home)
  }

  // MARK: - New

  func testRawValueRoundTripAndUnknownFallsBackToHome() {
    for type in SideViewType.allCases {
      XCTAssertEqual(SideViewType(rawValue: type.rawValue), type)
    }
    XCTAssertEqual(SideViewType.modal(.other(screenName: "x")).rawValue, "modal")
    XCTAssertEqual(SideViewType(rawValue: "modal"), .home)
    XCTAssertEqual(SideViewType(rawValue: "garbage"), .home)
    XCTAssertEqual(SideViewType(rawValue: "tagsManager"), .home, "Tagged pages, saved before tags became shelves")
    XCTAssertEqual(SideViewType(rawValue: "todoList"), .home, "Reminders, saved before they went")
  }

  func testAllCasesOrderMatchesOldApp() {
    XCTAssertEqual(
      SideViewType.allCases,
      [.home, .sideWebView, .assistant, .cheatSheet, .extensions, .downloadManager]
    )
  }

  func testModalEqualityComparesPayload() {
    let popupA = SideViewType.modal(.extensionPopup(extensionID: "a"))
    let popupB = SideViewType.modal(.extensionPopup(extensionID: "b"))
    XCTAssertEqual(popupA, .modal(.extensionPopup(extensionID: "a")))
    XCTAssertNotEqual(popupA, popupB)
    XCTAssertNotEqual(popupA, .extensions)
    XCTAssertTrue(popupA.isModal)
    XCTAssertFalse(SideViewType.extensions.isModal)
    XCTAssertEqual(Set([popupA, popupB, popupA, .home]).count, 3)
  }
}
