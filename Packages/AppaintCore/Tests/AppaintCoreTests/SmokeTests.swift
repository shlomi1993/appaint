import XCTest
@testable import AppaintCore

final class SmokeTests: XCTestCase {
    func testDefaultDocumentIsPaintSize() {
        let doc = Document()
        XCTAssertEqual(doc.size, PixelSize(width: 1152, height: 648))
        XCTAssertEqual(doc.layers.count, 1)
        XCTAssertEqual(doc.activeLayer.bitmap.color(at: 0, 0), .white)
    }
}
