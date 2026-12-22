import CoreGraphics
import Metal
import RealityKit
import UIKit

/// Takes still pictures of medals, so a shelf can show hundreds while only the open one is live.
///
/// Medals are struck and photographed one at a time. Pictures are kept until memory runs short.
@MainActor
public final class MedalPhotographer {
    public static let shared = MedalPhotographer()

    private struct Studio {
        let renderer: RealityRenderer
        let stand: Entity
        let device: any MTLDevice
    }

    private final class Key: NSObject {
        let design: MedalDesign
        let side: Int

        init(design: MedalDesign, side: Int) {
            self.design = design
            self.side = side
        }

        override var hash: Int { design.hashValue ^ side }
        override func isEqual(_ other: Any?) -> Bool {
            (other as? Key).map { $0.design == design && $0.side == side } ?? false
        }
    }

    private let album = NSCache<Key, UIImage>()
    private var studio: Studio?
    private var last: Task<Void, Never>?

    private init() {
        // About 100 MB of shelf-sized pictures at most.
        album.totalCostLimit = 100_000_000
    }

    /// A picture already taken, for showing at once.
    public func picture(of design: MedalDesign, side: Int) -> UIImage? {
        album.object(forKey: Key(design: design, side: side))
    }

    /// The medal on a clear background, `side` pixels square. Nil when the task was cancelled
    /// before its turn, or the device cannot draw it.
    public func photograph(_ design: MedalDesign, side: Int) async -> UIImage? {
        if let kept = picture(of: design, side: side) { return kept }

        let before = last
        let turn = Task { () -> UIImage? in
            await before?.value
            // Scrolled away while waiting.
            guard !Task.isCancelled else { return nil }
            if let kept = picture(of: design, side: side) { return kept }
            // Once started it is finished, in a task that scrolling away does not cancel: the
            // work is nearly done, and the medal is often scrolled back to.
            let taking = Task { try? await take(design, side: side) }
            guard let picture = await taking.value else { return nil }
            album.setObject(picture, forKey: Key(design: design, side: side), cost: side * side * 4)
            return picture
        }
        last = Task { _ = await turn.value }
        return await withTaskCancellationHandler { await turn.value } onCancel: { turn.cancel() }
    }

    private func take(_ design: MedalDesign, side: Int) async throws -> UIImage? {
        guard let studio = try await openStudio() else { return nil }
        let medal = try await MedalMint.medal(design)
        // Turned so the edge shows, and leaning back so the face reflects the bright upper part of
        // the room. Much further round and it reflects a dark panel instead.
        medal.orientation = simd_quatf(angle: -0.22, axis: [0, 1, 0]) * simd_quatf(angle: -0.16, axis: [1, 0, 0])
        for old in Array(studio.stand.children) { old.removeFromParent() }
        studio.stand.addChild(medal)
        let lights = await MedalScene.light(medal)
        for light in lights { studio.stand.addChild(light) }

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm_srgb, width: side, height: side, mipmapped: false
        )
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        guard let texture = studio.device.makeTexture(descriptor: descriptor) else { return nil }
        let output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: texture))
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
            do {
                try studio.renderer.updateAndRender(deltaTime: 0, cameraOutput: output, onComplete: { _ in done.resume() })
            } catch {
                done.resume(throwing: error)
            }
        }
        return Self.image(from: texture, side: side)
    }

    private func openStudio() async throws -> Studio? {
        if let studio { return studio }
        guard let device = MTLCreateSystemDefaultDevice() else { return nil }
        let stand = Entity()
        let renderer = try MedalScene.renderer(of: stand, camera: MedalScene.camera(showing: 1.06, centeredAt: 0))
        let opened = Studio(renderer: renderer, stand: stand, device: device)
        studio = opened
        return opened
    }

    private static func image(from texture: any MTLTexture, side: Int) -> UIImage? {
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        texture.getBytes(&bytes, bytesPerRow: side * 4, from: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0)
        guard
            let provider = CGDataProvider(data: Data(bytes) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB),
            let image = CGImage(
                width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4, space: space,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
                decode: nil, shouldInterpolate: true, intent: .defaultIntent
            )
        else { return nil }
        return UIImage(cgImage: image)
    }
}
