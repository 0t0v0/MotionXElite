import Foundation

/// High-precision keyframe interpolation engine supporting Linear, Hold, Ease In/Out,
/// custom Cubic Bézier curves (solved via Newton-Raphson), Spring physics, and 2D/3D Motion Paths.
public enum KeyframeEvaluator {

    public static func evaluate(
        keyframes: [Keyframe],
        at time: Double,
        defaultValue: Double
    ) -> Double {
        guard !keyframes.isEmpty else { return defaultValue }
        let sorted = keyframes.sorted { $0.time < $1.time }
        if time <= sorted.first!.time { return sorted.first!.value }
        if time >= sorted.last!.time { return sorted.last!.value }

        for idx in 0..<(sorted.count - 1) {
            let k0 = sorted[idx]
            let k1 = sorted[idx + 1]
            if time >= k0.time && time <= k1.time {
                if k0.easing == .hold { return k0.value }
                let span = max(1e-6, k1.time - k0.time)
                let rawT = max(0.0, min(1.0, (time - k0.time) / span))
                let easedT = evaluateEasing(t: rawT, easing: k0.easing, bezier: k0.bezier)
                return k0.value + (k1.value - k0.value) * easedT
            }
        }
        return sorted.last!.value
    }

    public static func evaluateEasing(t: Double, easing: EasingType, bezier: CubicBezierCurve) -> Double {
        let clamped = max(0.0, min(1.0, t))
        switch easing {
        case .linear:
            return clamped
        case .hold:
            return 0.0
        case .easeIn, .easeOut, .easeInOut, .cubicBezier:
            return solveCubicBezierY(x: clamped, p1x: bezier.p1x, p1y: bezier.p1y, p2x: bezier.p2x, p2y: bezier.p2y)
        case .spring:
            // Damped harmonic spring response
            let omega = 12.0
            let zeta = 0.55
            return 1.0 - exp(-zeta * omega * clamped) * (cos(omega * clamped) + zeta * sin(omega * clamped))
        }
    }

    /// Solves B_x(u) = x for parameter u in [0, 1] using Newton-Raphson with bisection fallback,
    /// then evaluates B_y(u) for exact After Effects-style Graph Editor interpolation.
    public static func solveCubicBezierY(x: Double, p1x: Double, p1y: Double, p2x: Double, p2y: Double) -> Double {
        if x <= 0.0 { return 0.0 }
        if x >= 1.0 { return 1.0 }

        func sampleCurve(_ t: Double, _ p1: Double, _ p2: Double) -> Double {
            let u = 1.0 - t
            return 3.0 * u * u * t * p1 + 3.0 * u * t * t * p2 + t * t * t
        }
        func sampleDerivative(_ t: Double, _ p1: Double, _ p2: Double) -> Double {
            let u = 1.0 - t
            return 3.0 * u * u * p1 + 6.0 * u * t * (p2 - p1) + 3.0 * t * t * (1.0 - p2)
        }

        var t = x
        for _ in 0..<8 {
            let err = sampleCurve(t, p1x, p2x) - x
            if abs(err) < 1e-6 { break }
            let d = sampleDerivative(t, p1x, p2x)
            if abs(d) < 1e-6 { break }
            t = max(0.0, min(1.0, t - err / d))
        }

        // Bisection safety fallback for steep curves
        if abs(sampleCurve(t, p1x, p2x) - x) > 1e-4 {
            var lo = 0.0, hi = 1.0
            for _ in 0..<18 {
                let mid = 0.5 * (lo + hi)
                if sampleCurve(mid, p1x, p2x) < x { lo = mid } else { hi = mid }
            }
            t = 0.5 * (lo + hi)
        }

        return sampleCurve(t, p1y, p2y)
    }

    /// Evaluates a cubic Bézier 2D/3D spatial motion path and optional tangent orientation angle.
    public static func evaluateMotionPath(_ path: MotionPath, at time: Double) -> (x: Double, y: Double, z: Double, tangentDegrees: Double)? {
        let nodes = path.nodes.sorted { $0.time < $1.time }
        guard !nodes.isEmpty else { return nil }
        if nodes.count == 1 { return (nodes[0].x, nodes[0].y, nodes[0].z, 0) }
        if time <= nodes.first!.time { return (nodes.first!.x, nodes.first!.y, nodes.first!.z, 0) }
        if time >= nodes.last!.time { return (nodes.last!.x, nodes.last!.y, nodes.last!.z, 0) }

        for idx in 0..<(nodes.count - 1) {
            let a = nodes[idx]
            let b = nodes[idx + 1]
            if time >= a.time && time <= b.time {
                let t = (time - a.time) / max(1e-6, b.time - a.time)
                let u = 1.0 - t
                let c1x = a.x + a.handleOutX
                let c1y = a.y + a.handleOutY
                let c2x = b.x + b.handleInX
                let c2y = b.y + b.handleInY

                let px = u*u*u*a.x + 3*u*u*t*c1x + 3*u*t*t*c2x + t*t*t*b.x
                let py = u*u*u*a.y + 3*u*u*t*c1y + 3*u*t*t*c2y + t*t*t*b.y
                let pz = a.z + (b.z - a.z) * t

                let dx = 3*u*u*(c1x - a.x) + 6*u*t*(c2x - c1x) + 3*t*t*(b.x - c2x)
                let dy = 3*u*u*(c1y - a.y) + 6*u*t*(c2y - c1y) + 3*t*t*(b.y - c2y)
                let angleDeg = atan2(dy, dx) * 180.0 / .pi
                return (px, py, pz, angleDeg)
            }
        }
        return nil
    }
}
