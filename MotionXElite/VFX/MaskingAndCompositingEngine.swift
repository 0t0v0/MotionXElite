import Foundation
import Metal
import CoreImage
import CoreGraphics
import Vision
import simd

/// Executes GPU multi-layer compositing with all 16 blend modes, analytical shape masks,
/// rasterized animated Bézier/freeform masks, Vision AI person segmentation mattes,
/// YCbCr Chroma Key (Green/Blue screen + spill suppression), and Luma Key.
public final class MaskingAndCompositingEngine: @unchecked Sendable {
    private let metal = MetalContext.shared

    public init() {}

    public func composite(
        foreground: CIImage,
        over background: CIImage,
        clip: TimelineClip,
        opacity: Double,
        localTime: Double,
        canvasRect: CGRect
    ) -> CIImage {
        let activeMask = clip.masks.first(where: \.isEnabled)
        let needsCustomGPU = clip.blendMode != .normal
            || activeMask != nil
            || (clip.chromaKey?.isEnabled == true)
            || (clip.lumaKey?.isEnabled == true)
            || opacity < 0.999

        if !needsCustomGPU {
            return foreground.composited(over: background).cropped(to: canvasRect)
        }

        guard let pipeline = metal.computePipeline(named: "composite_layer"),
              let queue = metal.commandQueue else {
            return fallbackCoreImageComposite(foreground: foreground, over: background, opacity: opacity, canvasRect: canvasRect)
        }

        let w = max(1, Int(canvasRect.width))
        let h = max(1, Int(canvasRect.height))
        guard let bgTex = metal.makeRenderTexture(width: w, height: h),
              let fgTex = metal.makeRenderTexture(width: w, height: h),
              let outTex = metal.makeRenderTexture(width: w, height: h),
              let cmdBuffer = queue.makeCommandBuffer() else {
            return fallbackCoreImageComposite(foreground: foreground, over: background, opacity: opacity, canvasRect: canvasRect)
        }

        let rgbSpace = CGColorSpaceCreateDeviceRGB()
        metal.ciContext.render(background, to: bgTex, commandBuffer: cmdBuffer, bounds: canvasRect, colorSpace: rgbSpace)
        metal.ciContext.render(foreground, to: fgTex, commandBuffer: cmdBuffer, bounds: canvasRect, colorSpace: rgbSpace)

        var maskTexture: MTLTexture? = metal.defaultWhiteMaskTexture()
        var maskShapeMode: Int32 = 0

        if let mask = activeMask {
            switch mask.shape {
            case .rectangle:
                maskShapeMode = 1
            case .circle:
                maskShapeMode = 2
            case .freeform, .bezier:
                maskShapeMode = 3
                if let rasterized = rasterizeBezierMask(mask, at: localTime, size: canvasRect.size),
                   let mTex = metal.makeRenderTexture(width: w, height: h, pixelFormat: .bgra8Unorm) {
                    metal.ciContext.render(rasterized, to: mTex, commandBuffer: cmdBuffer, bounds: canvasRect, colorSpace: rgbSpace)
                    maskTexture = mTex
                }
            case .aiSubject:
                maskShapeMode = 3
                if let aiMatte = generateAISubjectMatte(for: foreground, canvasRect: canvasRect),
                   let mTex = metal.makeRenderTexture(width: w, height: h, pixelFormat: .bgra8Unorm) {
                    metal.ciContext.render(aiMatte, to: mTex, commandBuffer: cmdBuffer, bounds: canvasRect, colorSpace: rgbSpace)
                    maskTexture = mTex
                }
            }
        }

        let chroma = clip.chromaKey
        let luma = clip.lumaKey
        let maskFeather = KeyframeEvaluator.evaluate(
            keyframes: clip.keyframes[.maskFeather] ?? [],
            at: localTime,
            defaultValue: activeMask?.feather ?? 0.02
        )
        let maskExpansion = KeyframeEvaluator.evaluate(
            keyframes: clip.keyframes[.maskExpansion] ?? [],
            at: localTime,
            defaultValue: activeMask?.expansion ?? 0.0
        )

        var uniforms = CompositorUniforms(
            blendMode: clip.blendMode.metalIndex,
            opacity: Float(max(0.0, min(1.0, opacity))),
            maskShape: maskShapeMode,
            maskInverted: (activeMask?.isInverted == true) ? 1 : 0,
            maskCenter: SIMD2<Float>(Float(activeMask?.centerX ?? 0.5), Float(activeMask?.centerY ?? 0.5)),
            maskSize: SIMD2<Float>(Float(activeMask?.width ?? 0.5), Float(activeMask?.height ?? 0.5)),
            maskRotation: Float((activeMask?.rotation ?? 0.0) * .pi / 180.0),
            maskFeather: Float(maskFeather),
            maskExpansion: Float(maskExpansion),
            cornerRadius: Float(activeMask?.cornerRadius ?? 0.0),
            chromaEnabled: (chroma?.isEnabled == true) ? 1 : 0,
            chromaKeyColor: SIMD3<Float>(Float(chroma?.keyRed ?? 0.05), Float(chroma?.keyGreen ?? 0.85), Float(chroma?.keyBlue ?? 0.12)),
            chromaTolerance: Float(chroma?.tolerance ?? 0.32),
            chromaSoftness: Float(chroma?.softness ?? 0.12),
            chromaSpill: Float(chroma?.spillSuppression ?? 0.5),
            lumaEnabled: (luma?.isEnabled == true) ? 1 : 0,
            lumaLow: Float(luma?.lowThreshold ?? 0.0),
            lumaHigh: Float(luma?.highThreshold ?? 0.18),
            lumaSoftness: Float(luma?.softness ?? 0.08),
            lumaInvert: (luma?.invert == true) ? 1 : 0
        )

        guard let encoder = cmdBuffer.makeComputeCommandEncoder(), let finalMaskTex = maskTexture else {
            return fallbackCoreImageComposite(foreground: foreground, over: background, opacity: opacity, canvasRect: canvasRect)
        }
        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(bgTex, index: 0)
        encoder.setTexture(fgTex, index: 1)
        encoder.setTexture(finalMaskTex, index: 2)
        encoder.setTexture(outTex, index: 3)
        encoder.setBytes(&uniforms, length: MemoryLayout<CompositorUniforms>.stride, index: 0)

        let tgW = pipeline.threadExecutionWidth
        let tgH = max(1, pipeline.maxTotalThreadsPerThreadgroup / tgW)
        encoder.dispatchThreads(
            MTLSize(width: w, height: h, depth: 1),
            threadsPerThreadgroup: MTLSize(width: tgW, height: tgH, depth: 1)
        )
        encoder.endEncoding()
        cmdBuffer.commit()
        cmdBuffer.waitUntilCompleted()

        return CIImage(mtlTexture: outTex, options: [.colorSpace: rgbSpace])?
            .cropped(to: canvasRect) ?? background
    }

    /// Rasterizes animated cubic Bézier / freeform rotoscope masks with feather blur.
    public func rasterizeBezierMask(_ mask: MaskLayer, at localTime: Double, size: CGSize) -> CIImage? {
        let vertices = interpolatedVertices(for: mask, at: localTime)
        guard vertices.count >= 3 else { return nil }
        let w = max(32, Int(size.width))
        let h = max(32, Int(size.height))

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

        let path = CGMutablePath()
        let first = vertices[0]
        path.move(to: CGPoint(x: first.x * Double(w), y: first.y * Double(h)))
        for idx in 1..<vertices.count {
            let prev = vertices[idx - 1]
            let curr = vertices[idx]
            let cp1 = CGPoint(x: (prev.x + prev.controlOutX) * Double(w), y: (prev.y + prev.controlOutY) * Double(h))
            let cp2 = CGPoint(x: (curr.x + curr.controlInX) * Double(w), y: (curr.y + curr.controlInY) * Double(h))
            path.addCurve(to: CGPoint(x: curr.x * Double(w), y: curr.y * Double(h)), control1: cp1, control2: cp2)
        }
        path.closeSubpath()

        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.addPath(path)
        ctx.fillPath()

        guard let cg = ctx.makeImage() else { return nil }
        var maskImage = CIImage(cgImage: cg)
        if mask.feather > 0.001 {
            maskImage = maskImage
                .clampedToExtent()
                .applyingGaussianBlur(sigma: mask.feather * Double(min(w, h)) * 0.25)
                .cropped(to: CGRect(origin: .zero, size: size))
        }
        return maskImage
    }

    /// Generates a real on-device AI subject/background removal matte using Apple Vision's person segmentation model.
    public func generateAISubjectMatte(for image: CIImage, canvasRect: CGRect) -> CIImage? {
        guard let cgImage = metal.ciContext.createCGImage(image, from: canvasRect) else { return nil }
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .balanced
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
            guard let observation = request.results?.first as? VNPixelBufferObservation else { return nil }
            let matte = CIImage(cvPixelBuffer: observation.pixelBuffer)
            let scaleX = canvasRect.width / max(1, matte.extent.width)
            let scaleY = canvasRect.height / max(1, matte.extent.height)
            return matte.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY)).cropped(to: canvasRect)
        } catch {
            return nil
        }
    }

    private func interpolatedVertices(for mask: MaskLayer, at time: Double) -> [BezierMaskVertex] {
        let frames = mask.animatedShapeKeyframes.sorted { $0.time < $1.time }
        guard frames.count >= 2 else { return mask.vertices }
        if time <= frames.first!.time { return frames.first!.vertices }
        if time >= frames.last!.time { return frames.last!.vertices }
        for idx in 0..<(frames.count - 1) {
            let a = frames[idx]
            let b = frames[idx + 1]
            if time >= a.time && time <= b.time && a.vertices.count == b.vertices.count {
                let t = (time - a.time) / max(1e-5, b.time - a.time)
                return zip(a.vertices, b.vertices).map { va, vb in
                    BezierMaskVertex(
                        id: va.id,
                        x: va.x + (vb.x - va.x) * t,
                        y: va.y + (vb.y - va.y) * t,
                        controlInX: va.controlInX + (vb.controlInX - va.controlInX) * t,
                        controlInY: va.controlInY + (vb.controlInY - va.controlInY) * t,
                        controlOutX: va.controlOutX + (vb.controlOutX - va.controlOutX) * t,
                        controlOutY: va.controlOutY + (vb.controlOutY - va.controlOutY) * t
                    )
                }
            }
        }
        return mask.vertices
    }

    private func fallbackCoreImageComposite(
        foreground: CIImage,
        over background: CIImage,
        opacity: Double,
        canvasRect: CGRect
    ) -> CIImage {
        let alphaFilter = CIFilter(name: "CIColorMatrix")
        alphaFilter?.setValue(foreground, forKey: kCIInputImageKey)
        alphaFilter?.setValue(CIVector(x: 0, y: 0, z: 0, w: CGFloat(opacity)), forKey: "inputAVector")
        let adjusted = alphaFilter?.outputImage ?? foreground
        return adjusted.composited(over: background).cropped(to: canvasRect)
    }
}
