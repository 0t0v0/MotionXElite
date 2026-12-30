import Foundation
import CoreGraphics
import CoreImage

/// Deterministic frame-coherent particle simulation engine.
/// Evaluates particle kinematics analytically per timestamp so scrubbing and exporting
/// produce identical, glitch-free motion without stateful drift.
public final class ParticleSimulationEngine: @unchecked Sendable {

    public init() {}

    public func renderParticles(
        type: VFXEffectType,
        time: Double,
        intensity: Double,
        density: Double,
        canvasSize: CGSize
    ) -> CIImage? {
        let width = max(64, Int(canvasSize.width))
        let height = max(64, Int(canvasSize.height))
        let particleCount = max(20, Int(280.0 * max(0.1, density)))

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.setBlendMode(.plusLighter)

        for i in 0..<particleCount {
            let seed = Double(i) * 1.61803398875
            let h1 = fract(sin(seed * 91.7) * 43758.5453)
            let h2 = fract(sin(seed * 173.3) * 24634.6345)
            let h3 = fract(sin(seed * 311.1) * 19532.1923)

            let lifeDuration = 2.0 + h3 * 3.5
            let age = fract((time + h1 * lifeDuration) / lifeDuration)
            let fade = sin(age * .pi)

            let xNorm: Double
            let yNorm: Double
            let radius: CGFloat
            let r: CGFloat, g: CGFloat, b: CGFloat

            switch type {
            case .magicalParticles:
                let swirlAngle = seed * 6.283 + time * (0.6 + h2)
                xNorm = fract(h1 + cos(swirlAngle) * 0.08 * age)
                yNorm = fract(h2 + age * 0.35 + sin(swirlAngle) * 0.04)
                radius = CGFloat(2.0 + h3 * 6.5)
                r = 1.0; g = CGFloat(0.75 + 0.25 * h1); b = CGFloat(0.3 + 0.7 * h2)
            case .floatingParticles:
                xNorm = fract(h1 + sin(time * 0.5 + seed) * 0.06)
                yNorm = fract(h2 + time * (0.04 + h3 * 0.05))
                radius = CGFloat(1.5 + h3 * 5.0)
                r = 0.95; g = 0.88; b = 0.72
            default: // particleSimulation emitter
                let vx = (h1 - 0.5) * 0.9
                let vy = 0.35 + h2 * 0.65
                let gravity = -0.45
                xNorm = 0.5 + vx * age
                yNorm = 0.15 + vy * age + 0.5 * gravity * age * age
                radius = CGFloat(2.5 + h3 * 5.5)
                r = 1.0; g = CGFloat(0.55 + 0.4 * (1.0 - age)); b = CGFloat(0.15 + 0.5 * h3)
            }

            let alpha = CGFloat(fade * intensity * (0.45 + 0.55 * h3))
            guard alpha > 0.01 else { continue }
            let cx = CGFloat(xNorm) * CGFloat(width)
            let cy = CGFloat(yNorm) * CGFloat(height)

            ctx.setFillColor(CGColor(red: r, green: g, blue: b, alpha: alpha))
            ctx.fillEllipse(in: CGRect(x: cx - radius, y: cy - radius, width: radius * 2, height: radius * 2))
        }

        guard let cg = ctx.makeImage() else { return nil }
        return CIImage(cgImage: cg)
    }

    private func fract(_ x: Double) -> Double {
        x - floor(x)
    }
}
