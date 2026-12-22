import SwiftUI

/// One medal on its ribbon, live: drag to spin it, tilt the phone to move the light across it.
/// The background is clear.
///
/// Show one at a time. For many, use `MedalPicture`.
public struct MedalStage: View {
    let design: MedalDesign
    let label: Text
    /// Read out when the back is showing.
    let backLabel: Text
    let turnOverLabel: Text

    @State private var spin = MedalSpin()
    @State private var isReady = false
    @State private var showsBack = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - label: What the medal is, for VoiceOver.
    ///   - backLabel: What its back says.
    ///   - turnOverLabel: The name of the action that turns it over.
    public init(design: MedalDesign, label: Text, backLabel: Text, turnOverLabel: Text) {
        self.design = design
        self.label = label
        self.backLabel = backLabel
        self.turnOverLabel = turnOverLabel
    }

    public var body: some View {
        MedalCanvas(design: design, spin: spin) { isReady = true }
        .opacity(isReady ? 1 : 0)
        .background {
            if !isReady { Blank() }
        }
        .animation(.easeOut(duration: 0.25), value: isReady)
        .gesture(SidewaysPan(onMove: spin.drag, onEnd: spin.release))
        .onAppear {
            spin.isLively = !reduceMotion
            if !reduceMotion { spin.startSensing() }
        }
        .onDisappear { spin.stopSensing() }
        .onChange(of: reduceMotion) {
            spin.isLively = !reduceMotion
            if reduceMotion { spin.stopSensing() } else { spin.startSensing() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(showsBack ? backLabel : label)
        .accessibilityAddTraits(.isImage)
        .accessibilityAction(named: turnOverLabel) {
            spin.turnOver()
            showsBack.toggle()
        }
    }
}

/// Where the medal will be, while it is being struck.
private struct Blank: View {
    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.height / CGFloat(MedalScene.stageHeight)
            Circle()
                .fill(.white.opacity(0.06))
                .frame(width: scale, height: scale)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2 + CGFloat(MedalScene.stageCenter) * scale)
        }
    }
}

/// A drag that only starts sideways, so dragging up or down on a medal still scrolls the page.
private struct SidewaysPan: UIGestureRecognizerRepresentable {
    let onMove: @MainActor (CGFloat) -> Void
    let onEnd: @MainActor (CGFloat) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        case .began, .changed:
            onMove(pan.translation(in: pan.view).x)
            pan.setTranslation(.zero, in: pan.view)
        case .ended, .cancelled, .failed:
            onEnd(pan.velocity(in: pan.view).x)
        default: break
        }
    }
}
