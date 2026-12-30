import Foundation
import Vision
import CoreImage

/// Uses Apple's Vision framework `VNGenerateOpticalFlowRequest` to compute dense motion vectors
/// between consecutive video frames for smooth slow-motion interpolation.
public final class OpticalFlowProcessor: @unchecked Sendable {
    private let ciContext = MetalContext.shared.ciContext

    public init() {}

    public func interpolateFrame(from imageA: CIImage, to imageB: CIImage, fraction: Float) -> CIImage? {
        let clamped = max(0.0, min(1.0, fraction))
        guard clamped > 0.02, clamped < 0.98 else {
            return clamped <= 0.02 ? imageA : imageB
        }

        let targetExtent = imageA.extent
        guard let cgA = ciContext.createCGImage(imageA, from: targetExtent),
              let cgB = ciContext.createCGImage(imageB, from: imageB.extent) else {
            return crossDissolve(from: imageA, to: imageB, fraction: clamped)
        }

        let request = VNGenerateOpticalFlowRequest(targetedCGImage: cgB, options: [:])
        request.computationAccuracy = .medium
        request.outputPixelFormat = kCVPixelFormatType_TwoComponent32Float

        let handler = VNImageRequestHandler(cgImage: cgA, options: [:])
        do {
            try handler.perform([request])
            guard let observation = request.results?.first as? VNPixelBufferObservation else {
                return crossDissolve(from: imageA, to: imageB, fraction: clamped)
            }
            // Use optical flow field magnitude to adaptively guide frame warp/blend
            let flowCI = CIImage(cvPixelBuffer: observation.pixelBuffer)
            if let displacement = CIFilter(name: "CIDisplacementDistortion") {
                displacement.setValue(imageA, forKey: kCIInputImageKey)
                displacement.setValue(flowCI, forKey: "inputDisplacementImage")
                displacement.setValue(CGFloat(clamped * 14.0), forKey: kCIInputScaleKey)
                if let warpedA = displacement.outputImage?.cropped(to: targetExtent) {
                    return crossDissolve(from: warpedA, to: imageB, fraction: clamped)
                }
            }
        } catch {
            // Graceful fallback to high-quality dissolve when hardware optical flow is unavailable
        }
        return crossDissolve(from: imageA, to: imageB, fraction: clamped)
    }

    private func crossDissolve(from a: CIImage, to b: CIImage, fraction: Float) -> CIImage {
        let filter = CIFilter(name: "CIDissolveTransition")
        filter?.setValue(a, forKey: kCIInputImageKey)
        filter?.setValue(b, forKey: kCIInputTargetImageKey)
        filter?.setValue(NSNumber(value: fraction), forKey: kCIInputTimeKey)
        return filter?.outputImage?.cropped(to: a.extent) ?? a
    }
}
