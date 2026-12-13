import SwiftUI
import UIKit

extension View {
    /// Puts the keyboard away when you tap outside the text box that is being typed in.
    /// Taps on the box itself (moving the cursor, double-tap to select, the edit menu)
    /// leave the keyboard up, and buttons and links underneath still get their tap.
    func dismissKeyboardOnTapOutside() -> some View {
        background(TapOutsideToDismiss())
    }
}

/// Adds one tap recogniser to the window. It never cancels other touches; it only
/// ends editing when the tap lands away from the text box that has the keyboard.
private struct TapOutsideToDismiss: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        DispatchQueue.main.async { context.coordinator.attach(to: uiView.window) }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        coordinator.detach()
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private var tap: UITapGestureRecognizer?
        private weak var window: UIWindow?

        /// How far around the text view still counts as "the box" (its padded background).
        private let boxSlack: CGFloat = 14

        func attach(to window: UIWindow?) {
            guard let window, window !== self.window else { return }
            detach()
            let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
            tap.cancelsTouchesInView = false
            tap.delaysTouchesBegan = false
            tap.delaysTouchesEnded = false
            tap.delegate = self
            window.addGestureRecognizer(tap)
            self.tap = tap
            self.window = window
        }

        func detach() {
            if let tap { tap.view?.removeGestureRecognizer(tap) }
            tap = nil
            window = nil
        }

        @objc private func tapped() {
            window?.endEditing(true)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            // Only matters while something is being typed in.
            guard let editing = FirstResponder.current as? UIView, let window else { return false }

            // A touch on any text box (or inside one, like its selection handles) is not "outside".
            var view = touch.view
            while let v = view {
                if v is UITextInput { return false }
                view = v.superview
            }

            // Nor is a touch on the padding around the box being typed in.
            let box = editing.convert(editing.bounds, to: window).insetBy(dx: -boxSlack, dy: -boxSlack)
            return !box.contains(touch.location(in: window))
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }
}

/// Finds whatever currently has the keyboard.
private enum FirstResponder {
    private static weak var found: UIResponder?

    static var current: UIResponder? {
        found = nil
        UIApplication.shared.sendAction(#selector(UIResponder.arqam_reportFirstResponder(_:)),
                                        to: nil, from: nil, for: nil)
        return found
    }

    fileprivate static func report(_ responder: UIResponder) { found = responder }
}

extension UIResponder {
    @objc fileprivate func arqam_reportFirstResponder(_ sender: Any?) {
        FirstResponder.report(self)
    }
}
