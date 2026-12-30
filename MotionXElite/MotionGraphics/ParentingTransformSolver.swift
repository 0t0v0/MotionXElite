import Foundation

/// Resolves world-space 2D/3D transforms by combining keyframed local properties,
/// spatial motion paths, hierarchical parent-child linking (cycle-safe),
/// motion-tracking attachments, and stabilization compensation.
public enum ParentingTransformSolver {

    public static func evaluateLocalTransform(for clip: TimelineClip, at globalTime: Double) -> ClipTransform {
        let localTime = globalTime - clip.timelineStart
        var t = clip.transform

        t.positionX = KeyframeEvaluator.evaluate(keyframes: clip.keyframes[.positionX] ?? [], at: localTime, defaultValue: t.positionX)
        t.positionY = KeyframeEvaluator.evaluate(keyframes: clip.keyframes[.positionY] ?? [], at: localTime, defaultValue: t.positionY)
        t.positionZ = KeyframeEvaluator.evaluate(keyframes: clip.keyframes[.positionZ] ?? [], at: localTime, defaultValue: t.positionZ)
        t.scaleX = KeyframeEvaluator.evaluate(keyframes: clip.keyframes[.scaleX] ?? [], at: localTime, defaultValue: t.scaleX)
        t.scaleY = KeyframeEvaluator.evaluate(keyframes: clip.keyframes[.scaleY] ?? [], at: localTime, defaultValue: t.scaleY)
        t.rotationX = KeyframeEvaluator.evaluate(keyframes: clip.keyframes[.rotationX] ?? [], at: localTime, defaultValue: t.rotationX)
        t.rotationY = KeyframeEvaluator.evaluate(keyframes: clip.keyframes[.rotationY] ?? [], at: localTime, defaultValue: t.rotationY)
        t.rotationZ = KeyframeEvaluator.evaluate(keyframes: clip.keyframes[.rotationZ] ?? [], at: localTime, defaultValue: t.rotationZ)
        t.anchorX = KeyframeEvaluator.evaluate(keyframes: clip.keyframes[.anchorX] ?? [], at: localTime, defaultValue: t.anchorX)
        t.anchorY = KeyframeEvaluator.evaluate(keyframes: clip.keyframes[.anchorY] ?? [], at: localTime, defaultValue: t.anchorY)
        t.opacity = KeyframeEvaluator.evaluate(keyframes: clip.keyframes[.opacity] ?? [], at: localTime, defaultValue: t.opacity)

        // Apply spatial motion path if authored
        if let path = clip.motionPath,
           let sample = KeyframeEvaluator.evaluateMotionPath(path, at: localTime) {
            t.positionX += sample.x
            t.positionY += sample.y
            t.positionZ += sample.z
            if path.orientAlongPath {
                t.rotationZ += sample.tangentDegrees
            }
        }

        // Apply stabilization compensation if computed
        if let stab = clip.stabilization, stab.isEnabled, !stab.computedOffsets.isEmpty {
            let dummyTarget = TrackedTarget(name: "Stab", sourceClipID: clip.id, mode: .point, samples: stab.computedOffsets)
            if let offset = dummyTarget.interpolatedSample(at: localTime) {
                t.positionX += offset.x * stab.smoothness
                t.positionY += offset.y * stab.smoothness
                t.rotationZ += (offset.rotationRadians * 180.0 / .pi) * stab.smoothness
                t.scaleX *= stab.autoCropScale
                t.scaleY *= stab.autoCropScale
            }
        }

        return t
    }

    public static func resolveWorldTransform(
        for clip: TimelineClip,
        at globalTime: Double,
        in project: StudioProject
    ) -> ClipTransform {
        var visited = Set<UUID>([clip.id])
        var world = evaluateLocalTransform(for: clip, at: globalTime)

        // Follow parent chain safely (prevents cycles)
        var currentParentID = clip.parentClipID
        while let parentID = currentParentID, !visited.contains(parentID) {
            visited.insert(parentID)
            guard let parentClip = TimelineEngine.clip(byID: parentID, in: project.timeline) else { break }
            let parentT = evaluateLocalTransform(for: parentClip, at: globalTime)

            let rad = parentT.rotationZ * .pi / 180.0
            let cosR = cos(rad)
            let sinR = sin(rad)
            let sx = world.positionX * parentT.scaleX
            let sy = world.positionY * parentT.scaleY
            world.positionX = parentT.positionX + (sx * cosR - sy * sinR)
            world.positionY = parentT.positionY + (sx * sinR + sy * cosR)
            world.positionZ += parentT.positionZ
            world.scaleX *= parentT.scaleX
            world.scaleY *= parentT.scaleY
            world.rotationX += parentT.rotationX
            world.rotationY += parentT.rotationY
            world.rotationZ += parentT.rotationZ
            world.opacity *= parentT.opacity
            currentParentID = parentClip.parentClipID
        }

        // Apply Motion Tracking Attachment (attach text/VFX/overlay to tracked object/face)
        if let targetID = clip.trackedAttachmentID,
           let target = project.trackedTargets.first(where: { $0.id == targetID }),
           let sample = target.interpolatedSample(at: globalTime) {
            let canvas = project.renderSize
            let offsetX = (sample.x - 0.5) * Double(canvas.width)
            let offsetY = (0.5 - sample.y) * Double(canvas.height)
            world.positionX += offsetX
            world.positionY += offsetY
            world.rotationZ += sample.rotationRadians * 180.0 / .pi
        }

        return world
    }
}
