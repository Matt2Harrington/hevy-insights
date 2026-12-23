import Metal
import QuartzCore
import RealityKit
import SwiftUI

/// Draws a turning medal, frame by frame.
///
/// This does the work of a `RealityView`, which waited about four seconds before showing its
/// first frame on a pushed screen. It also draws nothing while the medal is scrolled away.
struct MedalCanvas: UIViewRepresentable {
    let design: MedalDesign
    let headroom: CGFloat
    let spin: MedalSpin
    /// Called once, when the medal is on screen.
    let onFirstFrame: @MainActor () -> Void

    func makeUIView(context: Context) -> MedalCanvasView {
        MedalCanvasView(design: design, spin: spin, onFirstFrame: onFirstFrame)
    }

    func updateUIView(_ view: MedalCanvasView, context: Context) {
        view.headroom = headroom
    }

    static func dismantleUIView(_ view: MedalCanvasView, coordinator: ()) {
        view.stop()
    }
}

final class MedalCanvasView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }

    private struct Scene {
        let renderer: RealityRenderer
        let medal: Entity
        let camera: PerspectiveCamera
    }

    /// How much of the height, from the top, is there only for the ribbon to carry on into.
    var headroom: CGFloat = 0 {
        didSet { if headroom != oldValue { aim() } }
    }

    private let design: MedalDesign
    private let spin: MedalSpin
    private var onFirstFrame: (@MainActor () -> Void)?
    private var scene: Scene?
    private var striking: Task<Void, Never>?
    private var clock: CADisplayLink?
    private var lastFrame: CFTimeInterval?
    /// Frames handed to the GPU and not finished.
    private var framesInFlight = 0

    init(design: MedalDesign, spin: MedalSpin, onFirstFrame: @escaping @MainActor () -> Void) {
        self.design = design
        self.spin = spin
        self.onFirstFrame = onFirstFrame
        super.init(frame: .zero)
        isOpaque = false
        backgroundColor = .clear
        if let layer = layer as? CAMetalLayer {
            layer.device = MTLCreateSystemDefaultDevice()
            layer.pixelFormat = .bgra8Unorm_srgb
            // The same as the still pictures, so the two match.
            layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
            layer.isOpaque = false
        }
        striking = Task { [weak self] in
            guard let scene = try? await Self.scene(design), !Task.isCancelled else { return }
            self?.scene = scene
            self?.aim()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Made in code only") }

    private static func scene(_ design: MedalDesign) async throws -> Scene {
        let medal = try await MedalMint.medal(design)
        let hanger = Entity()
        hanger.addChild(medal)
        hanger.addChild(try await MedalMint.ribbon(design.finish))
        for light in await MedalScene.light(hanger) { hanger.addChild(light) }
        let camera = MedalScene.camera(showing: MedalScene.stageHeight, centeredAt: MedalScene.stageCenter)
        return Scene(renderer: try MedalScene.renderer(of: hanger, camera: camera), medal: medal, camera: camera)
    }

    /// Fits the medal into the height below the headroom.
    private func aim() {
        let height = bounds.height - headroom
        guard let scene, height > 0 else { return }
        let extra = MedalScene.stageHeight * Float(headroom / height)
        MedalScene.aim(
            scene.camera, showing: MedalScene.stageHeight + extra, centeredAt: MedalScene.stageCenter + extra / 2
        )
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { pause() } else { resume() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let layer = layer as? CAMetalLayer else { return }
        let scale = traitCollection.displayScale
        layer.contentsScale = scale
        layer.drawableSize = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        aim()
    }

    func stop() {
        striking?.cancel()
        pause()
    }

    // MARK: Drawing

    private func resume() {
        guard clock == nil else { return }
        // The link holds its target strongly; leaving the window breaks the loop.
        let clock = CADisplayLink(target: self, selector: #selector(tick))
        clock.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        clock.add(to: .main, forMode: .common)
        self.clock = clock
    }

    private func pause() {
        clock?.invalidate()
        clock = nil
        lastFrame = nil
    }

    private var isInSight: Bool {
        guard let window, bounds.width > 0, bounds.height > 0 else { return false }
        // The first frame is drawn wherever it is, for a medal that waits out of sight to come in.
        return onFirstFrame != nil || convert(bounds, to: window).intersects(window.bounds)
    }

    @objc private func tick(_ clock: CADisplayLink) {
        // Two frames at once is plenty. More would make this wait on the main thread.
        guard let scene, isInSight, framesInFlight < 2, let layer = layer as? CAMetalLayer, let drawable = layer.nextDrawable()
        else { return }
        let elapsed = lastFrame.map { clock.timestamp - $0 } ?? 0
        lastFrame = clock.timestamp
        scene.medal.orientation = spin.step(Float(elapsed))

        // Only told to present itself, which Metal allows from any thread.
        nonisolated(unsafe) let shown = drawable
        do {
            let output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: drawable.texture))
            framesInFlight += 1
            try scene.renderer.updateAndRender(
                deltaTime: elapsed, cameraOutput: output,
                whenScheduled: { _ in shown.present() },
                onComplete: { [weak self] _ in Task { @MainActor in self?.finishFrame() } }
            )
        } catch {
            framesInFlight = 0
            pause()
        }
    }

    private func finishFrame() {
        framesInFlight = max(framesInFlight - 1, 0)
        onFirstFrame?()
        onFirstFrame = nil
    }
}
