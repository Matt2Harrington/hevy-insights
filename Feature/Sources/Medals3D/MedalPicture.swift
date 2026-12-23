import SwiftUI

/// A still picture of a medal, taken the first time it scrolls into sight. Square, on a clear
/// background. Has to be inside a scroll view, which is what tells it when it is seen, unless
/// it is told not to wait for that.
public struct MedalPicture: View {
    let design: MedalDesign
    let side: CGFloat
    let waitsUntilSeen: Bool

    @State private var picture: UIImage?
    @State private var isVisible = false
    @Environment(\.displayScale) private var displayScale

    /// - Parameters:
    ///   - side: The width and height in points.
    ///   - waitsUntilSeen: False takes the picture straight away, for a handful of medals.
    public init(design: MedalDesign, side: CGFloat, waitsUntilSeen: Bool = true) {
        self.design = design
        self.side = side
        self.waitsUntilSeen = waitsUntilSeen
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
        .task(id: Request(design: design, isVisible: isVisible || !waitsUntilSeen)) {
            guard isVisible || !waitsUntilSeen else { return }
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
