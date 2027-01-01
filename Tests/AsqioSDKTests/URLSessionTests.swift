import XCTest
@testable import AsqioSDK

final class URLSessionTests: XCTestCase {
    /// やりとりの文や JWT が、アプリの `URLCache` にも、ディスクにも残らない
    func testKeepsNothingOnDisk() throws {
        let cache = try XCTUnwrap(URLSession.asqio.configuration.urlCache)

        XCTAssertEqual(cache.diskCapacity, 0)
        XCTAssertFalse(cache === URLCache.shared)
    }
}
