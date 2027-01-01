#if os(macOS)
import SwiftUI
import XCTest
@testable import AsqioSDK

@MainActor
final class InputStateTests: XCTestCase {
    private final class Model: ObservableObject {
        var disappearances = 0
        @Published var hasDraft = false
        @Published var isSending = false
        @Published var isShown = true
        @Published var tab = 0
        @Published var path = [0]
    }

    private struct Screen: View {
        @ObservedObject var model: Model

        var body: some View {
            if model.isShown {
                TabView(selection: $model.tab) {
                    NavigationStack(path: $model.path) {
                        Text("一覧").navigationDestination(for: Int.self) { _ in
                            Text("画面")
                                .reportsInputState(hasDraft: model.hasDraft, isSending: model.isSending)
                                .onDisappear { model.disappearances += 1 }
                        }
                    }
                    .tag(0)
                    Text("別のタブ").tag(1)
                }
            }
        }
    }

    private let model = Model()
    private var received: [AsqioInputState] = []
    private var window: NSWindow!
    private let hostingView = NSHostingView(rootView: AnyView(EmptyView()))

    private func show(onChange: @escaping (AsqioInputState) -> Void) {
        hostingView.rootView = AnyView(Screen(model: model).onAsqioInputStateChange(perform: onChange))
    }

    override func setUp() async throws {
        window = NSWindow(contentRect: .init(x: 0, y: 0, width: 100, height: 100), styleMask: [], backing: .buffered, defer: false)
        window.contentView = hostingView
        show { [unowned self] in received.append($0) }
        update { model.hasDraft = true }
        update { model.isSending = true }
    }

    /// 画面に反映されるのを待つ
    private func update(_ change: () -> Void) {
        change()
        window.contentView?.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date() + 0.05)
    }

    func testListReportsEmptyOnlyOnceWhenOpened() {
        let client = APIClient(
            baseURL: AsqioConfiguration.defaultBaseURL,
            tenantKey: "test-tenant",
            jwtProvider: { "test-jwt-token" },
            session: StubServer.session { _ in .init(status: 500) }
        )
        window.contentView = nil
        update {}
        received = []
        window.contentView = NSHostingView(
            rootView: TicketListView(ticketService: TicketService(client: client), messageService: MessageService(client: client))
                .onAsqioInputStateChange { [unowned self] in received.append($0) }
        )
        // 読み込みが終わって、中身が入れ替わるまで待つ
        for _ in 0..<5 { update {} }

        XCTAssertEqual(StubServer.requests.count, 1)
        XCTAssertEqual(received, [.empty])
    }

    func testEndsEmptyWhenSent() {
        update { model.hasDraft = false; model.isSending = false }

        XCTAssertEqual(received.suffix(3), [.editing, .sending, .empty])
    }

    func testReturnsToEditingWhenSendingFails() {
        update { model.isSending = false }

        XCTAssertEqual(received.suffix(3), [.editing, .sending, .editing])
    }

    func testEndsEmptyWhenClosedWhileSending() {
        update { model.isShown = false }

        XCTAssertEqual(received.suffix(3), [.editing, .sending, .empty])
    }

    func testCallsTheLatestAction() {
        var latest: [AsqioInputState] = []
        update { show { latest.append($0) } }
        XCTAssertEqual(latest, [])

        update { model.isShown = false }

        XCTAssertEqual(latest, [.empty])
        XCTAssertEqual(received.last, .sending)
    }

    func testStaysEmptyWhenSendingFailsAfterGoingBack() {
        update { model.path = [] }
        update { model.isSending = false }

        XCTAssertEqual(received.suffix(3), [.editing, .sending, .empty])
    }

    func testKeepsStateWhileHidden() {
        update { model.isSending = false }
        update { model.tab = 1 }

        XCTAssertEqual(model.disappearances, 1)
        XCTAssertEqual(received.last, .editing)

        update { model.tab = 0 }
        update { model.isShown = false }

        XCTAssertEqual(received.last, .empty)
    }
}
#endif
