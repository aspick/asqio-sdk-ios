import Foundation

/// メッセージの送信者タイプ
public enum SenderType: String, Codable, Sendable {
    case user
    case `operator`
}

/// スレッド内のメッセージ
public struct Message: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let senderType: SenderType
    public let senderId: String
    public let body: String
    /// 添付された画像（送った順）
    public let attachments: [Attachment]
    public let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case senderType = "sender_type"
        case senderId = "sender_id"
        case body
        case attachments
        case createdAt = "created_at"
    }

    public init(
        id: String,
        senderType: SenderType,
        senderId: String,
        body: String,
        attachments: [Attachment] = [],
        createdAt: Date
    ) {
        self.id = id
        self.senderType = senderType
        self.senderId = senderId
        self.body = body
        self.attachments = attachments
        self.createdAt = createdAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        senderType = try container.decode(SenderType.self, forKey: .senderType)
        senderId = try container.decode(String.self, forKey: .senderId)
        body = try container.decode(String.self, forKey: .body)
        // 画像の添付に対応していないサーバーは返さない
        attachments = try container.decodeIfPresent([Attachment].self, forKey: .attachments) ?? []
        createdAt = try container.decode(Date.self, forKey: .createdAt)
    }
}
