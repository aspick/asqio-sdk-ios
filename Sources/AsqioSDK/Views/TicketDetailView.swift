import SwiftUI

/// チケット詳細画面
public struct TicketDetailView: View {
    @StateObject private var viewModel: TicketDetailViewModel
    @State private var viewedAttachment: Attachment?
    @FocusState private var isInputFocused: Bool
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
                isFocused: $isInputFocused,
                imageDraft: allowsImageAttachments ? $viewModel.imageDraft : nil,
                isSending: viewModel.isSending,
                canSend: viewModel.canSend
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
        .guardsDraft(viewModel.hasDraft, isSending: viewModel.isSending, isFocused: isInputFocused)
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
        .reportsInputState(hasDraft: viewModel.hasDraft, isSending: viewModel.isSending)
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
            // メッセージを読み返せるように、下に引くか、メッセージの側を押すと、キーボードだけを閉じる
            .scrollDismissesKeyboard(.interactively)
            .onTapGesture { isInputFocused = false }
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

    /// 送れる状態か
    var canSend: Bool {
        !newMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSending && !imageDraft.isLoading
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
        guard canSend else { return }

        let text = newMessageText
        isSending = true

        do {
            let message = try await messageService.postMessage(
                ticketId: ticket.id,
                body: text.trimmingCharacters(in: .whitespacesAndNewlines),
                images: imageDraft.images
            )
            // 送ったばかりの画像を、ダウンロードし直さない
            if message.attachments.count == imageDraft.images.count {
                for (attachment, image) in zip(message.attachments, imageDraft.images) {
                    await attachmentLoader.store(image.data, for: attachment)
                }
            }
            messages.append(message)
            // 画像の送信には時間がかかる。待つ間に書き足した文は残し、送った文だけを消す
            if newMessageText.hasPrefix(text) {
                newMessageText = String(newMessageText.dropFirst(text.count).drop(while: \.isWhitespace))
            }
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
        let known = refreshedAttachments[attachment.id] ?? attachment
        do {
            return try await attachmentLoader.data(for: known)
        } catch is AttachmentLoader.URLExpired {
            // 待っている間に、ほかの画像のために取り直していたら、それを使う
            if refreshedAttachments[attachment.id]?.url ?? known.url == known.url {
                await refreshAttachments()
            }
            return try await attachmentLoader.data(for: refreshedAttachments[attachment.id] ?? known)
        }
    }

    /// 読み込み済みのメッセージの添付を取り直す。画像がいくつも並んでいても、同時に取り直すのは 1 回だけにする
    private func refreshAttachments() async {
        if let refreshTask { return await refreshTask.value }

        let task = Task {
            // あとから届いたメッセージの分だけページがずれるので、いちばん古いメッセージが出てくるまで取り直す
            let oldestId = messages.first?.id
            var page = 1
            while let result = try? await messageService.listMessages(
                ticketId: ticket.id,
                page: page,
                perPage: perPage
            ) {
                for attachment in result.messages.flatMap(\.attachments) {
                    refreshedAttachments[attachment.id] = attachment
                }
                if page >= result.meta.totalPages || result.messages.contains(where: { $0.id == oldestId }) { return }
                page += 1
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
