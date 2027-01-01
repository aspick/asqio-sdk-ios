import SwiftUI

/// 問い合わせの画面の、入力の状態
public enum AsqioInputState: Sendable {
    /// 閉じても失われるものはない
    case empty
    /// 書きかけの文か、選んだ画像がある。送信に失敗したあとも、書いたものが残るのでこの状態に戻る
    case editing
    /// 送信している。ここで閉じると、送れたかどうかを利用者に知らせられない
    case sending
}

extension View {
    /// 問い合わせの画面の入力の状態を、画面を開いたときと、変わったときに受け取る
    ///
    /// 利用者の操作では、書きかけのまま閉じたり、送信中に閉じたりしないように、SDK が守る（iOS のみ）。
    /// 通知やリンクから別の画面を開くときなど、アプリの側から画面を閉じる前に確かめるために使う。
    ///
    /// ```swift
    /// AsqioSupport.shared.ticketListView(showsCloseButton: true)
    ///     .onAsqioInputStateChange { inputState = $0 }
    /// ```
    ///
    /// 画面がなくなったときは `.empty` を渡す。タブの切り替えなどで隠れただけなら、書きかけが残っているので渡さない。
    /// 重ねて付けたときは、内側だけが呼ばれる。
    public func onAsqioInputStateChange(perform action: @escaping (AsqioInputState) -> Void) -> some View {
        environment(\.asqioInputStateAction, action)
    }

    /// 入力の状態を、`onAsqioInputStateChange` に伝える
    func reportsInputState(hasDraft: Bool, isSending: Bool) -> some View {
        modifier(InputStateReportModifier(state: isSending ? .sending : hasDraft ? .editing : .empty))
    }
}

private struct InputStateReportModifier: ViewModifier {
    let state: AsqioInputState

    @Environment(\.asqioInputStateAction) private var action
    @Environment(\.isPresented) private var isPresented
    @StateObject private var reporter = InputStateReporter()

    func body(content: Content) -> some View {
        content
            .onAppear { reporter.report(state, to: action) }
            .onChange(of: state) { reporter.report($0, to: action) }
            .onChange(of: isPresented) { reporter.isClosed = !$0 }
    }
}

/// 状態が変わったときと、画面がなくなるときに伝える
///
/// `onDisappear` は、書きかけを残したまま隠れただけのときにも呼ばれるので使わない。
/// 戻ったあとも、次の画面を開くまで前の画面が残ることがあるので、`deinit` だけにも頼らない。
private final class InputStateReporter: ObservableObject {
    /// 閉じたあとに送信が終わっても、もうない画面の状態は伝えない
    var isClosed = false {
        didSet { reportIfChanged() }
    }

    private var state = AsqioInputState.empty
    private var reported: AsqioInputState?
    private var action: (AsqioInputState) -> Void = { _ in }

    func report(_ state: AsqioInputState, to action: @escaping (AsqioInputState) -> Void) {
        self.state = state
        self.action = action
        reportIfChanged()
    }

    private func reportIfChanged() {
        let current = isClosed ? .empty : state
        guard current != reported else { return }
        reported = current
        action(current)
    }

    deinit {
        guard let reported, reported != .empty else { return }
        // 画面を更新している途中のことがあるので、終わってから伝える
        DispatchQueue.main.async { [action] in action(.empty) }
    }
}

private struct InputStateActionKey: EnvironmentKey {
    static let defaultValue: (AsqioInputState) -> Void = { _ in }
}

private extension EnvironmentValues {
    var asqioInputStateAction: (AsqioInputState) -> Void {
        get { self[InputStateActionKey.self] }
        set { self[InputStateActionKey.self] = newValue }
    }
}
