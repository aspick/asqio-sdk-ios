import XCTest
@testable import AsqioSDK

@MainActor
final class AttachmentTests: XCTestCase {

    private let image = OutgoingImage(source: TestImages.make(width: 30, height: 20))!

    private func client(session: URLSession) -> APIClient {
        APIClient(
            baseURL: AsqioConfiguration.defaultBaseURL,
            tenantKey: "test-tenant",
            jwtProvider: { "test-jwt-token" },
            session: session
        )
    }

    private func client(handler: @escaping (URLRequest) -> StubServer.Response) -> APIClient {
        client(session: StubServer.session(handler: handler))
    }

    private func detailViewModel(client: APIClient, storage: URLSession = .shared) -> TicketDetailViewModel {
        TicketDetailViewModel(
            ticket: Ticket(
                id: "ticket-1",
                title: nil,
                context: nil,
                deviceInfo: nil,
                unread: false,
                createdAt: Date(timeIntervalSince1970: 0),
                updatedAt: Date(timeIntervalSince1970: 0)
            ),
            ticketService: TicketService(client: client),
            messageService: MessageService(client: client),
            attachmentLoader: AttachmentLoader(session: storage)
        )
    }

    private nonisolated static func messageJSON(id: String = "msg-1", attachments: String) -> String {
        """
        {
            "id": "\(id)", "sender_type": "operator", "sender_id": "op-1", "body": "画像です",
            "attachments": [\(attachments)], "created_at": "2024-01-15T11:00:00Z"
        }
        """
    }

    private nonisolated static func attachmentJSON(id: String, query: String) -> String {
        """
        {
            "id": "\(id)", "url": "https://storage.example.com/\(id)?\(query)", "expires_at": "2024-01-15T11:15:00Z",
            "content_type": "image/png", "byte_size": 1234, "filename": "画面.png", "width": 1206, "height": 2622
        }
        """
    }

    private nonisolated static func message(id: String = "msg-1", attachments: String) throws -> Message {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Message.self, from: Data(messageJSON(id: id, attachments: attachments).utf8))
    }

    // MARK: - 受け取る

    func testDecodesAttachments() throws {
        let attachment = try XCTUnwrap(
            Self.message(attachments: Self.attachmentJSON(id: "a", query: "sig=1&name=%E7%94%BB")).attachments.first
        )

        XCTAssertEqual(attachment.id, "a")
        XCTAssertEqual(attachment.url.absoluteString, "https://storage.example.com/a?sig=1&name=%E7%94%BB")
        XCTAssertEqual(attachment.expiresAt, Date(timeIntervalSince1970: 1_705_317_300))
        XCTAssertEqual(attachment.filename, "画面.png")
        XCTAssertEqual([attachment.width, attachment.height, attachment.byteSize], [1206, 2622, 1234])
    }

    func testLoadsImagesOnceAndWithoutTheUsersToken() async throws {
        let attachment = try Self.message(attachments: Self.attachmentJSON(id: "a", query: "sig=1")).attachments[0]
        let loader = AttachmentLoader(session: StubServer.session { _ in .init(body: Data("image".utf8)) })

        let first = try await loader.data(for: attachment)
        let second = try await loader.data(for: attachment)

        XCTAssertEqual([first, second], [Data("image".utf8), Data("image".utf8)])
        XCTAssertEqual(StubServer.requests.count, 1)
        XCTAssertNil(StubServer.requests[0].value(forHTTPHeaderField: "Authorization"))
        XCTAssertNil(StubServer.requests[0].value(forHTTPHeaderField: "X-Tenant-Key"))
    }

    func testFetchesMessagesAgainOnceWhenURLsHaveExpired() async throws {
        let attachments = { (query: String) in
            ["a", "b"].map { Self.attachmentJSON(id: $0, query: query) }.joined(separator: ",")
        }
        let session = StubServer.session { request in
            if request.url!.host == "storage.example.com" {
                return request.url!.query == "fresh" ? .init(body: Data("image".utf8)) : .init(status: 403)
            }
            let list = """
            {"messages": [\(Self.messageJSON(attachments: attachments("fresh")))],
             "meta": {"current_page": 1, "total_pages": 1, "total_count": 1, "per_page": 50}}
            """
            return .init(body: Data(list.utf8))
        }
        let viewModel = detailViewModel(client: client(session: session), storage: session)
        let expired = try Self.message(attachments: attachments("expired")).attachments

        async let first = viewModel.imageData(for: expired[0])
        async let second = viewModel.imageData(for: expired[1])
        let images = try await [first, second]

        XCTAssertEqual(images, [Data("image".utf8), Data("image".utf8)])
        XCTAssertEqual(StubServer.requests.filter { $0.url!.path.hasSuffix("/messages") }.count, 1)
    }

    /// 新しいメッセージが届くと、古いメッセージは次のページへずれる
    func testFetchesPagesUntilTheOldestLoadedMessageWhenURLsHaveExpired() async throws {
        let session = StubServer.session { request in
            if request.url!.host == "storage.example.com" {
                return request.url!.query == "fresh" ? .init(body: Data("image".utf8)) : .init(status: 403)
            }
            let isFirstPage = request.url!.query!.contains("page=1&")
            let message = isFirstPage
                ? Self.messageJSON(id: "new", attachments: "")
                : Self.messageJSON(id: "old", attachments: Self.attachmentJSON(id: "a", query: "fresh"))
            let list = """
            {"messages": [\(message)],
             "meta": {"current_page": \(isFirstPage ? 1 : 2), "total_pages": 3, "total_count": 3, "per_page": 1}}
            """
            return .init(body: Data(list.utf8))
        }
        let viewModel = detailViewModel(client: client(session: session), storage: session)
        let old = try Self.message(id: "old", attachments: Self.attachmentJSON(id: "a", query: "expired"))
        viewModel.messages = [old]

        let image = try await viewModel.imageData(for: old.attachments[0])

        XCTAssertEqual(image, Data("image".utf8))
        XCTAssertEqual(StubServer.requests.filter { $0.url!.path.hasSuffix("/messages") }.count, 2)
    }

    func testDoesNotFetchMessagesAgainWhenTheStorageIsDown() async throws {
        let session = StubServer.session { _ in .init(status: 503) }
        let viewModel = detailViewModel(client: client(session: session), storage: session)
        let attachment = try Self.message(attachments: Self.attachmentJSON(id: "a", query: "sig=1")).attachments[0]

        do {
            _ = try await viewModel.imageData(for: attachment)
            XCTFail("エラーになるはず")
        } catch {}

        XCTAssertEqual(StubServer.requests.count, 1)
    }

    // MARK: - 送る

    func testSendsImagesAsMultipart() throws {
        let endpoint = APIEndpoint.createTicket(
            message: "本文",
            title: "件名",
            topicId: "topic-1",
            context: ["items[0] \"A\"": "設定"],
            deviceInfo: .current(appVersion: "1.2.3"),
            images: [image, image]
        )

        let form = try XCTUnwrap(endpoint.multipartBody)
        let boundary = try XCTUnwrap(form.contentType.components(separatedBy: "boundary=").last)
        let text = String(decoding: form.data, as: UTF8.self)

        XCTAssertTrue(text.contains("name=\"message[body]\"\r\n\r\n本文\r\n--\(boundary)\r\n"))
        XCTAssertTrue(text.contains("name=\"title\"\r\n\r\n件名\r\n"))
        XCTAssertTrue(text.contains("name=\"topic_id\"\r\n\r\ntopic-1\r\n"))
        XCTAssertTrue(text.contains(#"name="context""# + "\r\n\r\n" + #"{"items[0] \"A\"":"設定"}"# + "\r\n"))
        XCTAssertTrue(text.contains("name=\"app_version\"\r\n\r\n1.2.3\r\n"))
        for name in ["image-1.jpg", "image-2.jpg"] {
            XCTAssertTrue(text.contains(
                "name=\"message[attachments][]\"; filename=\"\(name)\"\r\nContent-Type: image/jpeg\r\n\r\n"
            ))
        }
        XCTAssertNotNil(form.data.range(of: image.data))
        XCTAssertTrue(text.hasSuffix("\r\n--\(boundary)--\r\n"))
    }

    /// 画像がなければ、画像の添付に対応していないサーバーにも通る、これまでの形で送る
    func testSendsJSONWhenThereAreNoImages() async throws {
        let client = client { _ in .init(status: 500) }

        _ = try? await TicketService(client: client).createTicket(message: "本文")
        _ = try? await MessageService(client: client).postMessage(ticketId: "ticket-1", body: "返信")

        let requests = StubServer.requests
        XCTAssertEqual(requests.map { $0.value(forHTTPHeaderField: "Content-Type") }, ["application/json", "application/json"])
        let bodies = try requests.map {
            try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap($0.httpBody)) as? [String: Any])
        }
        XCTAssertEqual(bodies[0]["message"] as? String, "本文")
        XCTAssertEqual(bodies[1]["message"] as? [String: String], ["body": "返信"])
    }

    func testReplyKeepsImagesUntilTheyAreSent() async throws {
        var succeeds = false
        let viewModel = detailViewModel(client: client { _ in
            succeeds
                ? .init(status: 201, body: Data(Self.messageJSON(attachments: Self.attachmentJSON(id: "a", query: "sig=1")).utf8))
                : .init(status: 403, body: Data(#"{"error": "disabled", "code": "ATTACHMENTS_DISABLED"}"#.utf8))
        })
        viewModel.imageDraft.append(image)
        XCTAssertTrue(viewModel.hasDraft)

        // 本文がなければ送らない
        await viewModel.sendMessage()
        XCTAssertTrue(StubServer.requests.isEmpty)

        viewModel.newMessageText = "返信"
        await viewModel.sendMessage()
        XCTAssertEqual(viewModel.error?.localizedDescription, "現在、画像は送信できません。画像を外して送信してください")
        XCTAssertEqual(viewModel.newMessageText, "返信")
        XCTAssertEqual(viewModel.imageDraft.images.map(\.id), [image.id])

        succeeds = true
        await viewModel.sendMessage()
        XCTAssertFalse(viewModel.hasDraft)
        XCTAssertEqual(viewModel.messages.count, 1)
        XCTAssertNotNil(StubServer.requests.last?.httpBody?.range(of: image.data))

        // 送ったばかりの画像は、ダウンロードせずに表示する
        let requestCount = StubServer.requests.count
        let sent = try await viewModel.imageData(for: viewModel.messages[0].attachments[0])
        XCTAssertEqual(sent, image.data)
        XCTAssertEqual(StubServer.requests.count, requestCount)
    }

    func testKeepsOnlyTheTextTypedWhileSending() async throws {
        for (typed, expected) in [("返信", ""), ("返信\n", ""), ("返信 追加です", "追加です"), ("次の返信", "次の返信")] {
            var viewModel: TicketDetailViewModel!
            viewModel = detailViewModel(client: client { _ in
                DispatchQueue.main.sync { viewModel.newMessageText = typed }
                return .init(status: 201, body: Data(Self.messageJSON(attachments: "").utf8))
            })
            viewModel.newMessageText = "返信"

            await viewModel.sendMessage()

            XCTAssertEqual(viewModel.messages.count, 1)
            XCTAssertEqual(viewModel.newMessageText, expected)
        }
    }

    func testNewTicketCountsImagesAsDraftAndWaitsForLoading() {
        let viewModel = NewTicketViewModel(ticketService: TicketService(client: client { _ in .init() }))
        viewModel.imageDraft.append(image)
        XCTAssertTrue(viewModel.hasDraft)
        XCTAssertFalse(viewModel.canSubmit)

        viewModel.message = "本文"
        XCTAssertTrue(viewModel.canSubmit)

        let loading = viewModel.imageDraft.startLoading()
        XCTAssertTrue(viewModel.imageDraft.isLoading(loading))
        XCTAssertFalse(viewModel.canSubmit)

        // 読み込みを取りやめたら、すぐ送れる。取りやめた読み込みがあとで終わっても、画像は足さない
        viewModel.imageDraft.stopLoading()
        XCTAssertFalse(viewModel.imageDraft.isLoading(loading))
        XCTAssertTrue(viewModel.canSubmit)
    }
}
