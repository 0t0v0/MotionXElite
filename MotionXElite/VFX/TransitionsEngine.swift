import Foundation
import CoreImage
import CoreGraphics

/// GPU-accelerated transitions engine supporting Cinematic, Zoom, Whip Pan, Glitch,
/// Light Leak, Flash, Blur, Distortion, Radial Mask, and 3D Flip/Page Curl transitions.
public final class TransitionsEngine: @unchecked Sendable {

    public init() {}

    public func applyTransition(
        _ placement: TransitionPlacement,
        from sourceImage: CIImage,
        to targetImage: CIImage,
        progress rawProgress: Double,
        canvasRect: CGRect
    ) -> CIImage {
        let t = KeyframeEvaluator.evaluateEasing(
            t: rawProgress,
            easing: placement.easing,
            bezier: placement.easing.defaultControlPoints
        )
        let w = canvasRect.width
        let h = canvasRect.height

        switch placement.type {
        case .crossDissolve:
            return dissolve(from: sourceImage, to: targetImage, t: t, rect: canvasRect)

        case .dipToBlack:
            let black = CIImage(color: .black).cropped(to: canvasRect)
            if t < 0.5 {
                return dissolve(from: sourceImage, to: black, t: t * 2.0, rect: canvasRect)
            } else {
                return dissolve(from: black, to: targetImage, t: (t - 0.5) * 2.0, rect: canvasRect)
            }

        case .cinematicWipe:
            let splitX = w * CGFloat(t)
            let leftPart = targetImage.cropped(to: CGRect(x: 0, y: 0, width: splitX, height: h))
            return leftPart.composited(over: sourceImage).cropped(to: canvasRect)

        case .zoomIn, .zoomOut:
            let zoomFactor: CGFloat = placement.type == .zoomIn
                ? (1.0 + CGFloat(t) * 1.4 * CGFloat(placement.intensity))
                : (1.0 + CGFloat(1.0 - t) * 1.4 * CGFloat(placement.intensity))
            let zoomedSrc = scaleCentered(sourceImage, scale: zoomFactor, rect: canvasRect)
                .clampedToExtent()
                .applyingGaussianBlur(sigma: sin(t * .pi) * 14.0)
                .cropped(to: canvasRect)
            let zoomedDst = scaleCentered(targetImage, scale: max(0.4, 2.0 - zoomFactor * 0.5), rect: canvasRect)
                .cropped(to: canvasRect)
            return dissolve(from: zoomedSrc, to: zoomedDst, t: t, rect: canvasRect)

        case .whipPanLeft, .whipPanRight:
            let dir: CGFloat = placement.type == .whipPanLeft ? -1.0 : 1.0
            let shiftedSrc = sourceImage.transformed(by: CGAffineTransform(translationX: dir * w * CGFloat(t), y: 0))
            let shiftedDst = targetImage.transformed(by: CGAffineTransform(translationX: dir * w * CGFloat(t - 1.0), y: 0))
            let combined = shiftedDst.composited(over: shiftedSrc).cropped(to: canvasRect)
            let motionBlur = CIFilter(name: "CIMotionBlur")
            motionBlur?.setValue(combined, forKey: kCIInputImageKey)
            motionBlur?.setValue(CGFloat(sin(t * .pi) * 32.0 * placement.intensity), forKey: kCIInputRadiusKey)
            motionBlur?.setValue(0.0, forKey: kCIInputAngleKey)
            return motionBlur?.outputImage?.cropped(to: canvasRect) ?? combined

        case .glitchSlice:
            let peak = sin(t * .pi)
            let offset = CGFloat(peak * 45.0 * placement.intensity)
            let shifted = targetImage.transformed(by: CGAffineTransform(translationX: offset, y: 0))
            return dissolve(from: sourceImage, to: shifted, t: t, rect: canvasRect)

        case .lightLeakWarm, .flashWhite:
            let base = dissolve(from: sourceImage, to: targetImage, t: t, rect: canvasRect)
            let flashPeak = sin(t * .pi) * placement.intensity
            let flashColor = placement.type == .flashWhite
                ? CIColor(red: 1, green: 1, blue: 1, alpha: CGFloat(flashPeak))
                : CIColor(red: 1.0, green: 0.62, blue: 0.2, alpha: CGFloat(flashPeak * 0.85))
            let overlay = CIImage(color: flashColor).cropped(to: canvasRect)
            return overlay.composited(over: base).cropped(to: canvasRect)

        case .directionalBlur:
            let blurAmt = sin(t * .pi) * 24.0 * placement.intensity
            let blurred = dissolve(from: sourceImage, to: targetImage, t: t, rect: canvasRect)
                .clampedToExtent()
                .applyingGaussianBlur(sigma: blurAmt)
                .cropped(to: canvasRect)
            return blurred

        case .lensDistortion:
            let f = CIFilter(name: "CIBumpDistortion")
            let blended = dissolve(from: sourceImage, to: targetImage, t: t, rect: canvasRect)
            f?.setValue(blended, forKey: kCIInputImageKey)
            f?.setValue(CIVector(x: w * 0.5, y: h * 0.5), forKey: kCIInputCenterKey)
            f?.setValue(min(w, h) * 0.6, forKey: kCIInputRadiusKey)
            f?.setValue(sin(t * .pi) * 0.8 * placement.intensity, forKey: kCIInputScaleKey)
            return f?.outputImage?.cropped(to: canvasRect) ?? blended

        case .radialMask:
            let f = CIFilter(name: "CIModTransition")
            f?.setValue(sourceImage, forKey: kCIInputImageKey)
            f?.setValue(targetImage, forKey: kCIInputTargetImageKey)
            f?.setValue(CIVector(x: w * 0.5, y: h * 0.5), forKey: kCIInputCenterKey)
            f?.setValue(t, forKey: kCIInputTimeKey)
            return f?.outputImage?.cropped(to: canvasRect) ?? dissolve(from: sourceImage, to: targetImage, t: t, rect: canvasRect)

        case .cube3DFlip, .pageCurl3D:
            let filterName = placement.type == .pageCurl3D ? "CIPageCurlTransition" : "CIBarsSwipeTransition"
            let f = CIFilter(name: filterName)
            f?.setValue(sourceImage, forKey: kCIInputImageKey)
            f?.setValue(targetImage, forKey: kCIInputTargetImageKey)
            f?.setValue(t, forKey: kCIInputTimeKey)
            if placement.type == .pageCurl3D {
                f?.setValue(CIVector(cgRect: canvasRect), forKey: kCIInputExtentKey)
            }
            return f?.outputImage?.cropped(to: canvasRect) ?? dissolve(from: sourceImage, to: targetImage, t: t, rect: canvasRect)
        }
    }

    private func dissolve(from a: CIImage, to b: CIImage, t: Double, rect: CGRect) -> CIImage {
        let f = CIFilter(name: "CIDissolveTransition")
        f?.setValue(a, forKey: kCIInputImageKey)
        f?.setValue(b, forKey: kCIInputTargetImageKey)
        f?.setValue(t, forKey: kCIInputTimeKey)
        return f?.outputImage?.cropped(to: rect) ?? b
    }

    private func scaleCentered(_ image: CIImage, scale: CGFloat, rect: CGRect) -> CIImage {
        let cx = rect.midX
        let cy = rect.midY
        var tr = CGAffineTransform(translationX: cx, y: cy)
        tr = tr.scaledBy(x: scale, y: scale)
        tr = tr.translatedBy(x: -cx, y: -cy)
        return image.transformed(by: tr)
    }
}
