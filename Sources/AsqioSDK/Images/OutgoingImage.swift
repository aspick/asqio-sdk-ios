import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// これから送る画像
///
/// 選ばれた画像を縮めて、新しい JPEG として書き出したもの。画素だけを引き継ぐので、
/// 位置情報や撮影日時、元のファイル名は残らない。
struct OutgoingImage: Identifiable, Sendable {
    /// 1 通に付けられる枚数
    static let maxCount = 4
    /// 1 枚の大きさの上限（サーバーの上限と同じ）
    static let maxByteSize = 5 * 1024 * 1024
    static let contentType = "image/jpeg"

    let id = UUID()
    let data: Data
    let thumbnail: CGImage

    /// 画像として読めないデータなら nil
    init?(source: Data) {
        guard let data = Self.jpeg(from: source),
              let thumbnail = ImageDecoder.image(from: data, maxPixelSize: 240) else { return nil }
        self.data = data
        self.thumbnail = thumbnail
    }

    /// 上限に収まるまで、画質、大きさの順に落とす
    private static func jpeg(from source: Data) -> Data? {
        for maxPixelSize in [3_000, 1_500] {
            guard let image = ImageDecoder.image(from: source, maxPixelSize: maxPixelSize) else { return nil }

            for quality in [0.9, 0.7, 0.5] {
                guard let data = encode(image, quality: quality) else { return nil }
                if data.count <= maxByteSize { return data }
            }
        }
        return nil
    }

    private static func encode(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        // 透過のある画像は、ImageIO が白い背景に重ねる
        let options = [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        CGImageDestinationAddImage(destination, image, options)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}

/// 送る前の、選んだ画像
struct ImageDraft {
    private(set) var images: [OutgoingImage] = []
    private var loadingId: UUID?

    var isLoading: Bool { loadingId != nil }
    var isEmpty: Bool { images.isEmpty && !isLoading }
    var remainingCount: Int { OutgoingImage.maxCount - images.count }

    mutating func append(_ image: OutgoingImage) {
        guard remainingCount > 0 else { return }
        images.append(image)
    }

    /// 読み込みを始める。戻り値は、途中で取りやめられていないかを `isLoading(_:)` で確かめるのに使う
    mutating func startLoading() -> UUID {
        let id = UUID()
        loadingId = id
        return id
    }

    func isLoading(_ id: UUID) -> Bool { loadingId == id }

    mutating func stopLoading() {
        loadingId = nil
    }

    mutating func remove(_ image: OutgoingImage) {
        images.removeAll { $0.id == image.id }
    }
}
