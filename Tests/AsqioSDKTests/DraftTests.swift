import XCTest
@testable import AsqioSDK

@MainActor
final class DraftTests: XCTestCase {

    private let client = APIClient(
        baseURL: AsqioConfiguration.defaultBaseURL,
        tenantKey: "test-tenant",
        jwtProvider: { "test-jwt-token" }
    )

    func testNewTicketHasDraftWhenTitleOrMessageIsWritten() {
        let viewModel = NewTicketViewModel(ticketService: TicketService(client: client))
        XCTAssertFalse(viewModel.hasDraft)

        viewModel.title = "件名"
        XCTAssertTrue(viewModel.hasDraft)

        viewModel.title = ""
        viewModel.message = "本文"
        XCTAssertTrue(viewModel.hasDraft)
    }

    func testNewTicketHasNoDraftWhenOnlyBlankOrTopicIsSet() {
        let viewModel = NewTicketViewModel(ticketService: TicketService(client: client))
        viewModel.title = " "
        viewModel.message = "\n　"
        viewModel.selectedTopicId = "topic-1"

        XCTAssertFalse(viewModel.hasDraft)
    }

    func testNewTicketHasNoDraftWhenSendingEnds() async {
        let json = #"{"id": "ticket-1", "unread": false, "created_at": "2024-01-15T11:00:00Z", "updated_at": "2024-01-15T11:00:00Z"}"#
        for (status, hasDraft) in [(201, false), (500, true)] {
            let client = APIClient(
                baseURL: AsqioConfiguration.defaultBaseURL,
                tenantKey: "test-tenant",
                jwtProvider: { "test-jwt-token" },
                session: StubServer.session { _ in .init(status: status, body: Data(json.utf8)) }
            )
            let viewModel = NewTicketViewModel(ticketService: TicketService(client: client))
            viewModel.title = "件名"
            viewModel.message = "本文"
            var drafts: [Bool] = []
            let sending = viewModel.$isSubmitting.dropFirst().sink { _ in drafts.append(viewModel.hasDraft) }

            let ticket = await viewModel.createTicket(context: nil)
            sending.cancel()

            XCTAssertEqual(ticket != nil, status == 201)
            XCTAssertEqual(drafts, [true, hasDraft])
        }
    }

    func testReplyHasDraftOnlyWhenTextIsWritten() {
        let ticket = Ticket(
            id: "ticket-1",
            title: nil,
            topic: nil,
            context: nil,
            deviceInfo: nil,
            unread: false,
            createdAt: Date(timeIntervalSince1970: 0),
            updatedAt: Date(timeIntervalSince1970: 0),
            messages: nil
        )
        let viewModel = TicketDetailViewModel(
            ticket: ticket,
            ticketService: TicketService(client: client),
            messageService: MessageService(client: client)
        )
        XCTAssertFalse(viewModel.hasDraft)

        viewModel.newMessageText = " \n"
        XCTAssertFalse(viewModel.hasDraft)

        viewModel.newMessageText = "返信"
        XCTAssertTrue(viewModel.hasDraft)
    }
}
