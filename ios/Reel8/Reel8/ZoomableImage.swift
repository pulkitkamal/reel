import SwiftUI
import UIKit

/// (13 Dec, Pulkit: "zooming works but can be much better") a photo you can zoom like in Apple's Photos: it grows around
/// your fingers, glides and bounces at the edges, a double tap zooms in where you tapped (and out again). At its normal
/// size it lets sideways swipes through, so a row of photos still pages. Used in Shots and on the develop screen.
struct ZoomableImage: UIViewRepresentable {
    let image: UIImage
    var startZoom: CGFloat = 1
    var corner: CGFloat = 0
    var onZoom: (CGFloat) -> Void = { _ in }          // the zoom now (1 = the whole photo)

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> ZoomScroll {
        let s = ZoomScroll()
        s.delegate = context.coordinator
        s.minimumZoomScale = 1; s.maximumZoomScale = 8
        s.bouncesZoom = true; s.bounces = true
        s.showsHorizontalScrollIndicator = false; s.showsVerticalScrollIndicator = false
        s.contentInsetAdjustmentBehavior = .never
        s.decelerationRate = .fast
        s.backgroundColor = .clear
        s.isScrollEnabled = false                     // only once zoomed in, so swipes between photos still work
        s.imageView.image = image
        s.imageView.contentMode = .scaleAspectFit
        s.imageView.layer.cornerRadius = corner
        s.imageView.layer.cornerCurve = .continuous
        s.imageView.clipsToBounds = corner > 0
        s.addSubview(s.imageView)
        let dt = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTap(_:)))
        dt.numberOfTapsRequired = 2
        s.addGestureRecognizer(dt)
        s.startZoom = startZoom
        return s
    }

    func updateUIView(_ s: ZoomScroll, context: Context) {
        context.coordinator.parent = self
        if s.imageView.image !== image {
            let sameShape = s.imageView.image.map { abs($0.size.width / max(1, $0.size.height) - image.size.width / max(1, image.size.height)) < 0.01 } ?? false
            s.imageView.image = image                 // the same photo another way (hold for the original): the zoom stays
            if !sameShape { s.setZoomScale(1, animated: false); s.setNeedsLayout() }
        }
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        var parent: ZoomableImage
        init(_ p: ZoomableImage) { parent = p }
        func viewForZooming(in scrollView: UIScrollView) -> UIView? { (scrollView as? ZoomScroll)?.imageView }
        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            (scrollView as? ZoomScroll)?.centre()
            scrollView.isScrollEnabled = scrollView.zoomScale > 1.01
            parent.onZoom(scrollView.zoomScale)
        }
        @objc func doubleTap(_ g: UITapGestureRecognizer) {
            guard let s = g.view as? ZoomScroll else { return }
            if s.zoomScale > 1.01 { s.setZoomScale(1, animated: true); return }
            let p = g.location(in: s.imageView), k: CGFloat = 2.5
            let w = s.bounds.width / k, h = s.bounds.height / k
            s.zoom(to: CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h), animated: true)
        }
    }
}

final class ZoomScroll: UIScrollView {
    let imageView = UIImageView()
    var startZoom: CGFloat = 1
    private var laidOut = CGSize.zero

    /// the photo fitted whole at zoom 1, kept in the middle while smaller than the screen
    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != laidOut, let im = imageView.image, bounds.width > 0 else { return }
        laidOut = bounds.size
        let z = zoomScale
        zoomScale = 1
        let r = min(bounds.width / max(1, im.size.width), bounds.height / max(1, im.size.height))
        let sz = CGSize(width: im.size.width * r, height: im.size.height * r)
        imageView.frame = CGRect(origin: .zero, size: sz)
        contentSize = sz
        centre()
        if startZoom > 1.01 {
            let k = min(maximumZoomScale, startZoom); startZoom = 1
            let w = bounds.width / k, h = bounds.height / k
            zoom(to: CGRect(x: sz.width / 2 - w / 2, y: sz.height / 2 - h / 2, width: w, height: h), animated: false)
        } else if z > 1.01 { zoomScale = z }
    }

    func centre() {
        let fw = imageView.frame.width, fh = imageView.frame.height
        contentInset = UIEdgeInsets(top: max(0, (bounds.height - fh) / 2), left: max(0, (bounds.width - fw) / 2),
                                    bottom: max(0, (bounds.height - fh) / 2), right: max(0, (bounds.width - fw) / 2))
    }
}
