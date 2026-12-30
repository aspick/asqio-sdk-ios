import SwiftUI

/// チケット詳細画面
public struct TicketDetailView: View {
    @StateObject private var viewModel: TicketDetailViewModel
    @State private var viewedAttachment: Attachment?
    private let allowsImageAttachments: Bool
    private let onRead: (() -> Void)?

    /// チケット詳細画面を作成
    /// - Parameters:
    ///   - ticket: 表示するチケット
    ///   - ticketService: チケットサービス
    ///   - messageService: メッセージサービス
    ///   - allowsImageAttachments: 画像を付けて送れるようにするか。テナントで画像の添付が有効なときに true にする
    ///   - onRead: 既読化完了時のコールバック
    public init(
        ticket: Ticket,
        ticketService: TicketService,
        messageService: MessageService,
        allowsImageAttachments: Bool = false,
        onRead: (() -> Void)? = nil
    ) {
        self._viewModel = StateObject(
            wrappedValue: TicketDetailViewModel(
                ticket: ticket,
                ticketService: ticketService,
                messageService: messageService
            )
        )
        self.allowsImageAttachments = allowsImageAttachments
        self.onRead = onRead
    }

    public var body: some View {
        VStack(spacing: 0) {
            messageList

            Divider()

            MessageInputView(
                text: $viewModel.newMessageText,
                imageDraft: allowsImageAttachments ? $viewModel.imageDraft : nil,
                isSending: viewModel.isSending
            ) {
                Task {
                    await viewModel.sendMessage()
                }
            }
        }
        .navigationTitle(viewModel.ticket.title ?? "お問い合わせ")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .guardsDraft(viewModel.hasDraft, isSending: viewModel.isSending)
        .task {
            await viewModel.loadMessages()
            await viewModel.markAsRead()
            onRead?()
        }
        .attachmentViewer($viewedAttachment, load: viewModel.imageData)
        .alert("エラー", isPresented: $viewModel.showError) {
            Button("OK", role: .cancel) {}
        } message: {
            if let error = viewModel.error {
                Text(error.localizedDescription)
            }
        }
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    if viewModel.hasMore {
                        Button("以前のメッセージを読み込む") {
                            Task {
                                await viewModel.loadMore()
                            }
                        }
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.top)
                    }

                    ForEach(viewModel.messages) { message in
                        MessageBubbleView(message: message, loadImage: viewModel.imageData) { attachment in
                            viewedAttachment = attachment
                        }
                            .id(message.id)
                    }
                }
                .padding(.vertical)
            }
            .onChange(of: viewModel.messages.count) { _ in
                if let lastMessage = viewModel.messages.last {
                    withAnimation {
                        proxy.scrollTo(lastMessage.id, anchor: .bottom)
                    }
                }
            }
        }
    }
}

// MARK: - ViewModel

@MainActor
final class TicketDetailViewModel: ObservableObject {
    @Published var ticket: Ticket
    @Published var messages: [Message] = []
    @Published var newMessageText = ""
    @Published var imageDraft = ImageDraft()
    @Published var isLoading = false
    @Published var isSending = false
    @Published var error: AsqioError?
    @Published var showError = false
    @Published var hasMore = false

    private let ticketService: TicketService
    private let messageService: MessageService
    private let attachmentLoader: AttachmentLoader
    /// 取り直した添付。最初に受け取った URL は 15 分で切れるので、あればこちらを使う
    private var refreshedAttachments: [String: Attachment] = [:]
    private var refreshTask: Task<Void, Never>?
    private var currentPage = 1
    private let perPage = 50

    /// 返信欄に書きかけの文があるか、画像を選んでいるか
    var hasDraft: Bool {
        !newMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !imageDraft.isEmpty
    }

    init(
        ticket: Ticket,
        ticketService: TicketService,
        messageService: MessageService,
        attachmentLoader: AttachmentLoader = AttachmentLoader()
    ) {
        self.ticket = ticket
        self.ticketService = ticketService
        self.messageService = messageService
        self.attachmentLoader = attachmentLoader

        // チケットにメッセージが含まれている場合は初期表示
        if let ticketMessages = ticket.messages {
            self.messages = ticketMessages
        }
    }

    func loadMessages() async {
        guard !isLoading else { return }

        isLoading = true

        do {
            let result = try await messageService.listMessages(
                ticketId: ticket.id,
                page: 1,
                perPage: perPage
            )
            messages = result.messages.reversed()
            currentPage = 1
            hasMore = result.meta.currentPage < result.meta.totalPages
        } catch let asqioError as AsqioError {
            error = asqioError
            showError = true
        } catch {
            self.error = .networkError(error)
            showError = true
        }

        isLoading = false
    }

    func loadMore() async {
        guard !isLoading, hasMore else { return }

        isLoading = true

        do {
            let nextPage = currentPage + 1
            let result = try await messageService.listMessages(
                ticketId: ticket.id,
                page: nextPage,
                perPage: perPage
            )
            let newMessages = result.messages.reversed()
            messages.insert(contentsOf: newMessages, at: 0)
            currentPage = nextPage
            hasMore = result.meta.currentPage < result.meta.totalPages
        } catch {
            // ページネーションエラーは静かに無視
        }

        isLoading = false
    }

    func sendMessage() async {
        let body = newMessageText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, !isSending, !imageDraft.isLoading else { return }

        isSending = true

        do {
            let message = try await messageService.postMessage(
                ticketId: ticket.id,
                body: body,
                images: imageDraft.images
            )
            messages.append(message)
            newMessageText = ""
            imageDraft = ImageDraft()
        } catch let asqioError as AsqioError {
            error = asqioError
            showError = true
        } catch {
            self.error = .networkError(error)
            showError = true
        }

        isSending = false
    }

    /// 添付画像のデータを返す。URL の期限が切れていたら、メッセージを取り直して 1 回だけやり直す
    func imageData(for attachment: Attachment) async throws -> Data {
        do {
            return try await attachmentLoader.data(for: refreshedAttachments[attachment.id] ?? attachment)
        } catch AsqioError.invalidResponse {
            await refreshAttachments()
            guard let refreshed = refreshedAttachments[attachment.id] else { throw AsqioError.invalidResponse }
            return try await attachmentLoader.data(for: refreshed)
        }
    }

    /// 読み込み済みのページの添付を取り直す。画像がいくつも並んでいても、同時に取り直すのは 1 回だけにする
    private func refreshAttachments() async {
        if let refreshTask { return await refreshTask.value }

        let task = Task {
            for page in 1...currentPage {
                guard let result = try? await messageService.listMessages(
                    ticketId: ticket.id,
                    page: page,
                    perPage: perPage
                ) else { return }

                for attachment in result.messages.flatMap(\.attachments) {
                    refreshedAttachments[attachment.id] = attachment
                }
            }
        }
        refreshTask = task
        await task.value
        refreshTask = nil
    }

    func markAsRead() async {
        do {
            try await ticketService.markAsRead(ticketId: ticket.id)
        } catch {
            // 既読エラーは静かに無視
        }
    }
}
