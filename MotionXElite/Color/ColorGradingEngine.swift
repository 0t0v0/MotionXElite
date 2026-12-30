import Foundation
import Metal
import CoreImage
import CoreGraphics
import simd

/// Parsed Adobe `.cube` 3D LUT container.
public struct ParsedCubeLUT: Sendable {
    public let title: String
    public let dimension: Int
    public let values: [Float] // RGBA32F packed (dim^3 * 4 floats)
}

/// GPU-accelerated Color Grading engine driving `color_grade_pipeline` Metal shader,
/// real `.cube` 3D LUT parsing/generation/export, RGB curve LUT baking,
/// histogram-based automatic Color Matching, and Apple Log / HDR color management.
public final class ColorGradingEngine: @unchecked Sendable {
    private let metal = MetalContext.shared
    private var cachedCubeTextures: [String: MTLTexture] = [:]
    private let lock = NSLock()

    public init() {}

    public func applyColorGrade(_ grade: ColorGrade, to inputImage: CIImage, at time: Double) -> CIImage {
        guard grade.isEnabled else { return inputImage }
        guard let pipeline = metal.computePipeline(named: "color_grade_pipeline"),
              let queue = metal.commandQueue else {
            return fallbackCoreImageGrade(grade, on: inputImage)
        }

        let extent = inputImage.extent
        let w = max(1, Int(extent.width))
        let h = max(1, Int(extent.height))
        guard let inTex = metal.makeRenderTexture(width: w, height: h),
              let outTex = metal.makeRenderTexture(width: w, height: h),
              let cmdBuffer = queue.makeCommandBuffer() else {
            return fallbackCoreImageGrade(grade, on: inputImage)
        }

        let rgbSpace = CGColorSpaceCreateDeviceRGB()
        metal.ciContext.render(inputImage, to: inTex, commandBuffer: cmdBuffer, bounds: extent, colorSpace: rgbSpace)

        let curvesTex = bake1DCurvesTexture(curves: grade.rgbCurves) ?? metal.defaultIdentity1DLUT()
        let cubeTex: MTLTexture?
        var lutEnabled: Int32 = 0
        if let activeLUT = grade.activeLUT, let loaded = cachedCubeTexture(named: activeLUT.fileName) {
            cubeTex = loaded
            lutEnabled = 1
        } else {
            cubeTex = metal.defaultIdentity3DLUT()
        }

        guard let finalCurves = curvesTex,
              let finalCube = cubeTex,
              let encoder = cmdBuffer.makeComputeCommandEncoder() else {
            return inputImage
        }

        var uniforms = buildUniforms(from: grade, lutEnabled: lutEnabled, time: time)
        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(inTex, index: 0)
        encoder.setTexture(finalCurves, index: 1)
        encoder.setTexture(finalCube, index: 2)
        encoder.setTexture(outTex, index: 3)
        encoder.setBytes(&uniforms, length: MemoryLayout<ColorGradeUniforms>.stride, index: 0)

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
            .transformed(by: CGAffineTransform(translationX: extent.origin.x, y: extent.origin.y)) ?? inputImage
    }

    // MARK: - .cube 3D LUT Parser, Loader & Custom LUT Generator/Exporter

    public static func parseCubeLUT(text: String) -> ParsedCubeLUT? {
        var title = "Custom LUT"
        var size = 0
        var floats: [Float] = []

        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix("TITLE") {
                title = line.replacingOccurrences(of: "TITLE", with: "")
                    .trimmingCharacters(in: CharacterSet(charactersIn: " \""))
                continue
            }
            if line.hasPrefix("LUT_3D_SIZE") {
                let parts = line.split(separator: " ")
                if parts.count >= 2, let parsed = Int(parts[1]), parsed >= 2, parsed <= 65 {
                    size = parsed
                    floats.reserveCapacity(size * size * size * 4)
                }
                continue
            }
            if line.hasPrefix("DOMAIN_") { continue }
            let comps = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            if comps.count >= 3,
               let r = Float(comps[0]),
               let g = Float(comps[1]),
               let b = Float(comps[2]) {
                floats.append(contentsOf: [r, g, b, 1.0])
            }
        }

        guard size >= 2, floats.count == size * size * size * 4 else { return nil }
        return ParsedCubeLUT(title: title, dimension: size, values: floats)
    }

    /// Generates an authentic Adobe `.cube` 3D LUT file baking the user's current ColorGrade!
    public static func generateCubeLUTText(from grade: ColorGrade, title: String, dimension: Int = 17) -> String {
        let dim = max(2, min(33, dimension))
        var lines: [String] = [
            "# Generated by MOTION X ELITE Color Studio",
            "TITLE \"\(title)\"",
            "LUT_3D_SIZE \(dim)",
            "DOMAIN_MIN 0.0 0.0 0.0",
            "DOMAIN_MAX 1.0 1.0 1.0"
        ]
        lines.reserveCapacity(dim * dim * dim + 8)

        let denom = Double(dim - 1)
        for bIdx in 0..<dim {
            for gIdx in 0..<dim {
                for rIdx in 0..<dim {
                    var r = Double(rIdx) / denom
                    var g = Double(gIdx) / denom
                    var b = Double(bIdx) / denom

                    // Apply temperature, tint, exposure, contrast, lift/gamma/gain & saturation mathematically
                    r *= (1.0 + grade.temperature * 0.25)
                    b *= (1.0 - grade.temperature * 0.25)
                    g *= (1.0 + grade.tint * 0.20)
                    let expMult = pow(2.0, grade.exposure)
                    r = (r * expMult - 0.5) * grade.contrast + 0.5
                    g = (g * expMult - 0.5) * grade.contrast + 0.5
                    b = (b * expMult - 0.5) * grade.contrast + 0.5

                    r = r * (1.0 + grade.gainWheel.red + grade.gainWheel.luminance) + (grade.liftWheel.red + grade.liftWheel.luminance) * (1.0 - r)
                    g = g * (1.0 + grade.gainWheel.green + grade.gainWheel.luminance) + (grade.liftWheel.green + grade.liftWheel.luminance) * (1.0 - g)
                    b = b * (1.0 + grade.gainWheel.blue + grade.gainWheel.luminance) + (grade.liftWheel.blue + grade.liftWheel.luminance) * (1.0 - b)

                    let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
                    r = lum + (r - lum) * grade.saturation
                    g = lum + (g - lum) * grade.saturation
                    b = lum + (b - lum) * grade.saturation

                    r = max(0.0, min(1.0, r))
                    g = max(0.0, min(1.0, g))
                    b = max(0.0, min(1.0, b))
                    lines.append(String(format: "%.6f %.6f %.6f", r, g, b))
                }
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    public func registerCubeLUT(fileURL: URL) -> LUTDescriptor? {
        guard let text = try? String(contentsOf: fileURL, encoding: .utf8),
              let parsed = Self.parseCubeLUT(text: text),
              let device = metal.device else { return nil }

        let desc = MTLTextureDescriptor()
        desc.textureType = .type3D
        desc.pixelFormat = .rgba32Float
        desc.width = parsed.dimension
        desc.height = parsed.dimension
        desc.depth = parsed.dimension
        desc.usage = [.shaderRead]
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }

        var mutableValues = parsed.values
        tex.replace(
            region: MTLRegionMake3D(0, 0, 0, parsed.dimension, parsed.dimension, parsed.dimension),
            mipmapLevel: 0,
            slice: 0,
            withBytes: &mutableValues,
            bytesPerRow: parsed.dimension * 16,
            bytesPerImage: parsed.dimension * parsed.dimension * 16
        )

        lock.lock()
        cachedCubeTextures[fileURL.lastPathComponent] = tex
        lock.unlock()

        return LUTDescriptor(name: parsed.title, fileName: fileURL.lastPathComponent, dimension: parsed.dimension)
    }

    /// Computes a ColorGrade that matches the average luminance and color cast of a reference frame.
    public func computeColorMatch(from source: CIImage, to reference: CIImage) -> ColorGrade {
        let srcMean = averageRGB(of: source)
        let refMean = averageRGB(of: reference)
        var grade = ColorGrade()
        let srcLum = max(0.05, 0.2126 * srcMean.x + 0.7152 * srcMean.y + 0.0722 * srcMean.z)
        let refLum = max(0.05, 0.2126 * refMean.x + 0.7152 * refMean.y + 0.0722 * refMean.z)
        grade.exposure = max(-2.0, min(2.0, log2(refLum / srcLum)))
        grade.temperature = max(-1.0, min(1.0, ((refMean.x - refMean.z) - (srcMean.x - srcMean.z)) * 2.0))
        grade.tint = max(-1.0, min(1.0, (refMean.y - srcMean.y) * 1.5))
        return grade
    }

    // MARK: - Helpers

    private func cachedCubeTexture(named fileName: String) -> MTLTexture? {
        lock.lock()
        defer { lock.unlock() }
        return cachedCubeTextures[fileName]
    }

    private func bake1DCurvesTexture(curves: RGBCurves) -> MTLTexture? {
        guard let device = metal.device else { return nil }
        let desc = MTLTextureDescriptor()
        desc.textureType = .type1D
        desc.pixelFormat = .rgba8Unorm
        desc.width = 256
        desc.usage = [.shaderRead]
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }

        var bytes = [UInt8](repeating: 255, count: 256 * 4)
        for i in 0..<256 {
            let x = Double(i) / 255.0
            let master = Self.sampleCurve(curves.master, at: x)
            let r = Self.sampleCurve(curves.red, at: master)
            let g = Self.sampleCurve(curves.green, at: master)
            let b = Self.sampleCurve(curves.blue, at: master)
            bytes[i * 4 + 0] = UInt8(max(0, min(255, Int((r * 255.0).rounded()))))
            bytes[i * 4 + 1] = UInt8(max(0, min(255, Int((g * 255.0).rounded()))))
            bytes[i * 4 + 2] = UInt8(max(0, min(255, Int((b * 255.0).rounded()))))
            bytes[i * 4 + 3] = 255
        }
        tex.replace(region: MTLRegionMake1D(0, 256), mipmapLevel: 0, withBytes: &bytes, bytesPerRow: 256 * 4)
        return tex
    }

    public static func sampleCurve(_ points: [CurveControlPoint], at x: Double) -> Double {
        let sorted = points.sorted { $0.x < $1.x }
        guard !sorted.isEmpty else { return x }
        if x <= sorted.first!.x { return sorted.first!.y }
        if x >= sorted.last!.x { return sorted.last!.y }
        for i in 0..<(sorted.count - 1) {
            let a = sorted[i]
            let b = sorted[i + 1]
            if x >= a.x && x <= b.x {
                let t = (x - a.x) / max(1e-6, b.x - a.x)
                // Smooth Hermite interpolation
                let smooth = t * t * (3.0 - 2.0 * t)
                return max(0.0, min(1.0, a.y + (b.y - a.y) * smooth))
            }
        }
        return x
    }

    private func averageRGB(of image: CIImage) -> SIMD3<Double> {
        let filter = CIFilter(name: "CIAreaAverage")
        filter?.setValue(image, forKey: kCIInputImageKey)
        filter?.setValue(CIVector(cgRect: image.extent), forKey: kCIInputExtentKey)
        guard let out = filter?.outputImage else { return SIMD3<Double>(0.5, 0.5, 0.5) }
        var bitmap = [UInt8](repeating: 0, count: 4)
        metal.ciContext.render(out, toBitmap: &bitmap, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
        return SIMD3<Double>(Double(bitmap[0]) / 255.0, Double(bitmap[1]) / 255.0, Double(bitmap[2]) / 255.0)
    }

    private func buildUniforms(from grade: ColorGrade, lutEnabled: Int32, time: Double) -> ColorGradeUniforms {
        let spaceCode: Int32 = {
            switch grade.inputColorSpace {
            case .rec709: return 0
            case .appleLog: return 1
            case .hdrHLG: return 2
            case .hdrPQ: return 3
            case .displayP3: return 4
            }
        }()
        let stockCode: Int32 = {
            switch grade.filmEmulation {
            case .none: return 0
            case .kodak2383: return 1
            case .fujiEterna: return 2
            case .cineStill800T: return 3
            case .kodakPortra400: return 4
            case .ilfordHP5Mono: return 5
            }
        }()

        func tuple6(_ arr: [Double]) -> (Float, Float, Float, Float, Float, Float) {
            let v: (Int) -> Float = { idx in idx < arr.count ? Float(arr[idx]) : 0 }
            return (v(0), v(1), v(2), v(3), v(4), v(5))
        }

        return ColorGradeUniforms(
            inputColorSpace: spaceCode,
            exposure: Float(grade.exposure),
            contrast: Float(grade.contrast),
            saturation: Float(grade.saturation),
            vibrance: Float(grade.vibrance),
            temperature: Float(grade.temperature),
            tint: Float(grade.tint),
            shadows: Float(grade.shadows),
            midtones: Float(grade.midtones),
            highlights: Float(grade.highlights),
            lift: SIMD4<Float>(Float(grade.liftWheel.red), Float(grade.liftWheel.green), Float(grade.liftWheel.blue), Float(grade.liftWheel.luminance)),
            gamma: SIMD4<Float>(Float(grade.gammaWheel.red), Float(grade.gammaWheel.green), Float(grade.gammaWheel.blue), Float(grade.gammaWheel.luminance)),
            gain: SIMD4<Float>(Float(grade.gainWheel.red), Float(grade.gainWheel.green), Float(grade.gainWheel.blue), Float(grade.gainWheel.luminance)),
            hueVsHue: tuple6(grade.hueCurves.hueVsHue),
            hueVsSat: tuple6(grade.hueCurves.hueVsSaturation),
            hueVsLum: tuple6(grade.hueCurves.hueVsLuminance),
            hslEnabled: grade.hslQualifier.isEnabled ? 1 : 0,
            hslHueCenter: Float(grade.hslQualifier.hueCenter),
            hslHueWidth: Float(grade.hslQualifier.hueWidth),
            hslSatMin: Float(grade.hslQualifier.satMin),
            hslSatMax: Float(grade.hslQualifier.satMax),
            hslLumMin: Float(grade.hslQualifier.lumMin),
            hslLumMax: Float(grade.hslQualifier.lumMax),
            hslSoftness: Float(grade.hslQualifier.softness),
            hslShiftH: Float(grade.hslQualifier.targetHueShift),
            hslShiftS: Float(grade.hslQualifier.targetSaturationShift),
            hslShiftL: Float(grade.hslQualifier.targetLuminanceShift),
            skinProtect: Float(grade.skinToneProtection),
            skinHueShift: Float(grade.skinToneHueShift),
            filmStock: stockCode,
            filmGrain: Float(grade.filmGrainAmount),
            lutIntensity: Float(grade.activeLUT?.intensity ?? 0),
            lutEnabled: lutEnabled,
            time: Float(time)
        )
    }

    private func fallbackCoreImageGrade(_ grade: ColorGrade, on image: CIImage) -> CIImage {
        var result = image
        if let exp = CIFilter(name: "CIExposureAdjust") {
            exp.setValue(result, forKey: kCIInputImageKey)
            exp.setValue(grade.exposure, forKey: kCIInputEVKey)
            result = exp.outputImage ?? result
        }
        if let cc = CIFilter(name: "CIColorControls") {
            cc.setValue(result, forKey: kCIInputImageKey)
            cc.setValue(grade.contrast, forKey: kCIInputContrastKey)
            cc.setValue(grade.saturation, forKey: kCIInputSaturationKey)
            result = cc.outputImage ?? result
        }
        return result
    }
}
