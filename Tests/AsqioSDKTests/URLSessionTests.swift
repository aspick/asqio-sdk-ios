import XCTest
@testable import AsqioSDK

final class URLSessionTests: XCTestCase {
    func testKeepsNothingOnDisk() {
        XCTAssertEqual(URLSession.asqio.configuration.urlCache?.diskCapacity, 0)
    }
}
