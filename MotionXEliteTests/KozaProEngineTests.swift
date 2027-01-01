import XCTest
@testable import MotionXElite

final class KozaProEngineTests: XCTestCase {

    // MARK: - 1. Smart Beat Sync (BPM + Downbeat + Beat-Cut Synchronization)

    func testSmartBeatSyncBPMDetectionAndBeatCutting() {
        let sampleRate = 22_050.0
        let durationSec = 6.0
        let totalSamples = Int(sampleRate * durationSec)
        var pcm = [Float](repeating: 0.005, count: totalSamples)

        // Inject crisp 120 BPM transients (every 0.5 seconds), accenting every 4th beat (bar downbeat)
        for beatIdx in 1..<11 {
            let start = Int(Double(beatIdx) * 0.5 * sampleRate)
            let amp: Float = (beatIdx % 4 == 1) ? 0.95 : 0.65
            for offset in 0..<800 where (start + offset) < totalSamples {
                pcm[start + offset] = amp * sin(Float(offset) * 0.12)
            }
        }

        let analysis = SmartBeatSyncEngine.analyzePCM(samples: pcm, sampleRate: sampleRate, sensitivity: 1.4)
        XCTAssertGreaterThanOrEqual(analysis.beats.count, 6)
        XCTAssertGreaterThanOrEqual(analysis.bpm, 112.0)
        XCTAssertLessThanOrEqual(analysis.bpm, 128.0)
        XCTAssertFalse(analysis.downbeatIndices.isEmpty)
        XCTAssertFalse(analysis.waveform.isEmpty)

        // Test auto beat-cut editing on a 6-second clip
        var project = StudioProject(name: "Beat Sync Test")
        let vTrackID = project.timeline.tracks.first(where: { $0.type == .video })!.id
        let clip = TimelineClip(name: "Music Video", timelineStart: 0, sourceDuration: 6.0)
        TimelineEngine.addClip(clip, toTrack: vTrackID, in: &project.timeline)

        let summary = KozaAutomationEngine.applyAutoBeatEdit(
            analysis: analysis,
            granularity: .strongBeatsOnly,
            selectedClipID: clip.id,
            addBeatTransitions: true,
            in: &project
        )
        XCTAssertEqual(project.detectedBPM, analysis.bpm)
        XCTAssertGreaterThan(summary.itemsAffected, 0)
        let resultingClips = project.timeline.tracks.first(where: { $0.id == vTrackID })!.clips
        XCTAssertGreaterThan(resultingClips.count, 1)
        XCTAssertNotNil(resultingClips[1].transitionIn)
    }

    // MARK: - 2. Scene Detection (Scene Cuts, Black Frames, Duplicate Frames & Auto Split)

    func testSceneBlackAndDuplicateFrameClassificationAndSplit() {
        // Pure black RGBA buffer
        let blackPixels = [UInt8](repeating: 2, count: 32 * 18 * 4)
        let blackStats = SceneDetectionEngine.computeLuminanceStats(rgbaPixels: blackPixels)
        XCTAssertLessThan(blackStats.mean, 0.03)
        XCTAssertLessThan(blackStats.stdDev, 0.01)

        let syntheticMetrics: [(time: Double, featureDistance: Double?, meanLuma: Double, lumaStdDev: Double)] = [
            (0.0, nil, 0.50, 0.18),
            (1.0, 0.4, 0.50, 0.18),  // Duplicate frame
            (2.5, 19.2, 0.45, 0.21), // Scene cut
            (3.5, 1.8, 0.01, 0.005), // Black frame
            (5.0, 16.5, 0.62, 0.19)  // Scene cut
        ]
        let report = SceneDetectionEngine.classifyBoundaries(metrics: syntheticMetrics)
        XCTAssertEqual(report.sceneCuts.count, 2)
        XCTAssertEqual(report.blackFrames.count, 1)
        XCTAssertEqual(report.duplicateFrames.count, 1)

        var project = StudioProject(name: "Scene Split Test")
        let vTrackID = project.timeline.tracks.first(where: { $0.type == .video })!.id
        let clip = TimelineClip(name: "Long Take", timelineStart: 0, sourceDuration: 8.0)
        TimelineEngine.addClip(clip, toTrack: vTrackID, in: &project.timeline)

        let summary = KozaAutomationEngine.applySceneAnalysis(
            report: report,
            clipID: clip.id,
            autoSplit: true,
            in: &project
        )
        XCTAssertEqual(summary.itemsAffected, 2)
        XCTAssertEqual(project.timeline.tracks.first(where: { $0.id == vTrackID })!.clips.count, 3)
        XCTAssertEqual(project.timelineMarkers.count, 4)
    }

    // MARK: - 3. Word-Level Auto Captions (Arabic & English Active Word Highlight)

    func testWordLevelActiveWordResolutionAndEmojiSafety() {
        let cue = SubtitleCue(
            index: 1,
            startTime: 1.0,
            endTime: 3.0,
            text: "مرحباً بكم في كوزا برو 🔥",
            languageCode: "ar",
            words: [
                SubtitleWordTiming(word: "مرحباً", startTime: 1.0, endTime: 1.4),
                SubtitleWordTiming(word: "بكم", startTime: 1.4, endTime: 1.8),
                SubtitleWordTiming(word: "في", startTime: 1.8, endTime: 2.1),
                SubtitleWordTiming(word: "كوزا", startTime: 2.1, endTime: 2.5),
                SubtitleWordTiming(word: "برو", startTime: 2.5, endTime: 3.0)
            ]
        )
        XCTAssertEqual(cue.activeWordIndex(at: 1.2), 0)
        XCTAssertEqual(cue.activeWordIndex(at: 2.2), 3)
        XCTAssertNil(cue.activeWordIndex(at: 0.5))

        let ranges = TextAndArabicEngine.wordRangesInString(cue.text)
        XCTAssertEqual(ranges.count, 6)
    }

    // MARK: - 4. Smart Face Tracking Keyframes & Safe Caption Positioning

    func testSmartFaceTrackingKeyframesAndSafeCaptionPlacement() {
        let clipID = UUID()
        let samples = [
            TrackingSample(time: 0.0, x: 0.30, y: 0.35, width: 0.20, height: 0.25),
            TrackingSample(time: 1.0, x: 0.70, y: 0.40, width: 0.20, height: 0.25),
            TrackingSample(time: 2.0, x: 0.50, y: 0.38, width: 0.22, height: 0.26)
        ]
        let target = TrackedTarget(name: "Face", sourceClipID: clipID, mode: .face, samples: samples)
        let settings = SmartFaceTrackingSettings(zoomFactor: 1.4, smoothing: 0.5, manualOffsetX: 12.0, manualOffsetY: -8.0)

        let result = SmartFaceTrackingEngine.buildKeyframes(
            from: target,
            canvasSize: CGSize(width: 1080, height: 1920),
            settings: settings
        )
        XCTAssertEqual(result.keyframesX.count, 3)
        XCTAssertEqual(result.keyframesY.count, 3)
        XCTAssertEqual(result.keyframesScaleX.count, 3)
        XCTAssertGreaterThan(result.keyframesScaleX[0].value, 1.0)

        var project = StudioProject(name: "Face Auto Test", aspectRatio: .portrait9x16)
        KozaAutomationEngine.autoPositionSubtitlesSafely(faceTrackResult: result, in: &project)
        XCTAssertGreaterThanOrEqual(project.subtitleStyle.verticalOffsetNormalized, 0.76)
    }

    // MARK: - 5. Adjustment Layers, Track Reordering & Locking

    func testAdjustmentLayerTrackReorderingAndLockProtection() {
        var timeline = Timeline.defaultStudioTimeline()
        let adj = TimelineEngine.addAdjustmentLayer(startTime: 0, duration: 5.0, name: "Cinema ADJ", in: &timeline)
        XCTAssertEqual(adj.kind, .adjustment)
        XCTAssertTrue(timeline.tracks.contains(where: { $0.type == .adjustment }))

        let initialOrder = timeline.tracks.map(\.id)
        let lastID = initialOrder.last!
        TimelineEngine.reorderTrack(trackID: lastID, moveHigher: true, in: &timeline)
        XCTAssertNotEqual(timeline.tracks.map(\.id), initialOrder)

        // Verify track lock prevents adding clips
        let adjTrackID = timeline.tracks.first(where: { $0.type == .adjustment })!.id
        TimelineEngine.toggleTrackLock(trackID: adjTrackID, in: &timeline)
        let countBefore = timeline.tracks.first(where: { $0.id == adjTrackID })!.clips.count
        TimelineEngine.addClip(TimelineClip(name: "Blocked", timelineStart: 1, sourceDuration: 2), toTrack: adjTrackID, in: &timeline)
        XCTAssertEqual(timeline.tracks.first(where: { $0.id == adjTrackID })!.clips.count, countBefore)

        // Verify Beat Pulse Adjustment Layer automation
        let pulseAdj = KozaAutomationEngine.createBeatPulseAdjustmentLayer(
            beatMarkers: [TimelineMarker(time: 1.0, kind: .downbeat, label: "Bar 1")],
            projectDuration: 5.0,
            in: &timeline
        )
        XCTAssertEqual(pulseAdj.kind, .adjustment)
        XCTAssertFalse(pulseAdj.effects.isEmpty)
        XCTAssertGreaterThanOrEqual(pulseAdj.effects[0].intensityKeyframes.count, 3)
    }
}
