import CoreMotion
import Foundation
import simd

/// How a medal hangs and turns. A drag turns it, letting go lets it run on, and it settles on
/// whichever face is nearest. Tilting the phone leans it, which is what moves the light.
@MainActor
final class MedalSpin {
    /// False when the person has asked for less motion: it then only moves under a finger.
    var isLively = true

    private var angle: Float = -0.4
    private var velocity: Float = 0
    private var isHeld = false
    private var clock: Float = 0
    /// The face it is heading for, counted in half turns.
    private var face: Float?
    private let motion = CMMotionManager()

    func startSensing() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1 / 60
        motion.startDeviceMotionUpdates()
    }

    func stopSensing() {
        motion.stopDeviceMotionUpdates()
    }

    func drag(by points: CGFloat) {
        isHeld = true
        face = nil
        angle += Float(points) * Self.turnPerPoint
    }

    func release(at pointsPerSecond: CGFloat) {
        isHeld = false
        velocity = isLively ? Float(pointsPerSecond) * Self.turnPerPoint : 0
    }

    func turnOver() {
        face = (angle / .pi).rounded() + 1
        if !isLively { angle = (face ?? 0) * .pi }
    }

    /// Moves on by one frame and returns how the medal should sit.
    func step(_ seconds: Float) -> simd_quatf {
        // A long gap, such as coming back to the app, must not fling it.
        let time = min(seconds, 1 / 30)
        clock += time
        if !isHeld {
            let target = (face ?? (angle / .pi).rounded()) * .pi
            velocity += ((target - angle) * 14 - velocity * 2.6) * time
            angle += velocity * time
            if let face, abs(angle - face * .pi) < 0.3 { self.face = nil }
        }

        var lean = SIMD2<Float>.zero
        if isLively {
            if let gravity = motion.deviceMotion?.gravity {
                // A phone is usually held leaning back a little.
                lean = SIMD2(Float(gravity.y + 0.7) * 0.5, Float(gravity.x) * 0.7)
            } else {
                lean = SIMD2(cos(clock * 0.7) * 0.07, sin(clock * 0.9) * 0.16)
            }
        }
        return simd_quatf(angle: lean.x, axis: [1, 0, 0]) * simd_quatf(angle: angle + lean.y, axis: [0, 1, 0])
    }

    private static let turnPerPoint: Float = 0.011
}
