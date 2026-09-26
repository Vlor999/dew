import XCTest
@testable import DewCore

final class ContractTests: XCTestCase {
  func testRGBARoundTrip() {
    let c = RGBA(r: 0.5, g: 0.25, b: 1, a: 1)
    XCTAssertEqual(c.nsColor.redComponent, 0.5, accuracy: 0.001)
  }
}
