import SceneKit
import SwiftUI

/// The 3D body on screen. What it shows and where it looks from belong to its controller.
struct BodyView: UIViewRepresentable {
    let controller: BodyController
    var top: CGFloat = 0
    var bottom: CGFloat = 0

    /// SwiftUI can make a view for a layout it then does not show (on the iPad: the phone's, before the size is known), so
    /// the body belongs to whichever view is on screen, never to the one made last.
    final class Stage: SCNView {
        var controller: BodyController? {
            didSet {
                guard controller !== oldValue else { return }
                oldValue?.leave(self)
                take()
            }
        }
        var cover = UIEdgeInsets.zero { didSet { if controller?.view === self { controller?.insets = cover } } }
        private var last = CGSize.zero

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { controller?.leave(self) } else { take() }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            if controller?.view?.window == nil { take() }
            if bounds.size != last {
                last = bounds.size
                if controller?.view === self { controller?.sized() }
            }
        }

        func take() {
            guard window != nil, let controller, controller.view !== self else { return }
            controller.insets = cover
            controller.attach(to: self)
        }
    }

    func makeUIView(context: Context) -> Stage {
        let view = Stage(frame: .zero, options: nil)
        view.backgroundColor = UIColor(Theme.stage)
        view.isAccessibilityElement = true
        view.accessibilityLabel = "3D body"
        view.accessibilityHint = "Drag to turn, pinch to zoom, tap a part to name it"
        view.accessibilityIdentifier = "body"
        updateUIView(view, context: context)
        return view
    }

    func updateUIView(_ view: Stage, context: Context) {
        view.cover = UIEdgeInsets(top: top, left: 0, bottom: bottom, right: 0)
        view.controller = controller
    }

    static func dismantleUIView(_ view: Stage, coordinator: ()) {
        view.controller?.leave(view)
        view.controller = nil
        view.scene = nil
    }
}
