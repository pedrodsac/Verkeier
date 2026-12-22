import SwiftUI
import UIKit

/// Reports the content height of the list or scroll view it is placed in.
///
/// It observes the `UIScrollView` because `onScrollGeometryChange` needs iOS 18
/// and can miss the first layout of a list nested in another list's row.
struct ScrollContentHeightReader: UIViewRepresentable {
    let onChange: (CGFloat) -> Void

    func makeUIView(context: Context) -> ObserverView {
        let view = ObserverView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: ObserverView, context: Context) {
        uiView.onChange = onChange
    }

    final class ObserverView: UIView {
        var onChange: ((CGFloat) -> Void)?
        private var observation: NSKeyValueObservation?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            observation = nil
            guard window != nil else { return }

            observation = enclosingScrollView?.observe(\.contentSize, options: [.initial, .new]) {
                [weak self] _, change in
                guard let height = change.newValue?.height else { return }
                // The size changes during layout, when SwiftUI state can't.
                Task { @MainActor in self?.onChange?(height) }
            }
        }

        private var enclosingScrollView: UIScrollView? {
            var ancestor = superview
            while let view = ancestor, !(view is UIScrollView) {
                ancestor = view.superview
            }
            return ancestor as? UIScrollView
        }
    }
}
