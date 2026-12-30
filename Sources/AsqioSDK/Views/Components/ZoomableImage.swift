#if os(iOS)
import SwiftUI
import UIKit

/// 画面に収めて表示し、つまむ操作か 2 回のタップで拡大できる画像
struct ZoomableImage: UIViewRepresentable {
    let image: CGImage

    func makeUIView(context: Context) -> UIScrollView {
        ZoomableScrollView(image: UIImage(cgImage: image))
    }

    func updateUIView(_ view: UIScrollView, context: Context) {}
}

private final class ZoomableScrollView: UIScrollView, UIScrollViewDelegate {
    private let imageView: UIImageView
    private var fittedSize = CGSize.zero

    init(image: UIImage) {
        imageView = UIImageView(image: image)
        super.init(frame: .zero)

        imageView.contentMode = .scaleAspectFit
        imageView.isAccessibilityElement = true
        imageView.accessibilityTraits = .image
        imageView.accessibilityLabel = NSLocalizedString("添付画像", comment: "")
        addSubview(imageView)

        delegate = self
        maximumZoomScale = 5
        contentInsetAdjustmentBehavior = .never
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // 表示したときと、画面の向きが変わったときに、全体が収まる大きさに戻す
        guard bounds.size != fittedSize else { return }
        fittedSize = bounds.size
        zoomScale = 1
        imageView.frame = CGRect(origin: .zero, size: fittedSize)
        contentSize = fittedSize
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    @objc private func toggleZoom(_ gesture: UITapGestureRecognizer) {
        guard zoomScale == 1 else { return setZoomScale(1, animated: true) }

        let point = gesture.location(in: imageView)
        let size = CGSize(width: bounds.width / 2.5, height: bounds.height / 2.5)
        zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height), animated: true)
    }
}
#endif
