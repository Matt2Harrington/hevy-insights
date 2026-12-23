import RealityKit
import SwiftUI

/// Strikes medals: a round body shared by all of them, and each one's own lettering.
///
/// A medal has a radius of 0.5, sits at the origin and faces +z.
@MainActor
enum MedalMint {
    static func medal(_ design: MedalDesign) async throws -> Entity {
        let polished = await MedalMaterials.metal(design.finish, .polished)
        let medal = Entity()

        // The body is the same for every medal, so its meshes are made once.
        medal.addChild(try await shared("edge", MedalOutlines.reeded(0.5, teeth: 132, depth: 0.006), depth: 0.075, bevel: 0.012, polished))
        medal.addChild(try await shared("rim", MedalOutlines.ring(0.462, width: 0.044), depth: 0.13, bevel: 0.014, polished))
        medal.addChild(try await shared("inner rim", MedalOutlines.ring(0.312, width: 0.014), depth: 0.108, bevel: 0.005, polished))
        let ground = await MedalMaterials.metal(design.finish, .blasted)
        medal.addChild(ModelEntity(mesh: try await groundMesh(), materials: [ground]))
        let band = MedalMaterials.enamel(design.finish) ?? ground
        medal.addChild(try await shared("band", MedalOutlines.ring(0.378, width: 0.124), depth: 0.082, bevel: 0.002, band))

        let front = Entity()
        front.addChild(
            try await raised(
                MedalOutlines.arc(design.title, size: 0.066, minimumSize: 0.04, radius: 0.378, maxAngle: 3.5, side: .top),
                height: 0.0125, bevel: 0.003, polished
            )
        )
        front.addChild(
            try await raised(
                MedalOutlines.arc(design.caption, size: 0.05, minimumSize: 0.036, radius: 0.378, maxAngle: 2.2, side: .bottom),
                height: 0.0125, bevel: 0.0025, polished
            )
        )
        let emblem = Relief(MedalOutlines.emblem(design.emblem)).transformed(by: CGAffineTransform(translationX: 0, y: 0.17))
        front.addChild(try await raised(emblem, height: 0.013, bevel: 0.004, polished))
        front.addChild(
            try await raised(
                MedalOutlines.line(design.value, size: 0.215, maxWidth: 0.47, y: -0.075), height: 0.018, bevel: 0.006, polished
            )
        )
        front.addChild(
            try await raised(MedalOutlines.line(design.unit, size: 0.075, maxWidth: 0.3, y: -0.195), height: 0.012, bevel: 0.003, polished)
        )
        medal.addChild(front)

        let back = Entity()
        back.addChild(
            try await raised(MedalOutlines.line(design.backTitle, size: 0.06, maxWidth: 0.4, y: 0.06), height: 0.01, bevel: 0.003, polished)
        )
        back.addChild(
            try await raised(MedalOutlines.line(design.backDetail, size: 0.085, maxWidth: 0.52, y: -0.06), height: 0.011, bevel: 0.003, polished)
        )
        back.orientation = simd_quatf(angle: .pi, axis: [0, 1, 0])
        medal.addChild(back)
        return medal
    }

    /// Two crossing straps of cloth and the metal that joins them to the medal.
    static func ribbon(_ finish: MedalDesign.Finish) async throws -> Entity {
        let polished = await MedalMaterials.metal(finish, .polished)
        let ribbon = Entity()
        let loop = try await shared("loop", MedalOutlines.ring(0.05, width: 0.022), depth: 0.03, bevel: 0.008, polished)
        loop.position.y = 0.535
        ribbon.addChild(loop)
        let bar = Path(roundedRect: CGRect(x: -0.17, y: 0.575, width: 0.34, height: 0.04), cornerRadius: 0.02)
        ribbon.addChild(try await shared("bar", bar, depth: 0.05, bevel: 0.012, polished))

        let navy = UIColor(red: 0.02, green: 0.05, blue: 0.12, alpha: 1)
        let white = UIColor(white: 0.92, alpha: 1)
        let middle = finish == .steel
            ? UIColor(red: 0.72, green: 0.05, blue: 0.09, alpha: 1) : UIColor(red: 0, green: 0.45, blue: 0.95, alpha: 1)
        let stripes: [(x: CGFloat, width: CGFloat, color: UIColor)] = [
            (-0.14, 0.05, navy), (-0.09, 0.05, white), (-0.04, 0.08, middle), (0.04, 0.05, white), (0.09, 0.05, navy),
        ]
        for side in [CGFloat(-1), 1] {
            for (index, stripe) in stripes.enumerated() {
                let lean = side * 0.42
                var outline = Path()
                outline.addLines([
                    CGPoint(x: stripe.x, y: 0.6), CGPoint(x: stripe.x + stripe.width, y: 0.6),
                    CGPoint(x: stripe.x + stripe.width + lean, y: 1.6), CGPoint(x: stripe.x + lean, y: 1.6),
                ])
                outline.closeSubpath()
                let strap = try await shared(
                    "strap \(side) \(index)", outline, depth: 0.012, bevel: 0, MedalMaterials.cloth(stripe.color)
                )
                strap.position.z = side < 0 ? -0.014 : 0.008
                ribbon.addChild(strap)
            }
        }
        return ribbon
    }

    // MARK: Meshes

    private static var sharedMeshes: [String: MeshResource] = [:]

    /// A piece that runs through the middle of the medal, `depth` thick from front to back.
    private static func shared(
        _ name: String, _ outline: Path, depth: Float, bevel: Float, _ material: PhysicallyBasedMaterial
    ) async throws -> ModelEntity {
        let mesh: MeshResource
        if let made = sharedMeshes[name] {
            mesh = made
        } else {
            mesh = try await extrude(outline, depth: depth, bevel: bevel)
            sharedMeshes[name] = mesh
        }
        return entity(mesh, material)
    }

    /// Lettering that stands `height` above the ground of the face.
    private static func raised(
        _ relief: Relief, height: Float, bevel: Float, _ material: PhysicallyBasedMaterial
    ) async throws -> Entity {
        let lettering = Entity()
        lettering.position.z = faceHeight
        // Text with nothing to draw, such as a name made of emoji.
        guard !relief.isEmpty else { return lettering }
        let enlarged = relief.transformed(by: CGAffineTransform(scaleX: CGFloat(enlargement), y: CGFloat(enlargement)))
        for mesh in try await enlarged.meshes(height: height * enlargement, slope: bevel * enlargement) {
            lettering.addChild(entity(mesh, material))
        }
        return lettering
    }

    /// Where the ground of either face lies.
    private static let faceHeight: Float = 0.0405

    /// Meshes are made this many times too large and shrunk by the entity that shows them.
    /// At their real size the smallest letters are too fine to come out clean.
    private static let enlargement: Float = 20

    private static func entity(_ mesh: MeshResource, _ material: PhysicallyBasedMaterial) -> ModelEntity {
        let entity = ModelEntity(mesh: mesh, materials: [material])
        entity.scale = SIMD3(repeating: 1 / enlargement)
        return entity
    }

    /// Only for the outlines fixed in this file. RealityKit's bevels are not safe on any others;
    /// see `Relief`.
    private static func extrude(_ outline: Path, depth: Float, bevel: Float) async throws -> MeshResource {
        let outline = outline.applying(CGAffineTransform(scaleX: CGFloat(enlargement), y: CGFloat(enlargement)))
        let depth = depth * enlargement, bevel = bevel * enlargement
        var options = MeshResource.ShapeExtrusionOptions()
        // Bevels are added on top of the depth at both ends.
        options.extrusionMethod = .linear(depth: max(depth - 2 * bevel, 0.001 * enlargement))
        options.chamferRadius = bevel
        options.boundaryResolution = .uniformSegmentsPerSpan(segmentCount: 4)
        options.chamferResolution = .uniformSegmentsPerSpan(segmentCount: 2)
        return try await MeshResource(extruding: outline, extrusionOptions: options)
    }

    /// Both faces' grounds. Made by hand because the grain needs texture coordinates.
    private static func groundMesh() async throws -> MeshResource {
        if let made = sharedMeshes["ground"] { return made }
        let steps = 120, radius: Float = 0.306
        var positions: [SIMD3<Float>] = [], normals: [SIMD3<Float>] = [], coordinates: [SIMD2<Float>] = [], indices: [UInt32] = []
        for side: Float in [1, -1] {
            let center = UInt32(positions.count)
            positions.append([0, 0, side * faceHeight])
            coordinates.append([0.5, 0.5])
            for step in 0..<steps {
                let angle = Float(step) / Float(steps) * 2 * .pi
                positions.append([cos(angle) * radius, sin(angle) * radius, side * faceHeight])
                coordinates.append([0.5 + cos(angle) * side / 2, 0.5 + sin(angle) / 2])
                let here = center + 1 + UInt32(step), next = center + 1 + UInt32((step + 1) % steps)
                indices += side > 0 ? [center, here, next] : [center, next, here]
            }
            normals += Array(repeating: [0, 0, side], count: steps + 1)
        }
        var descriptor = MeshDescriptor(name: "ground")
        descriptor.positions = MeshBuffer(positions)
        descriptor.normals = MeshBuffer(normals)
        descriptor.textureCoordinates = MeshBuffer(coordinates)
        descriptor.primitives = .triangles(indices)
        let mesh = try await MeshResource(from: [descriptor])
        sharedMeshes["ground"] = mesh
        return mesh
    }
}
