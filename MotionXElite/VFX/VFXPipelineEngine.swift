import Foundation
import Metal
import CoreImage
import simd

/// Dispatches all 41 real-time VFX effects onto Apple Silicon Metal compute shaders,
/// supports runtime custom Metal shader compilation, and overlays simulated GPU particles.
public final class VFXPipelineEngine: @unchecked Sendable {
    private let metal = MetalContext.shared
    private let particleEngine = ParticleSimulationEngine()

    public init() {}

    public func applyEffect(
        _ effect: VFXEffect,
        to inputImage: CIImage,
        localTime: Double,
        canvasSize: CGSize
    ) -> CIImage {
        let intensity = Float(effect.evaluatedIntensity(at: localTime))
        guard intensity > 0.001 else { return inputImage }

        // Particle simulation overlay effects
        if effect.type == .particleSimulation || effect.type == .magicalParticles || effect.type == .floatingParticles {
            let particleLayer = particleEngine.renderParticles(
                type: effect.type,
                time: localTime,
                intensity: Double(intensity),
                density: effect.parameterValue(for: "density", at: localTime),
                canvasSize: canvasSize
            )
            if let particleLayer {
                return particleLayer.composited(over: inputImage)
            }
        }

        // Custom user shader compilation path
        if effect.type == .customShader,
           let source = effect.customShaderSource,
           !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let customPipeline = try? metal.compileCustomKernel(source: source) {
            return dispatchCompute(
                pipeline: customPipeline,
                inputImage: inputImage,
                uniforms: buildUniforms(effect: effect, localTime: localTime, intensity: intensity, mode: 0, canvasSize: canvasSize)
            ) ?? inputImage
        }

        let (kernelName, modeIndex) = kernelMapping(for: effect.type)
        guard let pipeline = metal.computePipeline(named: kernelName) else {
            return fallbackCoreImageEffect(effect, on: inputImage, intensity: Double(intensity))
        }

        let uniforms = buildUniforms(
            effect: effect,
            localTime: localTime,
            intensity: intensity,
            mode: modeIndex,
            canvasSize: canvasSize
        )
        return dispatchCompute(pipeline: pipeline, inputImage: inputImage, uniforms: uniforms) ?? inputImage
    }

    private func kernelMapping(for type: VFXEffectType) -> (String, Float) {
        switch type {
        case .bloom, .glow: return ("vfx_bloom_glow", 0)
        case .filmGrain: return ("vfx_film_grain", 0)
        case .halation: return ("vfx_halation", 0)
        case .chromaticAberration, .rgbSplit: return ("vfx_chromatic_aberration", 0)
        case .lensDistortion, .screenDistortion: return ("vfx_lens_distortion", 0)
        case .lensFlare: return ("vfx_lens_flare", 0)
        case .depthOfField: return ("vfx_dof_and_motion_blur", 0)
        case .motionBlur: return ("vfx_dof_and_motion_blur", 1)
        case .vignette: return ("vfx_vignette", 0)

        case .lightning: return ("vfx_energy_suite", 0)
        case .electricArcs: return ("vfx_energy_suite", 1)
        case .energyAura: return ("vfx_energy_suite", 2)
        case .plasma: return ("vfx_energy_suite", 3)
        case .shockwaves: return ("vfx_energy_suite", 4)
        case .energyBeams: return ("vfx_energy_suite", 5)

        case .smoke, .fog: return ("vfx_atmospheric_suite", 0)
        case .rain: return ("vfx_atmospheric_suite", 1)
        case .snow: return ("vfx_atmospheric_suite", 2)
        case .fire: return ("vfx_atmospheric_suite", 3)
        case .dust, .sparks, .floatingParticles, .magicalParticles, .particleSimulation:
            return ("vfx_atmospheric_suite", 4)

        case .glitch, .digitalDistortion: return ("vfx_digital_suite", 0)
        case .vhs: return ("vfx_digital_suite", 1)
        case .datamosh: return ("vfx_digital_suite", 2)
        case .pixelSorting: return ("vfx_digital_suite", 3)
        case .scanLines: return ("vfx_digital_suite", 4)

        case .blackHole: return ("vfx_advanced_suite", 0)
        case .portal: return ("vfx_advanced_suite", 1)
        case .lightRays, .volumetricLight: return ("vfx_advanced_suite", 2)
        case .fractalEffect: return ("vfx_advanced_suite", 3)
        case .displacementMap, .customShader: return ("vfx_advanced_suite", 4)
        }
    }

    private func buildUniforms(
        effect: VFXEffect,
        localTime: Double,
        intensity: Float,
        mode: Float,
        canvasSize: CGSize
    ) -> VFXUniforms {
        let p0 = Float(effect.parameters.indices.contains(0) ? effect.parameterValue(for: effect.parameters[0].key, at: localTime) : 0.5)
        let p1 = Float(effect.parameters.indices.contains(1) ? effect.parameterValue(for: effect.parameters[1].key, at: localTime) : 0.5)
        let p2 = Float(effect.parameters.indices.contains(2) ? effect.parameterValue(for: effect.parameters[2].key, at: localTime) : 0.5)
        return VFXUniforms(
            time: Float(localTime),
            intensity: intensity,
            param0: p0,
            param1: p1,
            param2: effect.type == .depthOfField || effect.type == .motionBlur ? mode : p2,
            param3: mode,
            resolution: SIMD2<Float>(Float(max(1, canvasSize.width)), Float(max(1, canvasSize.height)))
        )
    }

    private func dispatchCompute(
        pipeline: MTLComputePipelineState,
        inputImage: CIImage,
        uniforms: VFXUniforms
    ) -> CIImage? {
        guard let queue = metal.commandQueue else { return nil }
        let extent = inputImage.extent
        let w = max(1, Int(extent.width))
        let h = max(1, Int(extent.height))

        guard let inTex = metal.makeRenderTexture(width: w, height: h),
              let outTex = metal.makeRenderTexture(width: w, height: h),
              let cmdBuffer = queue.makeCommandBuffer() else { return nil }

        metal.ciContext.render(
            inputImage,
            to: inTex,
            commandBuffer: cmdBuffer,
            bounds: extent,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )

        guard let encoder = cmdBuffer.makeComputeCommandEncoder() else { return nil }
        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(inTex, index: 0)
        encoder.setTexture(outTex, index: 1)
        var u = uniforms
        encoder.setBytes(&u, length: MemoryLayout<VFXUniforms>.stride, index: 0)

        let tgW = pipeline.threadExecutionWidth
        let tgH = max(1, pipeline.maxTotalThreadsPerThreadgroup / tgW)
        let threadsPerGroup = MTLSize(width: tgW, height: tgH, depth: 1)
        let gridSize = MTLSize(width: w, height: h, depth: 1)
        encoder.dispatchThreads(gridSize, threadsPerThreadgroup: threadsPerGroup)
        encoder.endEncoding()

        cmdBuffer.commit()
        cmdBuffer.waitUntilCompleted()

        return CIImage(mtlTexture: outTex, options: [.colorSpace: CGColorSpaceCreateDeviceRGB()])?
            .transformed(by: CGAffineTransform(translationX: extent.origin.x, y: extent.origin.y))
    }

    private func fallbackCoreImageEffect(_ effect: VFXEffect, on image: CIImage, intensity: Double) -> CIImage {
        switch effect.type {
        case .bloom, .glow:
            let f = CIFilter(name: "CIBloom")
            f?.setValue(image, forKey: kCIInputImageKey)
            f?.setValue(intensity, forKey: kCIInputIntensityKey)
            f?.setValue(18.0, forKey: kCIInputRadiusKey)
            return f?.outputImage?.cropped(to: image.extent) ?? image
        case .vignette:
            let f = CIFilter(name: "CIVignette")
            f?.setValue(image, forKey: kCIInputImageKey)
            f?.setValue(intensity * 2.0, forKey: kCIInputIntensityKey)
            f?.setValue(1.5, forKey: kCIInputRadiusKey)
            return f?.outputImage?.cropped(to: image.extent) ?? image
        default:
            return image
        }
    }
}
