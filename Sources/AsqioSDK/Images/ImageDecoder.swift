import CoreGraphics
import Foundation
import ImageIO

enum ImageDecoder {
    /// 画面を止めないよう、呼び出し元のスレッドの外で読む
    static func decode(_ data: Data, maxPixelSize: Int) async -> CGImage? {
        image(from: data, maxPixelSize: maxPixelSize)
    }

    /// 長い辺が maxPixelSize に収まる大きさで画像を読む（小さい画像は、そのままの大きさ）
    ///
    /// 撮影の向きは画素に反映する。元の大きさのまま展開しないので、大きな写真でもメモリを使いすぎない。
    static func image(from data: Data, maxPixelSize: Int) -> CGImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }

        return CGImageSourceCreateThumbnailAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ] as CFDictionary)
    }
}
