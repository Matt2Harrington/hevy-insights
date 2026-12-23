import SwiftUI

// How content passes under the bars. From iOS 26 the system fades it out and draws bars as
// glass; before that these fall back to the nearest thing the system has.

extension View {
    /// Content fades out under the bars instead of being cut off by them.
    @ViewBuilder
    func softScrollEdges() -> some View {
        if #available(iOS 26, *) {
            scrollEdgeEffectStyle(.soft, for: .all)
        } else {
            self
        }
    }

    /// Pins `bar` under the navigation bar, with content scrolling away beneath both.
    @ViewBuilder
    func floatingTopBar(@ViewBuilder _ bar: () -> some View) -> some View {
        if #available(iOS 26, *) {
            safeAreaBar(edge: .top, spacing: 0, content: bar)
        } else {
            safeAreaInset(edge: .top, spacing: 0, content: bar)
        }
    }

    @ViewBuilder
    func floatingGlass() -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular, in: .capsule)
        } else {
            background(.ultraThinMaterial, in: .capsule)
        }
    }

    /// Shrinks the tab bar out of the way while reading down a page.
    @ViewBuilder
    func quietTabBar() -> some View {
        if #available(iOS 26, *) {
            tabBarMinimizeBehavior(.onScrollDown)
        } else {
            self
        }
    }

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
