import XCTest
@testable import MotionXElite

final class KeyframeAndBezierTests: XCTestCase {

    func testCubicBezierSolverEndpointsAndSymmetry() {
        let ease = EasingType.easeInOut.defaultControlPoints
        XCTAssertEqual(KeyframeEvaluator.solveCubicBezierY(x: 0.0, p1x: ease.p1x, p1y: ease.p1y, p2x: ease.p2x, p2y: ease.p2y), 0.0, accuracy: 1e-5)
        XCTAssertEqual(KeyframeEvaluator.solveCubicBezierY(x: 0.5, p1x: ease.p1x, p1y: ease.p1y, p2x: ease.p2x, p2y: ease.p2y), 0.5, accuracy: 1e-3)
        XCTAssertEqual(KeyframeEvaluator.solveCubicBezierY(x: 1.0, p1x: ease.p1x, p1y: ease.p1y, p2x: ease.p2x, p2y: ease.p2y), 1.0, accuracy: 1e-5)
    }

    func testKeyframeHoldAndLinearInterpolation() {
        let keys = [
            Keyframe(time: 0.0, value: 0.0, easing: .linear),
            Keyframe(time: 2.0, value: 100.0, easing: .hold),
            Keyframe(time: 4.0, value: 200.0, easing: .linear)
        ]
        XCTAssertEqual(KeyframeEvaluator.evaluate(keyframes: keys, at: 1.0, defaultValue: 0), 50.0, accuracy: 0.01)
        XCTAssertEqual(KeyframeEvaluator.evaluate(keyframes: keys, at: 3.0, defaultValue: 0), 100.0, accuracy: 0.01)
        XCTAssertEqual(KeyframeEvaluator.evaluate(keyframes: keys, at: 4.0, defaultValue: 0), 200.0, accuracy: 0.01)
    }

    func testParentingTransformInheritanceIsCycleSafe() {
        var project = StudioProject()
        let vTrackID = project.timeline.tracks.first!.id

        var parent = TimelineClip(name: "Parent", timelineStart: 0, sourceDuration: 5)
        parent.transform.positionX = 100
        parent.transform.scaleX = 2.0
        parent.transform.scaleY = 2.0

        var child = TimelineClip(name: "Child", timelineStart: 0, sourceDuration: 5)
        child.parentClipID = parent.id
        child.transform.positionX = 50
        parent.parentClipID = child.id // Intentional cycle to verify cycle safety

        TimelineEngine.addClip(parent, toTrack: vTrackID, in: &project.timeline)
        TimelineEngine.addClip(child, toTrack: vTrackID, in: &project.timeline)

        let world = ParentingTransformSolver.resolveWorldTransform(for: child, at: 1.0, in: project)
        XCTAssertEqual(world.positionX, 200.0, accuracy: 0.01)
        XCTAssertEqual(world.scaleX, 2.0, accuracy: 0.01)
    }
}
