import Foundation
import SceneKit
import Metal
import CoreImage
import UIKit

/// Real-time 3D Graphics Studio powered by SceneKit on Metal (`SCNRenderer`).
/// Supports 3D extruded Arabic & English text, PBR metallic/roughness materials,
/// 3D Camera (position, pitch, yaw, FOV), directional & ambient lighting with shadows,
/// depth fog, 3D particle emitters, 3D motion paths, and transparent alpha compositing onto video.
public final class Studio3DEngine: @unchecked Sendable {
    private let renderer: SCNRenderer?

    public init() {
        if let device = MetalContext.shared.device {
            self.renderer = SCNRenderer(device: device, options: nil)
        } else {
            self.renderer = nil
        }
    }

    public func buildScene(from config: Scene3DConfiguration, at time: Double) -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor.clear

        if config.depthFogDensity > 0.01 {
            scene.fogStartDistance = 6.0
            scene.fogEndDistance = CGFloat(max(8.0, 26.0 - config.depthFogDensity * 18.0))
            scene.fogDensityExponent = CGFloat(1.0 + config.depthFogDensity)
            scene.fogColor = UIColor.black
        }

        // 1. 3D Camera
        let cameraNode = SCNNode()
        let camera = SCNCamera()
        camera.fieldOfView = CGFloat(max(20, min(110, config.cameraFOV)))
        camera.wantsHDR = true
        camera.zNear = 0.1
        camera.zFar = 100.0
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(Float(config.cameraX), Float(config.cameraY), Float(config.cameraZ))
        cameraNode.eulerAngles = SCNVector3(
            Float(config.cameraPitch * .pi / 180.0),
            Float(config.cameraYaw * .pi / 180.0),
            0
        )
        scene.rootNode.addChildNode(cameraNode)

        // 2. Studio Lighting (Key Directional Light + Ambient Fill + Rim Light)
        let ambientNode = SCNNode()
        let ambientLight = SCNLight()
        ambientLight.type = .ambient
        ambientLight.intensity = CGFloat(config.ambientLightIntensity)
        ambientLight.color = UIColor(white: 0.85, alpha: 1.0)
        ambientNode.light = ambientLight
        scene.rootNode.addChildNode(ambientNode)

        let keyLightNode = SCNNode()
        let keyLight = SCNLight()
        keyLight.type = .directional
        keyLight.intensity = CGFloat(config.keyLightIntensity)
        keyLight.castsShadow = config.shadowsEnabled
        keyLight.shadowRadius = 4.0
        keyLight.shadowSampleCount = 8
        keyLight.shadowColor = UIColor(white: 0, alpha: 0.65)
        keyLightNode.light = keyLight
        let az = Float(config.keyLightAzimuth * .pi / 180.0)
        let el = Float(config.keyLightElevation * .pi / 180.0)
        keyLightNode.position = SCNVector3(cos(az) * 10, sin(el) * 10, sin(az) * 10)
        keyLightNode.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(keyLightNode)

        // 3. 3D Extruded Typography (supports Arabic & English via CoreText attributed string)
        let textGeometry = SCNText(string: config.text3DContent, extrusionDepth: CGFloat(max(0.05, config.text3DExtrusionDepth)))
        textGeometry.font = UIFont(name: "GeezaPro-Bold", size: 1.6) ?? UIFont.systemFont(ofSize: 1.6, weight: .heavy)
        textGeometry.chamferRadius = CGFloat(min(0.08, config.text3DExtrusionDepth * 0.15))
        textGeometry.flatness = 0.08

        let pbrMaterial = SCNMaterial()
        pbrMaterial.lightingModel = .physicallyBased
        pbrMaterial.diffuse.contents = UIColor(
            red: config.text3DColor.r,
            green: config.text3DColor.g,
            blue: config.text3DColor.b,
            alpha: config.text3DColor.a
        )
        pbrMaterial.metalness.contents = NSNumber(value: config.text3DMetallic)
        pbrMaterial.roughness.contents = NSNumber(value: config.text3DRoughness)
        textGeometry.materials = [pbrMaterial]

        let textNode = SCNNode(geometry: textGeometry)
        let (minBound, maxBound) = textNode.boundingBox
        let centerX = (minBound.x + maxBound.x) * 0.5
        let centerY = (minBound.y + maxBound.y) * 0.5
        textNode.pivot = SCNMatrix4MakeTranslation(centerX, centerY, 0)

        // Animate along 3D motion path if provided, otherwise gentle studio turntable
        if let pathSample = KeyframeEvaluator.evaluateMotionPath(config.motionPath, at: time) {
            textNode.position = SCNVector3(Float(pathSample.x * 0.01), Float(pathSample.y * 0.01), Float(pathSample.z * 0.01))
            textNode.eulerAngles = SCNVector3(0, Float(pathSample.tangentDegrees * .pi / 180.0), 0)
        } else {
            textNode.eulerAngles = SCNVector3(0, Float(sin(time * 0.65) * 0.35), 0)
        }
        scene.rootNode.addChildNode(textNode)

        // 4. Optional 3D Particle Emitter
        if config.particleEmitterEnabled {
            let emitterNode = SCNNode()
            let particles = SCNParticleSystem()
            particles.birthRate = CGFloat(max(10, config.particleBirthRate))
            particles.particleLifeSpan = 2.6
            particles.particleSize = 0.07
            particles.particleColor = UIColor(red: 0.92, green: 0.76, blue: 0.35, alpha: 0.9)
            particles.emitterShape = SCNSphere(radius: 3.5)
            particles.spreadingAngle = 180
            particles.particleVelocity = 0.45
            particles.blendMode = .additive
            emitterNode.addParticleSystem(particles)
            scene.rootNode.addChildNode(emitterNode)
        }

        return scene
    }

    /// Offscreen Metal render of the 3D scene into a transparent `CIImage` ready for video compositing.
    public func renderFrame(config: Scene3DConfiguration, at time: Double, size: CGSize) -> CIImage? {
        guard let renderer else { return nil }
        let scene = buildScene(from: config, at: time)
        renderer.scene = scene
        let snapshot = renderer.snapshot(atTime: time, with: size, antialiasingMode: .multisampling4X)
        guard let cgImage = snapshot.cgImage else { return nil }
        return CIImage(cgImage: cgImage)
    }
}
