import SwiftUI

/// A still picture of a medal, taken the first time it scrolls into sight. Square, on a clear
/// background. Has to be inside a scroll view, which is what tells it when it is seen.
public struct MedalPicture: View {
    let design: MedalDesign
    let side: CGFloat

    @State private var picture: UIImage?
    @State private var isVisible = false
    @Environment(\.displayScale) private var displayScale

    /// - Parameter side: The width and height in points.
    public init(design: MedalDesign, side: CGFloat) {
        self.design = design
        self.side = side
    }

    public var body: some View {
        let pixels = Int((side * displayScale).rounded())
        let shown = picture ?? MedalPhotographer.shared.picture(of: design, side: pixels)
        ZStack {
            if let shown {
                Image(uiImage: shown)
                    .resizable()
                    .transition(.opacity)
            } else {
                Circle()
                    .fill(.gray.opacity(0.15))
                    .padding(side * 0.03)
            }
        }
        .frame(width: side, height: side)
        .animation(.easeOut(duration: 0.2), value: shown == nil)
        .onScrollVisibilityChange(threshold: 0.01) { isVisible = $0 }
        // Scrolling away before its turn cancels the picture, and coming back asks again.
        .task(id: Request(design: design, isVisible: isVisible)) {
            guard isVisible else { return }
            // A changed medal keeps its old picture until the new one is ready.
            if let taken = await MedalPhotographer.shared.photograph(design, side: pixels) { picture = taken }
        }
        .accessibilityHidden(true)
    }
}

private struct Request: Hashable {
    let design: MedalDesign
    let isVisible: Bool
}
