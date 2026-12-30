import SwiftUI

extension View {
    /// ナビゲーションバーの左上に、シートなどを閉じるボタンを出す
    func closeButton(isShown: Bool) -> some View {
        modifier(CloseButtonModifier(isShown: isShown))
    }
}

private struct CloseButtonModifier: ViewModifier {
    let isShown: Bool

    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .cancellationAction) {
                if isShown {
                    Button("閉じる") {
                        dismiss()
                    }
                }
            }
        }
    }
}
