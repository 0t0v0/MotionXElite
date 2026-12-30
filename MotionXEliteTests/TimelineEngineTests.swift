import XCTest
@testable import MotionXElite

final class TimelineEngineTests: XCTestCase {

    func testSplitAndRippleDeleteClip() {
        var timeline = Timeline.defaultStudioTimeline()
        let vTrackID = timeline.tracks.first(where: { $0.type == .video })!.id
        let clip = TimelineClip(name: "Scene 1", timelineStart: 0.0, sourceStart: 0.0, sourceDuration: 10.0)
        TimelineEngine.addClip(clip, toTrack: vTrackID, in: &timeline)

        let splitResult = TimelineEngine.splitClip(clipID: clip.id, at: 4.0, in: &timeline)
        XCTAssertNotNil(splitResult)
        XCTAssertEqual(splitResult?.0.timelineDuration ?? 0, 4.0, accuracy: 0.001)
        XCTAssertEqual(splitResult?.1.timelineStart ?? 0, 4.0, accuracy: 0.001)
        XCTAssertEqual(splitResult?.1.timelineDuration ?? 0, 6.0, accuracy: 0.001)

        // Ripple delete left clip -> right clip shifts back to 0.0
        timeline.rippleEditEnabled = true
        TimelineEngine.deleteClip(clipID: splitResult!.0.id, in: &timeline)
        let remaining = timeline.tracks.first(where: { $0.id == vTrackID })!.clips
        XCTAssertEqual(remaining.count, 1)
        XCTAssertEqual(remaining[0].timelineStart, 0.0, accuracy: 0.001)
    }

    func testSpeedRampAndReverseMapping() {
        var clip = TimelineClip(name: "Action", timelineStart: 0, sourceStart: 0, sourceDuration: 8.0)
        clip.speedRampPoints = [
            SpeedRampPoint(normalizedTime: 0.0, speed: 1.0),
            SpeedRampPoint(normalizedTime: 0.5, speed: 2.0),
            SpeedRampPoint(normalizedTime: 1.0, speed: 1.0)
        ]
        // Average speed = 1.5 -> duration = 8.0 / 1.5 = 5.3333s
        XCTAssertEqual(clip.timelineDuration, 8.0 / 1.5, accuracy: 0.01)

        clip.isReversed = true
        let startMapped = TimelineEngine.mapTimelineOffsetToSourceOffset(clip: clip, localTimelineOffset: 0.0)
        let endMapped = TimelineEngine.mapTimelineOffsetToSourceOffset(clip: clip, localTimelineOffset: clip.timelineDuration)
        XCTAssertEqual(startMapped, 8.0, accuracy: 0.01)
        XCTAssertEqual(endMapped, 0.0, accuracy: 0.01)
    }

    func testFreezeFrameAndPreComposition() {
        var project = StudioProject(name: "PreComp Test")
        let vTrackID = project.timeline.tracks.first(where: { $0.type == .video })!.id
        let clip = TimelineClip(name: "Shot A", timelineStart: 0, sourceDuration: 6.0)
        TimelineEngine.addClip(clip, toTrack: vTrackID, in: &project.timeline)

        let freeze = TimelineEngine.insertFreezeFrame(clipID: clip.id, at: 3.0, freezeDuration: 2.0, in: &project.timeline)
        XCTAssertNotNil(freeze)
        XCTAssertTrue(freeze?.isFreezeFrame == true)

        let allIDs = project.timeline.tracks.flatMap(\.clips).map(\.id)
        let preComp = TimelineEngine.createPreComposition(from: allIDs, name: "Nested Seq", in: &project)
        XCTAssertNotNil(preComp)
        XCTAssertEqual(project.preCompositions.count, 1)
    }
}
