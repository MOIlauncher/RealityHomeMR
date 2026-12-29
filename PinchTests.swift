import XCTest
@testable import RealityHomeMR

final class PinchTests: XCTestCase {
    func testHoldAndRelease() {
        var d = PinchDetector()
        XCTAssertEqual(d.update(ratio: 0.2, time: 0, hold: 0.2), .none)
        XCTAssertEqual(d.update(ratio: 0.2, time: 0.3, hold: 0.2), .began)
        XCTAssertEqual(d.update(ratio: 0.5, time: 0.4, hold: 0.2), .moved)
        XCTAssertEqual(d.update(ratio: nil, time: 0.5, hold: 0.2), .ended)
    }
}
