import Foundation

/// Pure, deterministic non-destructive video timeline editing engine.
/// Handles multi-track editing, split, trim, ripple, freeze frame, reverse, speed ramping,
/// grouping, parenting, pre-compositions, and frame-accurate stepping.
public enum TimelineEngine {

    // MARK: - Track Management

    public static func addTrack(to timeline: inout Timeline, type: TrackType, name: String? = nil) -> Track {
        let countOfType = timeline.tracks.filter { $0.type == type }.count + 1
        let prefix: String
        switch type {
        case .video: prefix = "V"
        case .overlay: prefix = "OV"
        case .text: prefix = "T"
        case .adjustment: prefix = "ADJ"
        case .audio: prefix = "A"
        case .voiceover: prefix = "VO"
        }
        let nextZ = (timeline.tracks.map(\.zIndex).max() ?? 0) + 10
        let track = Track(name: name ?? "\(prefix)\(countOfType)", type: type, zIndex: nextZ)
        timeline.tracks.append(track)
        return track
    }

    public static func addClip(_ clip: TimelineClip, toTrack trackID: UUID, in timeline: inout Timeline) {
        guard let idx = timeline.tracks.firstIndex(where: { $0.id == trackID }) else { return }
        guard !timeline.tracks[idx].isLocked else { return }
        timeline.tracks[idx].clips.append(clip)
        timeline.tracks[idx].clips.sort { $0.timelineStart < $1.timelineStart }
    }

    public static func appendAsset(
        _ asset: MediaAsset,
        toTrackType type: TrackType,
        in timeline: inout Timeline
    ) -> TimelineClip {
        let targetTrackID: UUID
        if let existing = timeline.tracks.first(where: { $0.type == type && !$0.isLocked }) {
            targetTrackID = existing.id
        } else {
            targetTrackID = addTrack(to: &timeline, type: type).id
        }
        let start = timeline.tracks
            .first(where: { $0.id == targetTrackID })?
            .clips
            .map(\.timelineEnd)
            .max() ?? 0.0

        var grade = ColorGrade()
        if asset.isAppleLog {
            grade.inputColorSpace = .appleLog
        } else if asset.isHDR {
            grade.inputColorSpace = .hdrHLG
        }

        let clip = TimelineClip(
            name: asset.displayName,
            assetID: asset.id,
            kind: asset.kind,
            timelineStart: start,
            sourceStart: 0,
            sourceDuration: max(0.2, asset.duration),
            colorGrade: grade
        )
        addClip(clip, toTrack: targetTrackID, in: &timeline)
        return clip
    }

    // MARK: - Split & Trim (with Ripple Support)

    @discardableResult
    public static func splitClip(clipID: UUID, at playheadTime: Double, in timeline: inout Timeline) -> (TimelineClip, TimelineClip)? {
        for trackIdx in timeline.tracks.indices {
            guard !timeline.tracks[trackIdx].isLocked else { continue }
            guard let clipIdx = timeline.tracks[trackIdx].clips.firstIndex(where: { $0.id == clipID }) else { continue }
            let clip = timeline.tracks[trackIdx].clips[clipIdx]
            let localOffset = playheadTime - clip.timelineStart
            guard localOffset > 0.04, localOffset < (clip.timelineDuration - 0.04) else { return nil }

            let sourceSplitOffset = mapTimelineOffsetToSourceOffset(clip: clip, localTimelineOffset: localOffset)

            var leftClip = clip
            leftClip.sourceDuration = max(0.04, sourceSplitOffset)
            leftClip.transitionOut = nil

            var rightClip = clip
            rightClip.id = UUID()
            rightClip.timelineStart = playheadTime
            rightClip.sourceStart = clip.sourceStart + sourceSplitOffset
            rightClip.sourceDuration = max(0.04, clip.sourceDuration - sourceSplitOffset)
            rightClip.transitionIn = nil

            // Shift keyframes on right half relative to new clip start
            var shiftedKeyframes: [AnimatableProperty: [Keyframe]] = [:]
            for (prop, keys) in clip.keyframes {
                let rightKeys = keys.compactMap { kf -> Keyframe? in
                    let shifted = kf.time - localOffset
                    guard shifted >= 0 else { return nil }
                    var copy = kf
                    copy.id = UUID()
                    copy.time = shifted
                    return copy
                }
                if !rightKeys.isEmpty { shiftedKeyframes[prop] = rightKeys }
            }
            rightClip.keyframes = shiftedKeyframes

            timeline.tracks[trackIdx].clips[clipIdx] = leftClip
            timeline.tracks[trackIdx].clips.insert(rightClip, at: clipIdx + 1)
            return (leftClip, rightClip)
        }
        return nil
    }

    public static func trimClipLeading(clipID: UUID, deltaSeconds: Double, in timeline: inout Timeline) {
        for trackIdx in timeline.tracks.indices {
            guard !timeline.tracks[trackIdx].isLocked else { continue }
            guard let clipIdx = timeline.tracks[trackIdx].clips.firstIndex(where: { $0.id == clipID }) else { continue }
            var clip = timeline.tracks[trackIdx].clips[clipIdx]
            let maxTrim = clip.timelineDuration - 0.08
            let clampedDelta = max(-clip.sourceStart / max(0.05, clip.speed), min(deltaSeconds, maxTrim))
            let sourceDelta = clampedDelta * clip.speed

            clip.timelineStart = max(0, clip.timelineStart + clampedDelta)
            clip.sourceStart = max(0, clip.sourceStart + sourceDelta)
            clip.sourceDuration = max(0.08, clip.sourceDuration - sourceDelta)
            timeline.tracks[trackIdx].clips[clipIdx] = clip

            if timeline.rippleEditEnabled && clampedDelta > 0 {
                shiftSubsequentClips(in: &timeline.tracks[trackIdx], afterIndex: clipIdx - 1, delta: -clampedDelta)
            }
            return
        }
    }

    public static func trimClipTrailing(clipID: UUID, deltaSeconds: Double, in timeline: inout Timeline) {
        for trackIdx in timeline.tracks.indices {
            guard !timeline.tracks[trackIdx].isLocked else { continue }
            guard let clipIdx = timeline.tracks[trackIdx].clips.firstIndex(where: { $0.id == clipID }) else { continue }
            var clip = timeline.tracks[trackIdx].clips[clipIdx]
            let oldEnd = clip.timelineEnd
            let newSourceDuration = max(0.08, clip.sourceDuration + deltaSeconds * clip.speed)
            clip.sourceDuration = newSourceDuration
            let actualDelta = clip.timelineEnd - oldEnd
            timeline.tracks[trackIdx].clips[clipIdx] = clip

            if timeline.rippleEditEnabled && abs(actualDelta) > 0.0001 {
                shiftSubsequentClips(in: &timeline.tracks[trackIdx], afterIndex: clipIdx, delta: actualDelta)
            }
            return
        }
    }

    public static func deleteClip(clipID: UUID, in timeline: inout Timeline) {
        for trackIdx in timeline.tracks.indices {
            guard !timeline.tracks[trackIdx].isLocked else { continue }
            guard let clipIdx = timeline.tracks[trackIdx].clips.firstIndex(where: { $0.id == clipID }) else { continue }
            let removed = timeline.tracks[trackIdx].clips.remove(at: clipIdx)
            if timeline.rippleEditEnabled {
                shiftSubsequentClips(in: &timeline.tracks[trackIdx], afterIndex: clipIdx - 1, delta: -removed.timelineDuration)
            }
            // Remove from groups
            for gIdx in timeline.groups.indices {
                timeline.groups[gIdx].clipIDs.removeAll { $0 == clipID }
            }
            timeline.groups.removeAll { $0.clipIDs.count < 2 }
            return
        }
    }

    // MARK: - Duplicate, Reverse, Freeze Frame, Speed & Time Remapping

    @discardableResult
    public static func duplicateClip(clipID: UUID, in timeline: inout Timeline) -> TimelineClip? {
        for trackIdx in timeline.tracks.indices {
            guard !timeline.tracks[trackIdx].isLocked else { continue }
            guard let clipIdx = timeline.tracks[trackIdx].clips.firstIndex(where: { $0.id == clipID }) else { continue }
            let original = timeline.tracks[trackIdx].clips[clipIdx]
            var copy = original
            copy.id = UUID()
            copy.name = "\(original.name) Copy"
            copy.timelineStart = original.timelineEnd
            if timeline.rippleEditEnabled {
                shiftSubsequentClips(in: &timeline.tracks[trackIdx], afterIndex: clipIdx, delta: copy.timelineDuration)
            }
            timeline.tracks[trackIdx].clips.insert(copy, at: clipIdx + 1)
            return copy
        }
        return nil
    }

    public static func toggleReverse(clipID: UUID, in timeline: inout Timeline) {
        mutateClip(clipID: clipID, in: &timeline) { clip in
            clip.isReversed.toggle()
        }
    }

    @discardableResult
    public static func insertFreezeFrame(
        clipID: UUID,
        at playheadTime: Double,
        freezeDuration: Double = 2.0,
        in timeline: inout Timeline
    ) -> TimelineClip? {
        for trackIdx in timeline.tracks.indices {
            guard !timeline.tracks[trackIdx].isLocked else { continue }
            guard let clipIdx = timeline.tracks[trackIdx].clips.firstIndex(where: { $0.id == clipID }) else { continue }
            let clip = timeline.tracks[trackIdx].clips[clipIdx]
            let localOffset = max(0, min(playheadTime - clip.timelineStart, clip.timelineDuration))
            let freezeSource = clip.sourceStart + mapTimelineOffsetToSourceOffset(clip: clip, localTimelineOffset: localOffset)

            // Split if inside clip, otherwise append right after
            var insertIndex = clipIdx + 1
            var freezeStart = clip.timelineEnd
            if localOffset > 0.05 && localOffset < clip.timelineDuration - 0.05 {
                _ = splitClip(clipID: clipID, at: playheadTime, in: &timeline)
                insertIndex = clipIdx + 1
                freezeStart = playheadTime
            }

            let freezeClip = TimelineClip(
                name: "\(clip.name) Freeze",
                assetID: clip.assetID,
                kind: clip.kind,
                timelineStart: freezeStart,
                sourceStart: freezeSource,
                sourceDuration: max(0.2, freezeDuration),
                speed: 1.0,
                isFreezeFrame: true,
                freezeSourceTime: freezeSource,
                transform: clip.transform,
                colorGrade: clip.colorGrade
            )

            shiftSubsequentClips(in: &timeline.tracks[trackIdx], afterIndex: insertIndex - 1, delta: freezeClip.timelineDuration)
            timeline.tracks[trackIdx].clips.insert(freezeClip, at: insertIndex)
            return freezeClip
        }
        return nil
    }

    public static func setSpeed(
        clipID: UUID,
        speed: Double,
        useOpticalFlow: Bool = false,
        in timeline: inout Timeline
    ) {
        let clamped = max(0.1, min(16.0, speed))
        for trackIdx in timeline.tracks.indices {
            guard !timeline.tracks[trackIdx].isLocked else { continue }
            guard let clipIdx = timeline.tracks[trackIdx].clips.firstIndex(where: { $0.id == clipID }) else { continue }
            let oldDuration = timeline.tracks[trackIdx].clips[clipIdx].timelineDuration
            timeline.tracks[trackIdx].clips[clipIdx].speed = clamped
            timeline.tracks[trackIdx].clips[clipIdx].speedRampPoints = []
            timeline.tracks[trackIdx].clips[clipIdx].useOpticalFlow = useOpticalFlow || clamped < 0.75
            let newDuration = timeline.tracks[trackIdx].clips[clipIdx].timelineDuration
            let delta = newDuration - oldDuration
            if timeline.rippleEditEnabled && abs(delta) > 0.0001 {
                shiftSubsequentClips(in: &timeline.tracks[trackIdx], afterIndex: clipIdx, delta: delta)
            }
            return
        }
    }

    public static func applySpeedRamp(
        clipID: UUID,
        points: [SpeedRampPoint],
        useOpticalFlow: Bool = true,
        in timeline: inout Timeline
    ) {
        let sorted = points.sorted { $0.normalizedTime < $1.normalizedTime }
        for trackIdx in timeline.tracks.indices {
            guard !timeline.tracks[trackIdx].isLocked else { continue }
            guard let clipIdx = timeline.tracks[trackIdx].clips.firstIndex(where: { $0.id == clipID }) else { continue }
            let oldDuration = timeline.tracks[trackIdx].clips[clipIdx].timelineDuration
            timeline.tracks[trackIdx].clips[clipIdx].speedRampPoints = sorted
            timeline.tracks[trackIdx].clips[clipIdx].useOpticalFlow = useOpticalFlow
            let newDuration = timeline.tracks[trackIdx].clips[clipIdx].timelineDuration
            if timeline.rippleEditEnabled {
                shiftSubsequentClips(in: &timeline.tracks[trackIdx], afterIndex: clipIdx, delta: newDuration - oldDuration)
            }
            return
        }
    }

    /// Maps a local timeline time [0...timelineDuration] to the source media time offset,
    /// accounting for reverse playback, freeze frame, constant speed, or piecewise speed ramps.
    public static func mapTimelineOffsetToSourceOffset(clip: TimelineClip, localTimelineOffset: Double) -> Double {
        if clip.isFreezeFrame {
            return (clip.freezeSourceTime ?? clip.sourceStart) - clip.sourceStart
        }
        let duration = max(0.001, clip.timelineDuration)
        let normT = max(0.0, min(1.0, localTimelineOffset / duration))
        let forwardSourceOffset: Double
        if clip.speedRampPoints.count >= 2 {
            let sorted = clip.speedRampPoints.sorted { $0.normalizedTime < $1.normalizedTime }
            var totalArea = 0.0
            var partialArea = 0.0
            for idx in 0..<(sorted.count - 1) {
                let a = sorted[idx]
                let b = sorted[idx + 1]
                let segWidth = max(0.0001, b.normalizedTime - a.normalizedTime)
                let segArea = segWidth * (a.speed + b.speed) * 0.5
                totalArea += segArea
                if normT >= b.normalizedTime {
                    partialArea += segArea
                } else if normT > a.normalizedTime {
                    let frac = (normT - a.normalizedTime) / segWidth
                    let speedAtT = a.speed + (b.speed - a.speed) * frac
                    partialArea += (normT - a.normalizedTime) * (a.speed + speedAtT) * 0.5
                }
            }
            let ratio = totalArea > 0 ? (partialArea / totalArea) : normT
            forwardSourceOffset = ratio * clip.sourceDuration
        } else {
            forwardSourceOffset = localTimelineOffset * clip.speed
        }

        let clampedForward = max(0.0, min(clip.sourceDuration, forwardSourceOffset))
        return clip.isReversed ? max(0.0, clip.sourceDuration - clampedForward) : clampedForward
    }

    // MARK: - Grouping & Pre-Compositions

    @discardableResult
    public static func groupClips(_ clipIDs: [UUID], name: String = "Clip Group", in timeline: inout Timeline) -> ClipGroup? {
        guard clipIDs.count >= 2 else { return nil }
        let group = ClipGroup(name: name, clipIDs: clipIDs)
        timeline.groups.append(group)
        for id in clipIDs {
            mutateClip(clipID: id, in: &timeline) { $0.groupID = group.id }
        }
        return group
    }

    @discardableResult
    public static func createPreComposition(
        from clipIDs: [UUID],
        name: String,
        in project: inout StudioProject
    ) -> PreComposition? {
        var extractedTracks: [Track] = []
        var earliestStart = Double.greatestFiniteMagnitude
        var latestEnd = 0.0

        for track in project.timeline.tracks {
            let matching = track.clips.filter { clipIDs.contains($0.id) }
            if !matching.isEmpty {
                for clip in matching {
                    earliestStart = min(earliestStart, clip.timelineStart)
                    latestEnd = max(latestEnd, clip.timelineEnd)
                }
                var subTrack = track
                subTrack.id = UUID()
                subTrack.clips = matching
                extractedTracks.append(subTrack)
            }
        }
        guard !extractedTracks.isEmpty, latestEnd > earliestStart else { return nil }

        // Normalize start times to 0 inside the pre-composition
        for tIdx in extractedTracks.indices {
            for cIdx in extractedTracks[tIdx].clips.indices {
                extractedTracks[tIdx].clips[cIdx].timelineStart -= earliestStart
            }
        }

        let preComp = PreComposition(
            name: name,
            timeline: Timeline(tracks: extractedTracks),
            aspectRatio: project.aspectRatio,
            frameRate: project.frameRate
        )
        project.preCompositions.append(preComp)

        // Remove original clips from main timeline
        for tIdx in project.timeline.tracks.indices {
            project.timeline.tracks[tIdx].clips.removeAll { clipIDs.contains($0.id) }
        }

        // Place pre-comp clip on primary video track
        let preCompClip = TimelineClip(
            name: name,
            preCompID: preComp.id,
            kind: .preComposition,
            timelineStart: earliestStart,
            sourceStart: 0,
            sourceDuration: latestEnd - earliestStart
        )
        if let vTrack = project.timeline.tracks.first(where: { $0.type == .video }) {
            addClip(preCompClip, toTrack: vTrack.id, in: &project.timeline)
        }
        return preComp
    }

    // MARK: - Precision Frame Stepping & Lookup

    public static func stepFrame(playhead: Double, deltaFrames: Int, frameRate: Double, maxDuration: Double) -> Double {
        let frameDuration = 1.0 / max(1.0, frameRate)
        let next = playhead + Double(deltaFrames) * frameDuration
        return max(0.0, min(maxDuration, (next / frameDuration).rounded() * frameDuration))
    }

    public static func clip(byID id: UUID, in timeline: Timeline) -> TimelineClip? {
        for track in timeline.tracks {
            if let clip = track.clips.first(where: { $0.id == id }) {
                return clip
            }
        }
        return nil
    }

    public static func mutateClip(clipID: UUID, in timeline: inout Timeline, _ transform: (inout TimelineClip) -> Void) {
        for trackIdx in timeline.tracks.indices {
            if let clipIdx = timeline.tracks[trackIdx].clips.firstIndex(where: { $0.id == clipID }) {
                transform(&timeline.tracks[trackIdx].clips[clipIdx])
                return
            }
        }
    }

    // MARK: - Professional Layer Tools (Adjustment Layers, Reordering, Locking, Visibility)

    @discardableResult
    public static func addAdjustmentLayer(
        startTime: Double,
        duration: Double = 4.0,
        name: String = "Adjustment Layer",
        effects: [VFXEffect] = [],
        colorGrade: ColorGrade = ColorGrade(),
        in timeline: inout Timeline
    ) -> TimelineClip {
        let adjTrackID: UUID
        if let existing = timeline.tracks.first(where: { $0.type == .adjustment && !$0.isLocked }) {
            adjTrackID = existing.id
        } else {
            adjTrackID = addTrack(to: &timeline, type: .adjustment, name: "ADJ\(timeline.tracks.filter { $0.type == .adjustment }.count + 1)").id
        }
        let clip = TimelineClip(
            name: name,
            kind: .adjustment,
            timelineStart: max(0, startTime),
            sourceStart: 0,
            sourceDuration: max(0.2, duration),
            effects: effects,
            colorGrade: colorGrade
        )
        addClip(clip, toTrack: adjTrackID, in: &timeline)
        return clip
    }

    /// Reorders a track up or down in the visual layer stack and synchronizes `zIndex`.
    public static func reorderTrack(trackID: UUID, moveHigher: Bool, in timeline: inout Timeline) {
        guard let idx = timeline.tracks.firstIndex(where: { $0.id == trackID }) else { return }
        let targetIdx = moveHigher ? (idx - 1) : (idx + 1)
        guard timeline.tracks.indices.contains(targetIdx) else { return }
        timeline.tracks.swapAt(idx, targetIdx)
        normalizeTrackZIndices(in: &timeline)
    }

    public static func normalizeTrackZIndices(in timeline: inout Timeline) {
        // Tracks near index 0 sit visually higher (top of layer stack) for intuitive After Effects ordering
        let count = timeline.tracks.count
        for (idx, track) in timeline.tracks.enumerated() {
            if track.type == .audio || track.type == .voiceover {
                timeline.tracks[idx].zIndex = -(idx + 1) * 10
            } else {
                timeline.tracks[idx].zIndex = (count - idx) * 10
            }
        }
    }

    public static func toggleTrackLock(trackID: UUID, in timeline: inout Timeline) {
        guard let idx = timeline.tracks.firstIndex(where: { $0.id == trackID }) else { return }
        timeline.tracks[idx].isLocked.toggle()
    }

    public static func toggleTrackVisibility(trackID: UUID, in timeline: inout Timeline) {
        guard let idx = timeline.tracks.firstIndex(where: { $0.id == trackID }) else { return }
        timeline.tracks[idx].isHidden.toggle()
    }

    /// Duplicates a clip onto an overlay layer at the exact same timestamp for multi-layer compositing/masking.
    @discardableResult
    public static func duplicateClipAsOverlayLayer(clipID: UUID, in timeline: inout Timeline) -> TimelineClip? {
        guard let original = clip(byID: clipID, in: timeline) else { return nil }
        var copy = original
        copy.id = UUID()
        copy.name = "\(original.name) Layer"
        let overlayTrack = addTrack(to: &timeline, type: .overlay)
        addClip(copy, toTrack: overlayTrack.id, in: &timeline)
        normalizeTrackZIndices(in: &timeline)
        return copy
    }

    private static func shiftSubsequentClips(in track: inout Track, afterIndex: Int, delta: Double) {
        let startIndex = max(0, afterIndex + 1)
        guard startIndex < track.clips.count else { return }
        for idx in startIndex..<track.clips.count {
            track.clips[idx].timelineStart = max(0, track.clips[idx].timelineStart + delta)
        }
    }
}
