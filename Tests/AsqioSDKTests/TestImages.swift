import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// テスト用の画像。ファイルは持たず、その場で作る
enum TestImages {
    static func make(
        width: Int,
        height: Int,
        type: UTType = .png,
        properties: [CFString: Any] = [:],
        draw: (CGContext) -> Void = { _ in }
    ) -> Data {
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        draw(context)

        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, properties as CFDictionary)
        precondition(CGImageDestinationFinalize(destination))
        return data as Data
    }

    /// どの画素もばらばらで、圧縮しても小さくならない画像
    static func noise(width: Int, height: Int) -> Data {
        make(width: width, height: height) { context in
            var random = SystemRandomNumberGenerator()
            let words = context.data!.assumingMemoryBound(to: UInt32.self)
            for index in 0..<(context.bytesPerRow / 4 * height) {
                words[index] = UInt32.random(in: .min ... .max, using: &random) | 0xFF00_0000
            }
        }
    }

    static func properties(of data: Data) -> [CFString: Any] {
        let source = CGImageSourceCreateWithData(data as CFData, nil)!
        return CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as! [CFString: Any]
    }

    static func type(of data: Data) -> String? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap(CGImageSourceGetType) as String?
    }

    /// 左上の画素の色 (RGB)
    static func topLeftPixel(of data: Data) -> [UInt8] {
        let image = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithData(data as CFData, nil)!, 0, nil)!
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(
            data: &pixel,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.draw(image, in: CGRect(x: 0, y: 1 - image.height, width: image.width, height: image.height))
        return Array(pixel.prefix(3))
    }
}
