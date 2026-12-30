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
