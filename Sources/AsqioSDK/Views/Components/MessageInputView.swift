import SwiftUI

/// メッセージ入力フォーム
struct MessageInputView: View {
    @Binding var text: String
    let isFocused: FocusState<Bool>.Binding
    /// 選んだ画像。nil なら、画像を付けるボタンを出さない
    let imageDraft: Binding<ImageDraft>?
    let onSend: () -> Void
    let isSending: Bool
    let canSend: Bool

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
        isFocused: FocusState<Bool>.Binding,
        imageDraft: Binding<ImageDraft>? = nil,
        isSending: Bool = false,
        canSend: Bool,
        onSend: @escaping () -> Void
    ) {
        self._text = text
        self.isFocused = isFocused
        self.imageDraft = imageDraft
        self.isSending = isSending
        self.canSend = canSend
        self.onSend = onSend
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

            TextField("メッセージを入力", text: $text, axis: .vertical)
                .textFieldStyle(.plain)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(inputBackgroundColor)
                .cornerRadius(20)
                .lineLimit(1...5)
                .focused(isFocused)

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
    let isFocused = FocusState<Bool>().projectedValue
    VStack {
        Spacer()
        MessageInputView(text: .constant(""), isFocused: isFocused, canSend: false, onSend: {})
        MessageInputView(text: .constant("テストメッセージ"), isFocused: isFocused, canSend: true, onSend: {})
        MessageInputView(text: .constant("送信中..."), isFocused: isFocused, isSending: true, canSend: false, onSend: {})
    }
}
