import SwiftUI

/// メッセージ入力フォーム
struct MessageInputView: View {
    @Binding var text: String
    /// 選んだ画像。nil なら、画像を付けるボタンを出さない
    let imageDraft: Binding<ImageDraft>?
    let placeholder: String
    let onSend: () -> Void
    let isSending: Bool

    @FocusState private var isFocused: Bool

    private var inputBackgroundColor: Color {
        #if os(iOS)
        Color(.systemGray6)
        #else
        Color.gray.opacity(0.1)
        #endif
    }

    private var containerBackgroundColor: Color {
        #if os(iOS)
        Color(.systemBackground)
        #else
        Color.white
        #endif
    }

    init(
        text: Binding<String>,
        imageDraft: Binding<ImageDraft>? = nil,
        placeholder: String = "メッセージを入力",
        isSending: Bool = false,
        onSend: @escaping () -> Void
    ) {
        self._text = text
        self.imageDraft = imageDraft
        self.placeholder = placeholder
        self.isSending = isSending
        self.onSend = onSend
    }

    private var canSend: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !isSending
            && imageDraft?.wrappedValue.isLoading != true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let imageDraft, !imageDraft.wrappedValue.isEmpty {
                ImageDraftStrip(draft: imageDraft)
                    .disabled(isSending)
            }
            inputRow
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(containerBackgroundColor)
    }

    private var inputRow: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if let imageDraft {
                ImagePickerButton(draft: imageDraft) {
                    Image(systemName: "photo.on.rectangle")
                        .font(.system(size: 20))
                        .frame(width: 32, height: 36)
                }
                .accessibilityLabel("画像を追加")
                .disabled(isSending)
            }

            TextField(placeholder, text: $text, axis: .vertical)
                .textFieldStyle(.plain)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(inputBackgroundColor)
                .cornerRadius(20)
                .lineLimit(1...5)
                .focused($isFocused)

            Button(action: onSend) {
                if isSending {
                    ProgressView()
                        .frame(width: 24, height: 24)
                } else {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 28))
                }
            }
            .disabled(!canSend)
        }
    }
}

#Preview {
    VStack {
        Spacer()
        MessageInputView(text: .constant(""), isSending: false, onSend: {})
        MessageInputView(text: .constant("テストメッセージ"), isSending: false, onSend: {})
        MessageInputView(text: .constant("送信中..."), isSending: true, onSend: {})
    }
}
