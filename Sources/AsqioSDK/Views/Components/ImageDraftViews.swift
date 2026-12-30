import PhotosUI
import SwiftUI

/// 写真を選んで ImageDraft に足すボタン
///
/// OS の選択画面を使うので、アプリは選ばれた画像だけを受け取り、写真へのアクセスの許可は要らない。
struct ImagePickerButton<Label: View>: View {
    @Binding var draft: ImageDraft
    @ViewBuilder let label: () -> Label

    @State private var selection: [PhotosPickerItem] = []
    @State private var showsError = false

    var body: some View {
        PhotosPicker(
            selection: $selection,
            // 0 は「無制限」になる。上限まで選んだときは、下でボタンごと押せなくする
            maxSelectionCount: max(draft.remainingCount, 1),
            selectionBehavior: .ordered,
            matching: .images,
            preferredItemEncoding: .current,
            label: label
        )
        .disabled(draft.remainingCount == 0 || draft.isLoading)
        .onChange(of: selection) { items in
            guard !items.isEmpty else { return }
            selection = []
            Task { await load(items) }
        }
        .alert("エラー", isPresented: $showsError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("読み込めない画像がありました")
        }
    }

    private func load(_ items: [PhotosPickerItem]) async {
        let id = draft.startLoading()
        for item in items {
            let image = await OutgoingImage(item: item)
            // iCloud からの読み込みは長くかかることがある。待つ間に取りやめたら、何も足さない
            guard draft.isLoading(id) else { return }

            if let image {
                draft.append(image)
            } else {
                showsError = true
            }
        }
        draft.stopLoading()
    }
}

private extension OutgoingImage {
    /// 縮めて書き出すのは重いので、画面を止めないよう、呼び出し元のスレッドの外で行う
    init?(item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self) else { return nil }
        self.init(source: data)
    }
}

/// 選んだ画像の一覧。1 枚ずつ外せる
struct ImageDraftStrip: View {
    @Binding var draft: ImageDraft

    private let size: CGFloat = 64

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(draft.images) { image in
                    Image(decorative: image.thumbnail, scale: 1)
                        .resizable()
                        .scaledToFill()
                        .frame(width: size, height: size)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay(alignment: .topTrailing) {
                            removeButton("画像を外す") { draft.remove(image) }
                        }
                }

                if draft.isLoading {
                    ProgressView()
                        .frame(width: size, height: size)
                        .background(Color.gray.opacity(0.15))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay(alignment: .topTrailing) {
                            removeButton("画像の読み込みをやめる") { draft.stopLoading() }
                        }
                }
            }
            // 角からはみ出す「外す」ボタンが切れないようにする
            .padding(.top, 8)
            .padding(.trailing, 8)
        }
    }

    private func removeButton(_ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark.circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .black.opacity(0.7))
                .font(.system(size: 20))
                .padding(6)
                .contentShape(Rectangle())
        }
        // Form の行の中では、これがないと行のどこを押しても反応する
        .buttonStyle(.borderless)
        .offset(x: 12, y: -12)
        .accessibilityLabel(label)
    }
}
