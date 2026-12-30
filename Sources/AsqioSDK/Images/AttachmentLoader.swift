import Foundation

/// 添付画像を読み込み、画面を開いているあいだ覚えておく
actor AttachmentLoader {
    /// URL の期限が切れている。メッセージを取り直すと、新しい URL を受け取れる
    struct URLExpired: Error {}

    /// 画像を端末のディスクに残さない
    private static let session = URLSession(configuration: .ephemeral)

    private let session: URLSession
    // URL は取得のたびに変わるので、添付の id で覚える
    private let cache = NSCache<NSString, NSData>()

    init(session: URLSession = AttachmentLoader.session) {
        self.session = session
        cache.totalCostLimit = 50 * 1024 * 1024
    }

    /// - Throws: URL の期限が切れていたら `URLExpired`、それ以外は `AsqioError`
    func data(for attachment: Attachment) async throws -> Data {
        let key = attachment.id as NSString
        if let cached = cache.object(forKey: key) { return cached as Data }

        let data: Data, response: URLResponse
        do {
            // URL に署名が含まれている。保存先は asqio のサーバーではないので、JWT は付けない
            (data, response) = try await session.data(from: attachment.url)
        } catch {
            throw AsqioError.networkError(error)
        }
        switch (response as? HTTPURLResponse)?.statusCode {
        case .some(200..<300): break
        case 403: throw URLExpired()
        default: throw AsqioError.invalidResponse
        }

        store(data, for: attachment)
        return data
    }

    /// 手元にある画像を覚えておき、ダウンロードを省く
    func store(_ data: Data, for attachment: Attachment) {
        cache.setObject(data as NSData, forKey: attachment.id as NSString, cost: data.count)
    }
}
