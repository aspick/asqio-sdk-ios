import SwiftUI

/// メッセージに付いた画像の一覧
struct AttachmentGrid: View {
    let attachments: [Attachment]
    let alignment: HorizontalAlignment
    let load: (Attachment) async throws -> Data
    let onSelect: (Attachment) -> Void

    private var rows: [[Attachment]] {
        stride(from: 0, to: attachments.count, by: 2).map { Array(attachments[$0..<min($0 + 2, attachments.count)]) }
    }

    var body: some View {
        VStack(alignment: alignment, spacing: 4) {
            ForEach(rows, id: \.first?.id) { row in
                HStack(alignment: .top, spacing: 4) {
                    ForEach(row) { attachment in
                        AttachmentThumbnail(attachment: attachment, load: load) {
                            onSelect(attachment)
                        }
                    }
                }
            }
        }
    }
}

private struct AttachmentThumbnail: View {
    let attachment: Attachment
    let load: (Attachment) async throws -> Data
    let onSelect: () -> Void

    /// 画像の全体が見える大きさ。読み込む前から場所を取り、あとで一覧がずれないようにする
    private var size: CGSize {
        let width = CGFloat(max(attachment.width, 1)), height = CGFloat(max(attachment.height, 1))
        let scale = min(130 / width, 200 / height)
        // 極端に細長い画像でも、押せる大きさにする
        return CGSize(width: max(width * scale, 44), height: max(height * scale, 44))
    }

    var body: some View {
        AttachmentImage(attachment: attachment, maxPixelSize: 600, load: load) { image in
            Button(action: onSelect) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.width, height: size.height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("添付画像を拡大")
        }
        .frame(width: size.width, height: size.height)
        .background(Color.gray.opacity(0.15))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.gray.opacity(0.3), lineWidth: 0.5))
    }
}

/// 添付画像を読み込んで表示する。読み込めなかったら、やり直すボタンを出す
private struct AttachmentImage<Content: View>: View {
    let attachment: Attachment
    let maxPixelSize: Int
    let load: (Attachment) async throws -> Data
    @ViewBuilder let content: (CGImage) -> Content

    @State private var image: CGImage?
    @State private var hasFailed = false

    var body: some View {
        if let image {
            content(image)
        } else if hasFailed {
            Button {
                hasFailed = false
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.title3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundColor(.secondary)
            .accessibilityLabel("画像をもう一度読み込む")
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .task { await loadImage() }
        }
    }

    private func loadImage() async {
        var decoded: CGImage?
        if let data = try? await load(attachment) {
            decoded = await ImageDecoder.decode(data, maxPixelSize: maxPixelSize)
        }
        // 画面の外に出て取り消されたときは、次に見えたときに読み直す
        guard !Task.isCancelled else { return }

        image = decoded
        hasFailed = decoded == nil
    }
}

extension View {
    /// 選んだ添付画像を、画面いっぱいに表示する
    func attachmentViewer(
        _ attachment: Binding<Attachment?>,
        load: @escaping (Attachment) async throws -> Data
    ) -> some View {
        #if os(iOS)
        fullScreenCover(item: attachment) { AttachmentViewer(attachment: $0, load: load) }
        #else
        sheet(item: attachment) {
            AttachmentViewer(attachment: $0, load: load)
                .frame(minWidth: 600, minHeight: 600)
        }
        #endif
    }
}

/// 添付画像の拡大表示
private struct AttachmentViewer: View {
    let attachment: Attachment
    let load: (Attachment) async throws -> Data

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AttachmentImage(attachment: attachment, maxPixelSize: 3_000, load: load) { image in
                #if os(iOS)
                ZoomableImage(image: image)
                    // 上は、「閉じる」が画像に重ならないように空けておく
                    .ignoresSafeArea(edges: .bottom)
                #else
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFit()
                #endif
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる") {
                        dismiss()
                    }
                }
            }
            #if os(iOS)
            .toolbarColorScheme(.dark, for: .navigationBar)
            #endif
        }
        // preferredColorScheme は、閉じたあとも元の画面に残ることがあるので使わない
        .environment(\.colorScheme, .dark)
    }
}
