import Foundation

/// 通信の代わりに、決めた応答を返す
final class StubServer: URLProtocol {
    struct Response {
        var status = 200
        var body = Data()
    }

    private static let lock = NSLock()
    private static var handler: ((URLRequest) -> Response)?
    private static var recorded: [URLRequest] = []

    /// 届いたリクエスト（届いた順）
    static var requests: [URLRequest] { lock.withLock { recorded } }

    static func session(handler: @escaping (URLRequest) -> Response) -> URLSession {
        lock.withLock {
            self.handler = handler
            recorded = []
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubServer.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        var request = request
        // URLSession は、ボディをストリームに変えて渡してくる
        if let stream = request.httpBodyStream {
            request.httpBody = Data(reading: stream)
        }
        let handler = Self.lock.withLock {
            Self.recorded.append(request)
            return Self.handler!
        }

        let response = handler(request)
        client?.urlProtocol(
            self,
            didReceive: HTTPURLResponse(url: request.url!, statusCode: response.status, httpVersion: nil, headerFields: nil)!,
            cacheStoragePolicy: .notAllowed
        )
        client?.urlProtocol(self, didLoad: response.body)
        client?.urlProtocolDidFinishLoading(self)
    }
}

private extension Data {
    init(reading stream: InputStream) {
        self.init()
        stream.open()
        defer { stream.close() }
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
            append(buffer, count: count)
        }
    }
}
