import SwiftUI

extension View {
    /// 書きかけの文があるあいだと送信中に、画面を離れて文を失わないようにする
    ///
    /// - 書きかけの文があるときの戻るボタンは、破棄してよいかを確認してから戻る。送信中は押せない
    ///   （どちらのときも、端からのスワイプでは戻れない）
    /// - シートで表示されているときは、下に引いても閉じない
    /// - `isFocused` の間も、下に引いてもシートは閉じない。引いたときに、キーボードだけを閉じる画面で使う
    ///
    /// iOS 以外では何もしない。
    @ViewBuilder
    func guardsDraft(_ hasDraft: Bool, isSending: Bool, isFocused: Bool = false) -> some View {
        #if os(iOS)
        modifier(DraftGuardModifier(hasDraft: hasDraft, isSending: isSending, isFocused: isFocused))
        #else
        self
        #endif
    }
}

#if os(iOS)
private struct DraftGuardModifier: ViewModifier {
    let hasDraft: Bool
    let isSending: Bool
    let isFocused: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var showsConfirmation = false

    private var isGuarding: Bool { hasDraft || isSending }

    func body(content: Content) -> some View {
        content
            .navigationBarBackButtonHidden(isGuarding)
            .interactiveDismissDisabled(isGuarding || isFocused)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if isGuarding {
                        Button("戻る", systemImage: "chevron.backward") {
                            showsConfirmation = true
                        }
                        .disabled(isSending)
                    }
                }
            }
            .alert("書きかけの内容を破棄しますか？", isPresented: $showsConfirmation) {
                Button("破棄", role: .destructive) {
                    dismiss()
                }
                Button("編集を続ける", role: .cancel) {}
            } message: {
                Text("入力した内容は保存されません")
            }
    }
}
#endif
