import SwiftUI

/// 新規チケット作成画面
public struct NewTicketView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel: NewTicketViewModel
    private let context: [String: String]?
    private let allowsImageAttachments: Bool
    private let onCreated: ((Ticket) -> Void)?

    @FocusState private var isMessageFocused: Bool

    private var overlayBackgroundColor: Color {
        #if os(iOS)
        Color(.systemBackground)
        #else
        Color.white
        #endif
    }

    /// 新規チケット作成画面を作成
    /// - Parameters:
    ///   - ticketService: チケットサービス
    ///   - context: チケットに付与するコンテキスト
    ///   - allowsImageAttachments: 画像を付けて送れるようにするか。テナントで画像の添付が有効なときに true にする
    ///   - onCreated: チケット作成完了時のコールバック
    public init(
        ticketService: TicketService,
        context: [String: String]? = nil,
        allowsImageAttachments: Bool = false,
        onCreated: ((Ticket) -> Void)? = nil
    ) {
        self._viewModel = StateObject(wrappedValue: NewTicketViewModel(ticketService: ticketService))
        self.context = context
        self.allowsImageAttachments = allowsImageAttachments
        self.onCreated = onCreated
    }

    public var body: some View {
        VStack(spacing: 0) {
            Form {
                if !viewModel.topics.isEmpty {
                    Section {
                        Picker("トピック", selection: $viewModel.selectedTopicId) {
                            Text("選択しない").tag(String?.none)
                            ForEach(viewModel.topics) { topic in
                                Text(topic.name).tag(Optional(topic.id))
                            }
                        }
                    }
                }

                Section {
                    TextField("件名（省略可）", text: $viewModel.title)
                }

                Section {
                    TextEditor(text: $viewModel.message)
                        .frame(minHeight: 150)
                        .focused($isMessageFocused)
                        #if os(iOS)
                        .onReceive(NotificationCenter.default.publisher(for: UITextView.textDidChangeNotification)) { notification in
                            guard isMessageFocused, let textView = notification.object as? UITextView else { return }
                            // 増えた行の高さが、画面に反映されてから動かす。
                            // 一度に長い文が入ると、入力欄が落ち着くまで少しかかるので、もう一度合わせる
                            for delay in [0, 0.1] {
                                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                                    textView.scrollCaretIntoView()
                                }
                            }
                        }
                        #endif
                } header: {
                    Text("お問い合わせ内容")
                } footer: {
                    Text("できるだけ詳しくお書きください")
                }

                if allowsImageAttachments {
                    Section {
                        if !viewModel.imageDraft.isEmpty {
                            ImageDraftStrip(draft: $viewModel.imageDraft)
                        }
                        ImagePickerButton(draft: $viewModel.imageDraft) {
                            Label("画像を追加", systemImage: "photo.on.rectangle")
                        }
                    } footer: {
                        Text("スクリーンショットなどを \(OutgoingImage.maxCount) 枚まで送れます")
                    }
                }
            }
            #if os(iOS)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if isMessageFocused {
                    keyboardBar
                }
            }
            #endif
        }
        .navigationTitle("新規お問い合わせ")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            #if os(iOS)
            ToolbarItem(placement: .topBarTrailing) {
                sendButton
            }
            #else
            ToolbarItem(placement: .automatic) {
                sendButton
            }
            #endif
        }
        .guardsDraft(viewModel.hasDraft, isSending: viewModel.isSubmitting)
        .disabled(viewModel.isSubmitting)
        .overlay {
            if viewModel.isSubmitting {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()
                ProgressView("送信中...")
                    .padding()
                    .background(overlayBackgroundColor)
                    .cornerRadius(8)
            }
        }
        .alert("エラー", isPresented: $viewModel.showError) {
            Button("OK", role: .cancel) {}
        } message: {
            if let error = viewModel.error {
                Text(error.localizedDescription)
            }
        }
        .task {
            await viewModel.loadTopics()
        }
        .onAppear {
            isMessageFocused = true
        }
        .reportsInputState(hasDraft: viewModel.hasDraft, isSending: viewModel.isSubmitting)
    }

    #if os(iOS)
    /// 本文を書いている間、キーボードのすぐ上に出す「完了」の帯
    ///
    /// `ToolbarItem(placement: .keyboard)` は使わない。iOS 26 では、このあとに開いた画面で、
    /// 入力欄がキーボードに隠れる。
    private var keyboardBar: some View {
        HStack {
            Spacer()
            Button {
                isMessageFocused = false
            } label: {
                Text("完了")
                    .fontWeight(.semibold)
                    .padding(.horizontal)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
        }
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }
    #endif

    private var sendButton: some View {
        Button("送信") {
            Task {
                await createTicket()
            }
        }
        .disabled(!viewModel.canSubmit)
    }

    private func createTicket() async {
        let ticket = await viewModel.createTicket(context: context)
        if let ticket = ticket {
            onCreated?(ticket)
            dismiss()
        }
    }
}

// MARK: - Caret

#if os(iOS)
private extension UITextView {
    /// 書いている位置が見えるところまで、外側のスクロールを動かす
    ///
    /// `Form` の中の `TextEditor` は、文に合わせて下に伸びるだけで、`Form` は付いてこない。
    /// そのままだと、長い文を書いたときに、書いている行がキーボードに隠れる。
    func scrollCaretIntoView() {
        // UITextView 自身も UIScrollView なので、親から探す
        let ancestors = sequence(first: self as UIView, next: \.superview).dropFirst()
        guard isFirstResponder, let caret = selectedTextRange?.end,
              let scrollView = ancestors.first(where: { $0 is UIScrollView }) as? UIScrollView,
              !scrollView.isDragging else { return }

        let caretFrame = caretRect(for: caret)
        guard !caretFrame.isNull, !caretFrame.isInfinite else { return }

        let rect = convert(caretFrame, to: scrollView).insetBy(dx: 0, dy: -8)
        scrollView.scrollRectToVisible(rect, animated: false)
    }
}
#endif

// MARK: - ViewModel

@MainActor
final class NewTicketViewModel: ObservableObject {
    @Published var title = ""
    @Published var message = ""
    @Published var imageDraft = ImageDraft()
    @Published var selectedTopicId: String?
    @Published var topics: [Topic] = []
    @Published var isSubmitting = false
    @Published var error: AsqioError?
    @Published var showError = false

    private let ticketService: TicketService

    var canSubmit: Bool {
        !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSubmitting && !imageDraft.isLoading
    }

    /// 件名か本文に書きかけの文があるか、画像を選んでいるか
    var hasDraft: Bool {
        !(title + message).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !imageDraft.isEmpty
    }

    init(ticketService: TicketService) {
        self.ticketService = ticketService
    }

    func loadTopics() async {
        do {
            topics = try await ticketService.listTopics()
        } catch {
            // トピック取得失敗時はトピック選択なしで続行
        }
    }

    func createTicket(context: [String: String]?) async -> Ticket? {
        let trimmedMessage = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedMessage.isEmpty else { return nil }

        isSubmitting = true

        do {
            let titleToSend = title.trimmingCharacters(in: .whitespacesAndNewlines)
            let ticket = try await ticketService.createTicket(
                message: trimmedMessage,
                title: titleToSend.isEmpty ? nil : titleToSend,
                topicId: selectedTopicId,
                context: context,
                images: imageDraft.images
            )
            title = ""
            message = ""
            imageDraft = ImageDraft()
            isSubmitting = false
            return ticket
        } catch let asqioError as AsqioError {
            error = asqioError
            showError = true
        } catch {
            self.error = .networkError(error)
            showError = true
        }

        isSubmitting = false
        return nil
    }
}
