import CoreGraphics
import RealityKit

/// The lights every medal is seen under, live or photographed.
@MainActor
enum MedalScene {
    /// How much of a live medal's scene fits top to bottom, and the height it is centred on: the
    /// medal in the lower part, with its ribbon running off the top.
    static let stageHeight: Float = 1.5
    static let stageCenter: Float = 0.18

    /// Lights `subject` and returns the lights to add beside it.
    static func light(_ subject: Entity) async -> [Entity] {
        let room = Entity()
        if let studio = await MedalMaterials.studio() {
            room.components.set(ImageBasedLightComponent(source: .single(studio), intensityExponent: 1.1))
            receive(from: room, subject)
        }
        // One lamp from the upper left, whose shadows give the lettering its depth.
        let lamp = DirectionalLight()
        lamp.light.intensity = 2_600
        lamp.shadow = DirectionalLightComponent.Shadow(maximumDistance: 6, depthBias: 1)
        lamp.look(at: .zero, from: [-1.2, 1.8, 2.4], relativeTo: nil)
        return [room, lamp]
    }

    private static func receive(from room: Entity, _ entity: Entity) {
        entity.components.set(ImageBasedLightReceiverComponent(imageBasedLight: room))
        for child in entity.children { receive(from: room, child) }
    }

    /// Draws `subject` on a clear background.
    static func renderer(of subject: Entity, camera: PerspectiveCamera) throws -> RealityRenderer {
        let renderer = try RealityRenderer()
        renderer.entities.append(contentsOf: [subject, camera])
        renderer.activeCamera = camera
        renderer.cameraSettings.colorBackground = .color(CGColor(red: 0, green: 0, blue: 0, alpha: 0))
        renderer.cameraSettings.antialiasing = .multisample4X
        return renderer
    }

    /// - Parameter height: How much of the scene, in medal radii doubled, fits top to bottom.
    static func camera(showing height: Float, centeredAt y: Float) -> PerspectiveCamera {
        let camera = PerspectiveCamera()
        camera.camera.fieldOfViewInDegrees = lensAngle
        aim(camera, showing: height, centeredAt: y)
        return camera
    }

    static func aim(_ camera: PerspectiveCamera, showing height: Float, centeredAt y: Float) {
        camera.position = [0, y, height / 2 / tan(lensAngle / 2 * .pi / 180)]
    }

    /// A long lens, so the rim does not bulge.
    private static let lensAngle: Float = 24
}
