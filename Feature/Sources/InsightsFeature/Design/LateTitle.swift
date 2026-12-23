import SwiftUI

extension View {
    /// Names the screen in the navigation bar only once its first `distance` points have scrolled
    /// away, for a page that opens on something large enough to need no title.
    ///
    /// - Parameter distance: Nil shows the title all the time.
    func title(_ title: Text, after distance: CGFloat?) -> some View {
        modifier(LateTitle(title: title, distance: distance))
    }
}

private struct LateTitle: ViewModifier {
    let title: Text
    let distance: CGFloat?

    @State private var hasScrolledPast = false

    func body(content: Content) -> some View {
        let isShown = distance == nil || hasScrolledPast
        content
            .onScrollGeometryChange(for: Bool.self) { scroll in
                scroll.contentOffset.y + scroll.contentInsets.top > (distance ?? 0)
            } action: { _, isPast in
                hasScrolledPast = isPast
            }
            // Left to the system to place, which puts it in the middle or at the side by window.
            .navigationTitle(isShown ? title : Text(verbatim: ""))
            .navigationBarTitleDisplayMode(.inline)
    }
}
