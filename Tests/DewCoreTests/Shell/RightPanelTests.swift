import XCTest
@testable import DewCore

/// `RightPanelState` tests (the window frame is an
/// injected window-width closure) plus two-step open/close, persistence and extension-popup tests.
@MainActor
final class RightPanelTests: ShellTestCase {
  // MARK: - Helpers

  private var windowWidth: CGFloat?

  /// Pre-sets `sideViewType` via UserDefaults before constructing the panel.
  private func makePanel(windowWidth: CGFloat?, sideViewType: SideViewType = .home) -> RightPanelState {
    self.windowWidth = windowWidth
    testDefaults.set(sideViewType.rawValue, forKey: "sideViewType")
    return RightPanelState(defaults: testDefaults, scheduler: scheduler, windowWidth: { [unowned self] in self.windowWidth })
  }

  // MARK: - Width clamping (window constraint)

  func testWidthAboveWindowMaxIsClamped() {
    let panel = makePanel(windowWidth: 1000, sideViewType: .home) // max = 1000 * 0.4 = 400
    panel.width = 800
    XCTAssertEqual(panel.width, 400)
  }

  func testWidthAtWindowMaxIsAccepted() {
    let panel = makePanel(windowWidth: 1000, sideViewType: .home)
    panel.width = 400
    XCTAssertEqual(panel.width, 400)
  }

  // MARK: - Width clamping (minimum constraint)

  func testWidthBelowMinSnapsToZero() {
    let panel = makePanel(windowWidth: nil)
    panel.width = RightPanelState.minWidth - 1
    XCTAssertEqual(panel.width, 0)
  }

  func testWidthAtMinIsAccepted() {
    let panel = makePanel(windowWidth: nil)
    panel.width = RightPanelState.minWidth
    XCTAssertEqual(panel.width, RightPanelState.minWidth)
  }

  func testWidthNilWindowFrame_onlyMinConstraintApplies() {
    let panel = makePanel(windowWidth: nil)
    panel.width = 500
    XCTAssertEqual(panel.width, 500)
  }

  // MARK: - showing derived property

  func testShowing_trueAtMinWidth() {
    let panel = makePanel(windowWidth: nil)
    panel.width = RightPanelState.minWidth
    XCTAssertTrue(panel.showing)
  }

  func testShowing_falseWhenZero() {
    let panel = makePanel(windowWidth: nil)
    panel.width = 0
    XCTAssertFalse(panel.showing)
  }

  // MARK: - New: two-step open / close

  func testOpenSetsContentWidthFirstThenWidthAfter10ms() {
    let panel = makePanel(windowWidth: 1440)
    XCTAssertFalse(panel.showing)
    XCTAssertEqual(panel.contentWidth, 0)

    panel.showing = true
    XCTAssertEqual(panel.contentWidth, RightPanelState.initialWidth, "content leads")
    XCTAssertEqual(panel.width, 0)
    XCTAssertFalse(panel.showing)

    scheduler.advance(by: .milliseconds(9))
    XCTAssertEqual(panel.width, 0)

    scheduler.advance(by: .milliseconds(1))
    XCTAssertEqual(panel.width, RightPanelState.initialWidth)
    XCTAssertEqual(panel.contentWidth, RightPanelState.initialWidth)
    XCTAssertTrue(panel.showing)
  }

  func testCloseZeroesWidthAndCollapsesContentAfterAnimation() {
    let panel = makePanel(windowWidth: 1440)
    panel.width = 420

    panel.showing = false
    XCTAssertEqual(panel.width, 0)
    XCTAssertFalse(panel.showing)
    XCTAssertEqual(panel.contentWidth, 420, "content trails until the close animation completes")

    panel.closeAnimationDidComplete()
    XCTAssertEqual(panel.contentWidth, 0)

    panel.showing = true
    scheduler.advance(by: RightPanelState.openStepDelay)
    XCTAssertEqual(panel.width, 420, "reopens at the saved width")
  }

  func testReopenBeforeCloseAnimationCompletesKeepsContent() {
    let panel = makePanel(windowWidth: 1440)
    panel.width = 420
    panel.showing = false
    panel.showing = true
    scheduler.advance(by: RightPanelState.openStepDelay)

    panel.closeAnimationDidComplete()

    XCTAssertEqual(panel.contentWidth, 420)
    XCTAssertTrue(panel.showing)
  }

  func testCloseWithinOpenStepCancelsTheOpen() {
    let panel = makePanel(windowWidth: 1440)
    panel.showing = true
    panel.showing = false
    scheduler.advance(by: .milliseconds(100))

    XCTAssertFalse(panel.showing)
    XCTAssertEqual(panel.width, 0)
    XCTAssertEqual(panel.contentWidth, 0)
  }

  func testOpenClampsToWindowFraction() {
    let panel = makePanel(windowWidth: 1000, sideViewType: .downloadManager) // max = 220
    panel.showing = true
    XCTAssertEqual(panel.contentWidth, 220)
    scheduler.advance(by: RightPanelState.openStepDelay)
    XCTAssertEqual(panel.width, 220)
  }

  // MARK: - New: persistence

  func testPersistsNativeWidthAndShowing() {
    let panel = makePanel(windowWidth: nil)
    panel.width = 300
    XCTAssertTrue(testDefaults.object(forKey: "rightPanelWidth") is NSNumber)
    XCTAssertEqual(testDefaults.double(forKey: "rightPanelWidth"), 300)
    XCTAssertTrue(testDefaults.bool(forKey: "showRightPanel"))

    panel.width = 0
    XCTAssertFalse(testDefaults.bool(forKey: "showRightPanel"))
    XCTAssertEqual(testDefaults.double(forKey: "rightPanelWidth"), 300, "hidden width keeps the saved width")
  }

  func testRestoresOpenPanelFromDefaults() {
    testDefaults.set(350.0, forKey: "rightPanelWidth")
    testDefaults.set(true, forKey: "showRightPanel")
    let panel = makePanel(windowWidth: nil)
    XCTAssertEqual(panel.width, 350)
    XCTAssertEqual(panel.contentWidth, 350)
    XCTAssertTrue(panel.showing)
  }

  func testNarrowSideViewDoesNotShrinkSavedWidth() {
    let panel = makePanel(windowWidth: 1000, sideViewType: .downloadManager) // max = 220
    panel.width = 400
    XCTAssertEqual(panel.width, 220)
    XCTAssertEqual(panel.savedWidth, 400)

    panel.showing = false
    panel.sideViewType = .home
    panel.showing = true
    scheduler.advance(by: RightPanelState.openStepDelay)
    XCTAssertEqual(panel.width, 400)
  }

  func testSideViewTypePersistence_extensionPopupSavedAsExtensions() {
    let panel = makePanel(windowWidth: nil)
    panel.sideViewType = .downloadManager
    XCTAssertEqual(testDefaults.string(forKey: "sideViewType"), "downloadManager")

    panel.sideViewType = .modal(.extensionPopup(extensionID: "ext"))
    XCTAssertEqual(testDefaults.string(forKey: "sideViewType"), "extensions")

    panel.sideViewType = .modal(.other(screenName: "share"))
    XCTAssertEqual(RightPanelState(defaults: testDefaults, scheduler: scheduler).sideViewType, .home)
  }

  func testClosingExtensionPopupFallsBackToExtensions() {
    let panel = makePanel(windowWidth: nil)
    panel.width = 400
    panel.sideViewType = .modal(.extensionPopup(extensionID: "ext"))

    panel.showing = false

    XCTAssertEqual(panel.sideViewType, .extensions)
    XCTAssertFalse(panel.showing)
  }

  func testRubberBandAgainstWindowFraction() {
    let panel = makePanel(windowWidth: 1000) // max 400
    XCTAssertEqual(panel.maxWidth, 400)
    XCTAssertEqual(panel.rubberBandedWidth(350), 350)
    XCTAssertEqual(panel.rubberBandedWidth(500), 410, accuracy: 0.0001)
  }

  func testShowHoverDefaultsOff() {
    let panel = makePanel(windowWidth: nil)
    XCTAssertFalse(panel.showHover)
    panel.showHover = true
    XCTAssertTrue(panel.showHover)
    XCTAssertFalse(panel.showing, "hover mode does not open the panel by itself")
  }
}
