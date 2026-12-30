import Foundation

/// 添付画像を読み込み、画面を開いているあいだ覚えておく
actor AttachmentLoader {
    private let session: URLSession
    // URL は取得のたびに変わるので、添付の id で覚える
    private let cache = NSCache<NSString, NSData>()

    /// 既定では、画像を端末のディスクに残さない
    init(session: URLSession = URLSession(configuration: .ephemeral)) {
        self.session = session
        cache.totalCostLimit = 50 * 1024 * 1024
    }

    /// - Throws: URL の期限が切れているときなど、サーバーに断られたら `AsqioError.invalidResponse`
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
        guard let status = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(status) else {
            throw AsqioError.invalidResponse
        }

        cache.setObject(data as NSData, forKey: key, cost: data.count)
        return data
    }
}
