import XCTest
@testable import DewCore

/// Window regions (1440×900 window, sidebar 315).
final class ShellGeometryTests: XCTestCase {
  private let size = CGSize(width: 1440, height: 900)

  func testDockedSidebarDockedTopBar_A() {
    let g = ShellGeometry(.init(windowSize: size, sidebarWidth: 315, sidebarDocked: true, sidebarVisible: true))
    XCTAssertEqual(g.mainHole, CGRect(x: 315, y: 48, width: 1440 - 315 - 8, height: 900 - 48 - 8))
    XCTAssertEqual(g.mainContent, g.mainHole)
    XCTAssertEqual(g.sidebar, CGRect(x: 0, y: 48, width: 315, height: 852))
    XCTAssertEqual(g.topBarLeftSegmentWidth, 315)
    XCTAssertEqual(g.handle.minX, 1440 - 8 + 2, "handle lives in the right margin gutter when the split is closed")
    XCTAssertEqual(g.cornerRadius, 8)
  }

  func testFloatingHidden_B() {
    let g = ShellGeometry(.init(windowSize: size, sidebarWidth: 315, sidebarDocked: false, sidebarVisible: false))
    XCTAssertEqual(g.mainHole.minX, 8)
    XCTAssertEqual(g.mainContent.minX, 8)
    XCTAssertNil(g.topBarLeftSegmentWidth)
  }

  func testFloatingRevealed_C_pageNotResized() {
    let g = ShellGeometry(.init(windowSize: size, sidebarWidth: 315, sidebarDocked: false, sidebarVisible: true))
    XCTAssertEqual(g.mainHole.minX, 315, "hole shrinks behind the overlaying sidebar")
    XCTAssertEqual(g.mainContent.minX, 8, "…but the page keeps its frame")
    XCTAssertEqual(g.mainContent.width, 1440 - 16)
  }

  func testFocusMode_D_floatingTopBar() {
    let hidden = ShellGeometry(.init(windowSize: size, sidebarWidth: 315, sidebarDocked: false, sidebarVisible: false,
                                     topBarDocked: false, topBarVisible: false))
    XCTAssertEqual(hidden.mainHole, CGRect(x: 8, y: 8, width: 1424, height: 884))
    let revealed = ShellGeometry(.init(windowSize: size, sidebarWidth: 315, sidebarDocked: false, sidebarVisible: false,
                                       topBarDocked: false, topBarVisible: true))
    XCTAssertEqual(revealed.mainHole.minY, 48)
    XCTAssertEqual(revealed.mainContent.minY, 8, "revealed floating top bar overlays the page")
  }

  func testEdgeToEdge_F() {
    let g = ShellGeometry(.init(windowSize: size, sidebarWidth: 315, sidebarDocked: false, sidebarVisible: false,
                                topBarDocked: false, topBarVisible: false, edgeToEdge: true))
    XCTAssertEqual(g.mainHole, CGRect(origin: .zero, size: size))
    XCTAssertEqual(g.cornerRadius, 0)
  }

  func testSplitScreen_H() {
    let g = ShellGeometry(.init(windowSize: size, sidebarWidth: 315, sidebarDocked: true, sidebarVisible: true, rightPanelWidth: 400))
    XCTAssertEqual(g.mainHole.maxX, 1440 - 400 - 8, "8 pt handle column between the cards")
    XCTAssertEqual(g.sideHole, CGRect(x: 1040, y: 48, width: 392, height: 844))
    XCTAssertEqual(g.handle, CGRect(x: 1034, y: g.mainHole.midY - 20, width: 4, height: 40))
  }

  func testSplitHoverOverlay_mainNotShrunk() {
    let g = ShellGeometry(.init(windowSize: size, sidebarWidth: 315, sidebarDocked: true, sidebarVisible: true, rightPanelWidth: 400,
                                rightPanelOverlay: true))
    XCTAssertEqual(g.mainHole.maxX, 1440 - 8)
    XCTAssertNotNil(g.sideHole)
  }

  func testMenuBarShift() {
    let g = ShellGeometry(.init(windowSize: size, sidebarWidth: 315, sidebarDocked: true, sidebarVisible: true, topBarShift: 30))
    XCTAssertEqual(g.topBar.minY, 30)
    XCTAssertEqual(g.mainHole.minY, 78)
  }
}
