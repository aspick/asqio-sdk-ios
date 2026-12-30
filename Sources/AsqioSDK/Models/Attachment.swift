import Foundation

/// メッセージに添付された画像
public struct Attachment: Identifiable, Codable, Sendable, Equatable {
    public let id: String

    /// 画像の URL。`expiresAt` を過ぎると使えないので、保存せず、メッセージを取得し直す
    ///
    /// 取得のたびに変わるので、同じ画像かどうかは `id` で見分ける。
    public let url: URL
    public let expiresAt: Date

    public let contentType: String
    public let byteSize: Int
    public let filename: String
    public let width: Int
    public let height: Int

    enum CodingKeys: String, CodingKey {
        case id
        case url
        case expiresAt = "expires_at"
        case contentType = "content_type"
        case byteSize = "byte_size"
        case filename
        case width
        case height
    }

    public init(
        id: String,
        url: URL,
        expiresAt: Date,
        contentType: String,
        byteSize: Int,
        filename: String,
        width: Int,
        height: Int
    ) {
        self.id = id
        self.url = url
        self.expiresAt = expiresAt
        self.contentType = contentType
        self.byteSize = byteSize
        self.filename = filename
        self.width = width
        self.height = height
    }
}
