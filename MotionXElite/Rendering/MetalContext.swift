import Foundation
import Metal
import MetalKit
import CoreVideo
import CoreImage

/// Singleton GPU manager owning the Apple Silicon MTLDevice, command queue,
/// compiled compute pipeline cache, CIContext, and zero-copy CVMetalTextureCache.
public final class MetalContext: @unchecked Sendable {
    public static let shared = MetalContext()

    public let device: MTLDevice?
    public let commandQueue: MTLCommandQueue?
    public let defaultLibrary: MTLLibrary?
    public let ciContext: CIContext
    public private(set) var textureCache: CVMetalTextureCache?

    private let lock = NSLock()
    private var pipelineCache: [String: MTLComputePipelineState] = [:]
    private var identity1DCurveLUT: MTLTexture?
    private var identity3DCubeLUT: MTLTexture?
    private var whiteMaskTexture: MTLTexture?

    private init() {
        let gpu = MTLCreateSystemDefaultDevice()
        self.device = gpu
        self.commandQueue = gpu?.makeCommandQueue()
        self.defaultLibrary = gpu?.makeDefaultLibrary()

        if let gpu {
            self.ciContext = CIContext(mtlDevice: gpu, options: [
                .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3) as Any,
                .cacheIntermediates: false
            ])
            var cache: CVMetalTextureCache?
            CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, gpu, nil, &cache)
            self.textureCache = cache
        } else {
            self.ciContext = CIContext()
        }
    }

    public func computePipeline(named functionName: String) -> MTLComputePipelineState? {
        lock.lock()
        defer { lock.unlock() }
        if let existing = pipelineCache[functionName] {
            return existing
        }
        guard let device,
              let library = defaultLibrary,
              let fn = library.makeFunction(name: functionName),
              let state = try? device.makeComputePipelineState(function: fn) else {
            return nil
        }
        pipelineCache[functionName] = state
        return state
    }

    /// Compiles a user-authored custom Metal Shading Language kernel at runtime.
    public func compileCustomKernel(source: String, functionName: String = "custom_vfx") throws -> MTLComputePipelineState? {
        guard let device else { return nil }
        let library = try device.makeLibrary(source: source, options: nil)
        guard let fn = library.makeFunction(name: functionName) else { return nil }
        return try device.makeComputePipelineState(function: fn)
    }

    public func makeRenderTexture(width: Int, height: Int, pixelFormat: MTLPixelFormat = .bgra8Unorm) -> MTLTexture? {
        guard let device, width > 0, height > 0 else { return nil }
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: pixelFormat,
            width: width,
            height: height,
            mipmapped: false
        )
        desc.usage = [.shaderRead, .shaderWrite, .renderTarget]
        desc.storageMode = .private
        return device.makeTexture(descriptor: desc)
    }

    public func texture(from pixelBuffer: CVPixelBuffer, pixelFormat: MTLPixelFormat = .bgra8Unorm) -> MTLTexture? {
        guard let cache = textureCache else { return nil }
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        var cvTexture: CVMetalTexture?
        let status = CVMetalTextureCacheCreateTextureFromImage(
            kCFAllocatorDefault,
            cache,
            pixelBuffer,
            nil,
            pixelFormat,
            width,
            height,
            0,
            &cvTexture
        )
        guard status == kCVReturnSuccess, let cvTexture else { return nil }
        return CVMetalTextureGetTexture(cvTexture)
    }

    public func flushTextureCache() {
        if let cache = textureCache {
            CVMetalTextureCacheFlush(cache, 0)
        }
    }

    public func defaultWhiteMaskTexture() -> MTLTexture? {
        lock.lock()
        defer { lock.unlock() }
        if let whiteMaskTexture { return whiteMaskTexture }
        guard let device else { return nil }
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: 4, height: 4, mipmapped: false)
        desc.usage = [.shaderRead]
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        var pixels = [UInt8](repeating: 255, count: 16)
        tex.replace(region: MTLRegionMake2D(0, 0, 4, 4), mipmapLevel: 0, withBytes: &pixels, bytesPerRow: 4)
        whiteMaskTexture = tex
        return tex
    }

    public func defaultIdentity1DLUT() -> MTLTexture? {
        lock.lock()
        defer { lock.unlock() }
        if let identity1DCurveLUT { return identity1DCurveLUT }
        guard let device else { return nil }
        let desc = MTLTextureDescriptor()
        desc.textureType = .type1D
        desc.pixelFormat = .rgba8Unorm
        desc.width = 256
        desc.usage = [.shaderRead]
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        var bytes = [UInt8](repeating: 255, count: 256 * 4)
        for i in 0..<256 {
            let v = UInt8(i)
            bytes[i * 4 + 0] = v
            bytes[i * 4 + 1] = v
            bytes[i * 4 + 2] = v
            bytes[i * 4 + 3] = 255
        }
        tex.replace(region: MTLRegionMake1D(0, 256), mipmapLevel: 0, withBytes: &bytes, bytesPerRow: 256 * 4)
        identity1DCurveLUT = tex
        return tex
    }

    public func defaultIdentity3DLUT() -> MTLTexture? {
        lock.lock()
        defer { lock.unlock() }
        if let identity3DCubeLUT { return identity3DCubeLUT }
        guard let device else { return nil }
        let dim = 2
        let desc = MTLTextureDescriptor()
        desc.textureType = .type3D
        desc.pixelFormat = .rgba32Float
        desc.width = dim
        desc.height = dim
        desc.depth = dim
        desc.usage = [.shaderRead]
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        var floats: [Float] = []
        for b in 0..<dim {
            for g in 0..<dim {
                for r in 0..<dim {
                    floats.append(contentsOf: [Float(r), Float(g), Float(b), 1.0])
                }
            }
        }
        tex.replace(
            region: MTLRegionMake3D(0, 0, 0, dim, dim, dim),
            mipmapLevel: 0,
            slice: 0,
            withBytes: &floats,
            bytesPerRow: dim * 16,
            bytesPerImage: dim * dim * 16
        )
        identity3DCubeLUT = tex
        return tex
    }
}
