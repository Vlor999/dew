@testable import DewCore
import XCTest

final class SpaceStripScrollTests: XCTestCase {
  /// 12 cells of 35 in a line 5 cells wide (175): 245 to scroll.
  private func line(count: Int = 12, cells: Int = 5) -> SpaceStripScroll {
    SpaceStripScroll(pitch: 35, count: count, width: CGFloat(cells) * 35)
  }

  func testWhileTheyFitTheLineIsCentredAndNeverScrolls() {
    var s = line(count: 3)
    XCTAssertFalse(s.overflows)
    XCTAssertEqual(s.contentX, 35)
    s.drag(by: -100)
    s.step(1)
    s.centre(on: 2)
    XCTAssertEqual(s.offset, 0)
    XCTAssertFalse(s.fadesLeading || s.fadesTrailing)
  }

  func testEdgesFadeOnlyWithMorePastThem() {
    var s = line()
    XCTAssertFalse(s.fadesLeading)
    XCTAssertTrue(s.fadesTrailing)
    s.settle(at: s.maxOffset)
    XCTAssertTrue(s.fadesLeading)
    XCTAssertFalse(s.fadesTrailing)
  }

  func testCentringStaysWithinTheEndsAndOnAWholeCell() {
    var s = line()
    s.centre(on: 0)
    XCTAssertEqual(s.offset, 0)
    s.centre(on: 6)
    XCTAssertEqual(s.offset, 140, "cell 6 in the middle: 6.5 × 35 − 87.5 = 140, already whole")
    s.centre(on: 11)
    XCTAssertEqual(s.offset, 245, "the last cell: the end, not past it")
    s.centre(on: 5)
    XCTAssertEqual(s.offset.truncatingRemainder(dividingBy: 35), 0)
  }

  func testAWheelTickMovesOneWholeCell() {
    var s = line()
    s.step(1)
    XCTAssertEqual(s.offset, 35)
    s.step(-1)
    s.step(-1)
    XCTAssertEqual(s.offset, 0, "not past the start")
  }

  func testFingersMoveFreelyAndSettleOnTheNearestCell() {
    var s = line()
    s.drag(by: -50)
    XCTAssertEqual(s.offset, 50)
    s.settle(at: s.offset)
    XCTAssertEqual(s.offset, 35)
    s.drag(by: 1000)
    XCTAssertEqual(s.offset, 0)
  }

  func testASwipeFollowsFromItsCellTowardItsTarget() {
    var s = line()
    s.centre(on: 6)
    s.follow(from: 6, toward: 7, progress: 0.5)
    XCTAssertEqual(s.offset, 157.5)
    s.follow(from: 6, toward: 7, progress: 1)
    XCTAssertEqual(s.offset, 175)
    // A target past a cell another window shows (the swipe skips it): the line goes there, not one cell on.
    s.follow(from: 6, toward: 8, progress: 1)
    XCTAssertEqual(s.offset, 210)
  }

  func testAResizeKeepsTheOffsetWithinTheEnds() {
    var s = line()
    s.settle(at: 245)
    s.resize(count: 12, width: 7 * 35)
    XCTAssertEqual(s.offset, 175)
    s.resize(count: 4, width: 7 * 35)
    XCTAssertEqual(s.offset, 0)
  }

  func testShowsOnlyWholeCellsInView() {
    var s = line()
    s.settle(at: 70)
    XCTAssertFalse(s.shows(1))
    XCTAssertTrue(s.shows(2))
    XCTAssertTrue(s.shows(6))
    XCTAssertFalse(s.shows(7))
  }

  func testCellsFittingARoom() {
    XCTAssertEqual(SpaceStripScroll.cells(fitting: 34, pitch: 35), 0)
    XCTAssertEqual(SpaceStripScroll.cells(fitting: 106, pitch: 35), 3)
  }
}
