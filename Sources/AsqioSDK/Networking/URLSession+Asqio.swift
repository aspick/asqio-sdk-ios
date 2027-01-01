import Foundation

extension URLSession {
    /// SDK の通信に使う。やりとりの文、画像、JWT を、端末のディスクに残さない
    ///
    /// `URLSession.shared` を使うと、応答と、リクエストのヘッダー (JWT) が、アプリの `URLCache` に保存される。
    static let asqio = URLSession(configuration: .ephemeral)
}
