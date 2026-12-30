import ImageIO
import XCTest
@testable import AsqioSDK

final class OutgoingImageTests: XCTestCase {

    func testRemovesLocationAndAppliesOrientation() throws {
        // 横長の画素に「右に 90 度回して表示する」という印が付いた、位置情報入りの写真
        let source = TestImages.make(width: 400, height: 300, type: .jpeg, properties: [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 35.0, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 139.0, kCGImagePropertyGPSLongitudeRef: "E"
            ],
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2024:01:15 10:30:00"]
        ])
        XCTAssertNotNil(TestImages.properties(of: source)[kCGImagePropertyGPSDictionary])

        let properties = TestImages.properties(of: try XCTUnwrap(OutgoingImage(source: source)).data)

        XCTAssertNil(properties[kCGImagePropertyGPSDictionary])
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        XCTAssertNil(exif?[kCGImagePropertyExifDateTimeOriginal])
        XCTAssertEqual(properties[kCGImagePropertyOrientation] as? Int ?? 1, 1)
        XCTAssertEqual(properties[kCGImagePropertyPixelWidth] as? Int, 300)
        XCTAssertEqual(properties[kCGImagePropertyPixelHeight] as? Int, 400)
    }

    func testConvertsToJPEGAndShrinksOnlyLargeImages() throws {
        for (source, size) in [
            (TestImages.make(width: 1206, height: 2622, type: .png), [1206, 2622]),
            (TestImages.make(width: 4000, height: 2000, type: .heic), [3000, 1500])
        ] {
            let data = try XCTUnwrap(OutgoingImage(source: source)).data
            let properties = TestImages.properties(of: data)

            XCTAssertEqual(TestImages.type(of: data), "public.jpeg")
            XCTAssertEqual(
                [kCGImagePropertyPixelWidth, kCGImagePropertyPixelHeight].map { properties[$0] as? Int },
                size
            )
        }
    }

    func testKeepsHardToCompressImagesWithinTheLimit() throws {
        let image = try XCTUnwrap(OutgoingImage(source: TestImages.noise(width: 3000, height: 3000)))

        XCTAssertLessThanOrEqual(image.data.count, OutgoingImage.maxByteSize)
    }

    func testPutsTransparentImagesOnWhite() throws {
        let image = try XCTUnwrap(OutgoingImage(source: TestImages.make(width: 20, height: 20)))

        XCTAssertEqual(TestImages.topLeftPixel(of: image.data), [255, 255, 255])
    }

    func testRejectsDataThatIsNotAnImage() {
        XCTAssertNil(OutgoingImage(source: Data("not an image".utf8)))
        XCTAssertNil(OutgoingImage(source: Data()))
    }

    func testDraftHoldsUpToFourImages() throws {
        let images = try (0..<5).map { _ in
            try XCTUnwrap(OutgoingImage(source: TestImages.make(width: 10, height: 10)))
        }
        var draft = ImageDraft()
        XCTAssertTrue(draft.isEmpty)

        images.forEach { draft.append($0) }
        XCTAssertEqual(draft.images.map(\.id), images.prefix(4).map(\.id))
        XCTAssertEqual(draft.remainingCount, 0)

        draft.remove(images[1])
        XCTAssertEqual(draft.images.map(\.id), [0, 2, 3].map { images[$0].id })
    }
}
