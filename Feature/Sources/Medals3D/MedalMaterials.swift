import Metal
import RealityKit
import UIKit

/// Metal, enamel and cloth.
@MainActor
enum MedalMaterials {
    enum Surface {
        /// Rims and lettering.
        case polished
        /// The ground behind the number.
        case blasted
    }

    static func metal(_ finish: MedalDesign.Finish, _ surface: Surface) async -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        let color: UIColor =
            switch finish {
            case .gold: UIColor(red: 1.0, green: 0.76, blue: 0.30, alpha: 1)
            case .silver: UIColor(red: 0.82, green: 0.83, blue: 0.86, alpha: 1)
            case .bronze: UIColor(red: 0.66, green: 0.40, blue: 0.24, alpha: 1)
            case .unstruck: UIColor(red: 0.30, green: 0.32, blue: 0.36, alpha: 1)
            case .steel: UIColor(red: 0.86, green: 0.87, blue: 0.90, alpha: 1)
            }
        material.baseColor = .init(tint: color)
        material.metallic = 1.0
        // Bronze has lost its polish, and bare metal never had any.
        let isDull = finish == .bronze || finish == .unstruck
        switch surface {
        case .polished: material.roughness = isDull ? 0.36 : 0.2
        case .blasted:
            material.roughness = isDull ? 0.55 : 0.42
            // Darker than the lettering, so the number reads at the size of a thumbnail. Bronze has
            // no enamel to set its lettering off, and old bronze darkens most where it is lowest.
            let ground: CGFloat =
                switch finish {
                case .gold: 0.86
                case .silver: 0.62
                case .steel: 0.5
                case .bronze, .unstruck: 0.5
                }
            material.baseColor = .init(tint: color.darkened(to: ground))
            if let grain = await grain() {
                let sampler = MTLSamplerDescriptor()
                sampler.sAddressMode = .repeat
                sampler.tAddressMode = .repeat
                sampler.minFilter = .linear
                sampler.magFilter = .linear
                sampler.mipFilter = .linear
                sampler.maxAnisotropy = 8
                material.normal = .init(texture: .init(grain, sampler: .init(sampler)))
                material.textureCoordinateTransform = .init(scale: [2, 2])
            }
        }
        return material
    }

    /// The coloured ring behind the lettering. Bronze and bare metal have none.
    static func enamel(_ finish: MedalDesign.Finish) -> PhysicallyBasedMaterial? {
        let color: UIColor
        switch finish {
        case .gold: color = UIColor(red: 0, green: 0.36, blue: 0.85, alpha: 1)
        case .silver: color = UIColor(red: 0.03, green: 0.07, blue: 0.16, alpha: 1)
        case .steel: color = UIColor(red: 0.58, green: 0.03, blue: 0.07, alpha: 1)
        case .bronze, .unstruck: return nil
        }
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.metallic = 0.0
        material.roughness = 0.35
        material.clearcoat = 1.0
        material.clearcoatRoughness = 0.06
        return material
    }

    static func cloth(_ color: UIColor) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.metallic = 0.0
        material.roughness = 0.95
        return material
    }

    // MARK: Generated images

    private static var grainTask: Task<TextureResource?, Never>?

    /// A fine sand-blasted roughness, made once and shared.
    private static func grain() async -> TextureResource? {
        if let grainTask { return await grainTask.value }
        let task = Task { () -> TextureResource? in
            guard let image = await Task.detached(operation: { grainImage(side: 512) }).value else { return nil }
            return try? await TextureResource(image: image, options: .init(semantic: .normal))
        }
        grainTask = task
        return await task.value
    }

    /// Smoothed noise, turned into the direction each point of the surface faces.
    private nonisolated static func grainImage(side: Int) -> CGImage? {
        let noise = (0..<(side * side)).map { _ in Float.random(in: 0...1) }
        func at(_ values: [Float], _ x: Int, _ y: Int) -> Float { values[((y + side) % side) * side + (x + side) % side] }

        var height = noise
        for y in 0..<side {
            for x in 0..<side {
                var sum: Float = 0
                for dy in -1...1 { for dx in -1...1 { sum += at(noise, x + dx, y + dy) } }
                height[y * side + x] = sum / 9
            }
        }

        var bytes = [UInt8](repeating: 255, count: side * side * 4)
        for y in 0..<side {
            for x in 0..<side {
                let slope = SIMD2(at(height, x + 1, y) - at(height, x - 1, y), at(height, x, y + 1) - at(height, x, y - 1))
                let facing = simd_normalize(SIMD3<Float>(-slope.x, -slope.y, 1)) * 0.5 + 0.5
                for channel in 0..<3 { bytes[(y * side + x) * 4 + channel] = UInt8(facing[channel] * 255) }
            }
        }
        guard let data = CGDataProvider(data: Data(bytes) as CFData), let space = CGColorSpace(name: CGColorSpace.linearSRGB) else {
            return nil
        }
        return CGImage(
            width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: data, decode: nil,
            shouldInterpolate: false, intent: .defaultIntent
        )
    }

    private static var studioTask: Task<EnvironmentResource?, Never>?

    /// The room the metal reflects: a photographer's light tent, bright above, dark below, with
    /// soft boxes and dark panels between them. Without something to reflect, metal looks like
    /// brown plastic.
    static func studio() async -> EnvironmentResource? {
        if let studioTask { return await studioTask.value }
        let task = Task { () -> EnvironmentResource? in
            guard let image = studioImage() else { return nil }
            return try? await EnvironmentResource(equirectangular: image, withName: "Medal studio")
        }
        studioTask = task
        return await task.value
    }

    private static func studioImage() -> CGImage? {
        let size = CGSize(width: 1024, height: 512)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let context = renderer.cgContext
            let stops: [(CGFloat, UIColor)] = [
                (0, UIColor(white: 0.95, alpha: 1)), (0.38, UIColor(white: 0.80, alpha: 1)),
                (0.54, UIColor(white: 0.64, alpha: 1)), (0.8, UIColor(red: 0.16, green: 0.13, blue: 0.11, alpha: 1)),
            ]
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: stops.map(\.1.cgColor) as CFArray, locations: stops.map(\.0)
            ) {
                context.drawLinearGradient(
                    gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [.drawsAfterEndLocation]
                )
            }
            func panel(_ rect: CGRect, _ level: CGFloat, blur: CGFloat) {
                let color = UIColor(white: level, alpha: 1).cgColor
                context.setShadow(offset: .zero, blur: blur, color: color)
                context.setFillColor(color)
                context.fill(rect)
            }
            for x in stride(from: CGFloat(0), through: size.width, by: 256) {
                panel(CGRect(x: x - 46, y: 90, width: 92, height: 120), 1, blur: 30)
            }
            for x in stride(from: CGFloat(128), through: size.width, by: 256) {
                panel(CGRect(x: x - 30, y: 150, width: 60, height: 240), 0.2, blur: 24)
            }
        }.cgImage
    }
}

extension UIColor {
    fileprivate func darkened(to fraction: CGFloat) -> UIColor {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return UIColor(red: red * fraction, green: green * fraction, blue: blue * fraction, alpha: alpha)
    }
}
