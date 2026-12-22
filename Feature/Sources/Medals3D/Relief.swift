import CoreGraphics
import RealityKit
import SwiftUI

/// Raised lettering and pictures: a flat top with sides that slope outwards, as on a struck medal.
///
/// RealityKit can bevel an extrusion itself, but it ends the process on some outlines, among
/// them ordinary letters at small sizes. Names of exercises can be anything a person types, so
/// here it only fills in the flat top, and the sloping sides are made by hand.
struct Relief {
    /// Closed outlines with the filled area on their left.
    private(set) var contours: [[SIMD2<Float>]] = []

    var isEmpty: Bool { contours.isEmpty }

    init() {}

    /// Straight lines in place of curves, and overlapping pieces merged.
    init(_ outline: CGPath) {
        contours = Self.flatten(outline.normalized(using: .winding))
        // Fonts disagree on which way round an outline runs. Holes run against the shape they are
        // in and are smaller than it, so the total tells which way this one goes.
        if contours.reduce(0, { $0 + Self.area($1) }) < 0 {
            contours = contours.map { $0.reversed() }
        }
    }

    init(_ outline: Path) {
        self.init(outline.cgPath)
    }

    mutating func add(_ other: Relief, transform: CGAffineTransform) {
        contours += other.contours.map { contour in
            contour.map { point in
                let moved = CGPoint(x: CGFloat(point.x), y: CGFloat(point.y)).applying(transform)
                return SIMD2(Float(moved.x), Float(moved.y))
            }
        }
    }

    func transformed(by transform: CGAffineTransform) -> Relief {
        var result = Relief()
        result.add(self, transform: transform)
        return result
    }

    // MARK: Meshes

    /// - Parameters:
    ///   - height: How far the top stands above z = 0. The sides go on below it.
    ///   - slope: How far the foot of a side spreads beyond the top.
    @MainActor
    func meshes(height: Float, slope: Float) async throws -> [MeshResource] {
        var path = Path()
        for contour in contours {
            path.addLines(contour.map { CGPoint(x: CGFloat($0.x), y: CGFloat($0.y)) })
            path.closeSubpath()
        }
        var options = MeshResource.ShapeExtrusionOptions()
        // Centred on z = 0, so the top is at `height`.
        options.extrusionMethod = .linear(depth: height * 2)
        let top = try await MeshResource(extruding: path, extrusionOptions: options)
        let sides = try await MeshResource(from: [sides(height: height, slope: slope)])
        return [top, sides]
    }

    private func sides(height: Float, slope: Float) -> MeshDescriptor {
        var positions: [SIMD3<Float>] = [], normals: [SIMD3<Float>] = [], indices: [UInt32] = []
        for contour in contours {
            let count = contour.count
            let directions = contour.indices.map { simd_normalize(contour[($0 + 1) % count] - contour[$0]) }
            // Away from the filled area, which is on the left.
            let outward = directions.map { SIMD2($0.y, -$0.x) }
            let feet = contour.indices.map { index in
                let before = outward[(index + count - 1) % count], after = outward[index]
                // Far enough that both neighbouring sides keep their slope, within reason at a spike.
                let spread = min(1 / max(1 + simd_dot(before, after), 0.3), 1.6)
                return contour[index] + (before + after) * spread * slope
            }

            for index in contour.indices {
                let next = (index + 1) % count
                let own = outward[index]
                // A curve is shaded smoothly and a corner stays crisp.
                func facing(_ neighbour: SIMD2<Float>) -> SIMD3<Float> {
                    let flat = simd_dot(own, neighbour) > 0.8 ? simd_normalize(own + neighbour) : own
                    return simd_normalize(SIMD3(flat.x * height, flat.y * height, slope))
                }
                let start = facing(outward[(index + count - 1) % count]), end = facing(outward[next])
                let first = UInt32(positions.count)
                positions += [
                    SIMD3(contour[index], height), SIMD3(feet[index], 0), SIMD3(feet[next], 0), SIMD3(contour[next], height),
                ]
                normals += [start, start, end, end]
                indices += [first, first + 1, first + 2, first, first + 2, first + 3]
            }
        }
        var descriptor = MeshDescriptor(name: "sides")
        descriptor.positions = MeshBuffer(positions)
        descriptor.normals = MeshBuffer(normals)
        descriptor.primitives = .triangles(indices)
        return descriptor
    }

    // MARK: Outlines

    private static func area(_ contour: [SIMD2<Float>]) -> Float {
        contour.indices.reduce(0) { sum, index in
            let a = contour[index], b = contour[(index + 1) % contour.count]
            return sum + (a.x * b.y - b.x * a.y) / 2
        }
    }

    private static func flatten(_ path: CGPath) -> [[SIMD2<Float>]] {
        let extent = max(path.boundingBoxOfPath.width, path.boundingBoxOfPath.height)
        guard extent > 0, extent.isFinite else { return [] }
        // Points closer than this are one point: a side with no length has no direction.
        let nearest = Float(extent) * 0.000_5

        var contours: [[SIMD2<Float>]] = [], current: [SIMD2<Float>] = []
        func finish() {
            while let first = current.first, let last = current.last, current.count > 1, simd_distance(first, last) < nearest {
                current.removeLast()
            }
            if current.count > 2, abs(area(current)) > nearest * nearest { contours.append(current) }
            current = []
        }
        func add(_ point: SIMD2<Float>) {
            if let last = current.last, simd_distance(last, point) < nearest { return }
            current.append(point)
        }
        func vector(_ point: CGPoint) -> SIMD2<Float> { SIMD2(Float(point.x), Float(point.y)) }

        let steps = 6
        path.applyWithBlock { pointer in
            let points = pointer.pointee.points
            switch pointer.pointee.type {
            case .moveToPoint:
                finish()
                add(vector(points[0]))
            case .addLineToPoint: add(vector(points[0]))
            case .addQuadCurveToPoint:
                guard let start = current.last else { return }
                let control = vector(points[0]), end = vector(points[1])
                for step in 1...steps {
                    let t = Float(step) / Float(steps), u = 1 - t
                    let from = start * (u * u), through = control * (2 * u * t)
                    add(from + through + end * (t * t))
                }
            case .addCurveToPoint:
                guard let start = current.last else { return }
                let first = vector(points[0]), second = vector(points[1]), end = vector(points[2])
                for step in 1...steps {
                    let t = Float(step) / Float(steps), u = 1 - t
                    let from = start * (u * u * u), one = first * (3 * u * u * t), two = second * (3 * u * t * t)
                    add(from + one + two + end * (t * t * t))
                }
            case .closeSubpath: finish()
            @unknown default: break
            }
        }
        finish()
        return contours
    }
}
