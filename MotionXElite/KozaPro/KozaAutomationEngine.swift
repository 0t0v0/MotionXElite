import Foundation
import CoreGraphics

public struct KozaAutomationSummary: Equatable, Sendable {
    public var actionTitle: String
    public var detail: String
    public var itemsAffected: Int

    public init(actionTitle: String, detail: String, itemsAffected: Int) {
        self.actionTitle = actionTitle
        self.detail = detail
        self.itemsAffected = itemsAffected
    }
}

/// Intelligent Koza Pro Editing Assistant.
/// Orchestrates Beat Sync, Scene Detection, Smart Face Tracking, Adjustment Layers,
/// and Auto Captions into 1-tap editable, undoable timeline structures.
public enum KozaAutomationEngine {

    /// Automatically creates beat-synchronized edits: adds beat markers, splits or aligns clips to beats,
    /// and optionally applies zoom/flash micro-transitions on strong beat cuts.
    public static func applyAutoBeatEdit(
        analysis: BeatAnalysisResult,
        granularity: BeatSyncGranularity,
        selectedClipID: UUID?,
        addBeatTransitions: Bool,
        in project: inout StudioProject
    ) -> KozaAutomationSummary {
        project.detectedBPM = analysis.bpm
        project.beatMarkers = analysis.beats

        // Replace previous beat markers while preserving manual & scene markers
        project.timelineMarkers.removeAll {
            $0.kind == .beat || $0.kind == .strongBeat || $0.kind == .downbeat
        }
        let newMarkers = SmartBeatSyncEngine.generateTimelineMarkers(from: analysis)
        project.timelineMarkers.append(contentsOf: newMarkers)
        project.timelineMarkers.sort { $0.time < $1.time }

        let targetTimes = SmartBeatSyncEngine.filteredBeatTimes(from: newMarkers, granularity: granularity)
        var affected = 0

        if let clipID = selectedClipID {
            affected = SmartBeatSyncEngine.splitClipOnBeats(clipID: clipID, beatTimes: targetTimes, in: &project.timeline)
        } else {
            affected = SmartBeatSyncEngine.synchronizeVideoTrackClipsToBeats(beatTimes: targetTimes, in: &project.timeline)
        }

        if addBeatTransitions, let vTrackIdx = project.timeline.tracks.firstIndex(where: { $0.type == .video }) {
            for idx in project.timeline.tracks[vTrackIdx].clips.indices where idx > 0 {
                project.timeline.tracks[vTrackIdx].clips[idx].transitionIn = TransitionPlacement(
                    type: idx % 2 == 0 ? .zoomIn : .flashWhite,
                    duration: 0.22,
                    intensity: 0.75,
                    easing: .easeOut
                )
            }
        }

        return KozaAutomationSummary(
            actionTitle: "Auto Beat Sync",
            detail: "\(Int(analysis.bpm)) BPM • \(affected) synced cuts",
            itemsAffected: affected
        )
    }

    /// Generates an editable Adjustment Layer with keyframed Bloom/Glow beat pulses on downbeats.
    @discardableResult
    public static func createBeatPulseAdjustmentLayer(
        beatMarkers: [TimelineMarker],
        projectDuration: Double,
        in timeline: inout Timeline
    ) -> TimelineClip {
        let strongTimes = beatMarkers
            .filter { $0.kind == .downbeat || $0.kind == .strongBeat }
            .map(\.time)
            .sorted()

        var pulseKeyframes: [Keyframe] = [Keyframe(time: 0, value: 0.08, easing: .easeOut)]
        for t in strongTimes {
            pulseKeyframes.append(Keyframe(time: max(0, t - 0.04), value: 0.1, easing: .linear))
            pulseKeyframes.append(Keyframe(time: t, value: 0.92, easing: .easeOut))
            pulseKeyframes.append(Keyframe(time: t + 0.18, value: 0.1, easing: .easeInOut))
        }

        var bloom = VFXEffect(type: .bloom, intensity: 0.25)
        bloom.intensityKeyframes = pulseKeyframes.sorted { $0.time < $1.time }

        var grade = ColorGrade()
        grade.contrast = 1.06
        grade.saturation = 1.08

        return TimelineEngine.addAdjustmentLayer(
            startTime: 0,
            duration: max(1.0, projectDuration),
            name: "Koza Beat Pulse ADJ",
            effects: [bloom],
            colorGrade: grade,
            in: &timeline
        )
    }

    /// Applies Scene Detection boundaries as markers and optionally splits the clip at every scene cut.
    public static func applySceneAnalysis(
        report: SceneAnalysisReport,
        clipID: UUID,
        autoSplit: Bool,
        in project: inout StudioProject
    ) -> KozaAutomationSummary {
        let clipOffset = TimelineEngine.clip(byID: clipID, in: project.timeline)?.timelineStart ?? 0
        project.timelineMarkers.removeAll {
            $0.kind == .sceneCut || $0.kind == .blackFrame || $0.kind == .duplicateFrame
        }
        let sceneMarkers = SceneDetectionEngine.generateTimelineMarkers(from: report, offsetSeconds: clipOffset)
        project.timelineMarkers.append(contentsOf: sceneMarkers)
        project.timelineMarkers.sort { $0.time < $1.time }

        var splits = 0
        if autoSplit {
            splits = SceneDetectionEngine.splitClipAtSceneCuts(
                clipID: clipID,
                sceneCutTimes: report.sceneCuts,
                in: &project.timeline
            )
        }
        return KozaAutomationSummary(
            actionTitle: "Scene Detection",
            detail: "\(report.sceneCuts.count) cuts • \(report.blackFrames.count) black • \(report.duplicateFrames.count) dup",
            itemsAffected: autoSplit ? splits : sceneMarkers.count
        )
    }

    /// Positions subtitles automatically into the safest readable zone relative to the tracked subject's face.
    public static func autoPositionSubtitlesSafely(
        faceTrackResult: SmartFaceTrackResult?,
        in project: inout StudioProject
    ) {
        guard let face = faceTrackResult else {
            project.subtitleStyle.verticalOffsetNormalized = project.aspectRatio == .portrait9x16 ? 0.78 : 0.84
            project.subtitleStyle.horizontalOffsetNormalized = 0.5
            return
        }
        // Keep subtitles clearly below the face chin if there is room, else place near upper safe zone
        if face.averageFaceBottomNormalized < 0.72 {
            project.subtitleStyle.verticalOffsetNormalized = min(0.88, max(0.76, face.averageFaceBottomNormalized + 0.14))
        } else {
            project.subtitleStyle.verticalOffsetNormalized = 0.18
        }
        project.subtitleStyle.horizontalOffsetNormalized = 0.5
    }
}
