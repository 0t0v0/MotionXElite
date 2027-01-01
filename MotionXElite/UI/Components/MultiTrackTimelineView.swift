import SwiftUI

/// Multi-track professional editing timeline with zoom, beat markers, playhead scrubbing,
/// clip selection, and track mute/hide/lock controls.
/// Deliberately preserves Left-to-Right chronological time progression even when Arabic RTL UI is active.
public struct MultiTrackTimelineView: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var localization: LocalizationManager

    private let basePixelsPerSecond: CGFloat = 60.0

    public init() {}

    public var body: some View {
        let pps = basePixelsPerSecond * CGFloat(max(0.3, min(4.0, coordinator.project.timeline.zoomScale)))
        let totalWidth = max(340, CGFloat(coordinator.project.duration + 3.0) * pps)

        VStack(spacing: 6) {
            // Timeline Zoom, BPM Badge & Quick Track Add Bar
            HStack(spacing: 10) {
                Button {
                    coordinator.commitEdit(actionName: "Add Video Track") { proj in
                        _ = TimelineEngine.addTrack(to: &proj.timeline, type: .overlay)
                        TimelineEngine.normalizeTrackZIndices(in: &proj.timeline)
                    }
                } label: {
                    Label(localization.localized("editor.addTrack"), systemImage: "plus.rectangle.on.rectangle")
                        .font(.caption.weight(.semibold))
                }
                .foregroundColor(StudioTheme.gold)

                Button {
                    coordinator.commitEdit(actionName: "Add Adjustment Layer") { proj in
                        let adj = TimelineEngine.addAdjustmentLayer(
                            startTime: coordinator.previewEngine.currentTime,
                            duration: min(4.0, max(1.0, proj.duration)),
                            in: &proj.timeline
                        )
                        TimelineEngine.normalizeTrackZIndices(in: &proj.timeline)
                        coordinator.selectedClipID = adj.id
                    }
                } label: {
                    Label("ADJ", systemImage: "slider.horizontal.below.square.filled.and.square")
                        .font(.caption.weight(.bold))
                }
                .foregroundColor(Color.purple.opacity(0.95))

                if let bpm = coordinator.project.detectedBPM, bpm > 0 {
                    Text("\(Int(bpm.rounded())) BPM")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(StudioTheme.obsidian)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(StudioTheme.goldBright)
                        .clipShape(Capsule())
                }

                Spacer()

                Image(systemName: "minus.magnifyingglass")
                    .font(.caption)
                    .foregroundColor(StudioTheme.textSecondary)
                Slider(value: Binding(
                    get: { coordinator.project.timeline.zoomScale },
                    set: { coordinator.project.timeline.zoomScale = $0 }
                ), in: 0.35...3.0)
                .tint(StudioTheme.gold)
                .frame(width: 96)
                Image(systemName: "plus.magnifyingglass")
                    .font(.caption)
                    .foregroundColor(StudioTheme.textSecondary)
            }
            .padding(.horizontal, 8)

            // Chronological Track Stack (Strict LTR time axis)
            ScrollView(.horizontal, showsIndicators: true) {
                ZStack(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 6) {
                        // Time Ruler + Beat / Scene / Manual Markers
                        rulerView(width: totalWidth, pps: pps)

                        // Tracks
                        ForEach(coordinator.project.timeline.tracks) { track in
                            trackRow(track: track, totalWidth: totalWidth, pps: pps)
                        }
                    }

                    // Gold Playhead Needle
                    let playheadX = 76 + CGFloat(coordinator.previewEngine.currentTime) * pps
                    Rectangle()
                        .fill(StudioTheme.goldBright)
                        .frame(width: 2)
                        .offset(x: playheadX)
                        .allowsHitTesting(false)
                }
                .frame(width: totalWidth + 92, alignment: .leading)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let x = max(0, value.location.x - 76)
                            let targetTime = Double(x / pps)
                            coordinator.previewEngine.seek(to: targetTime)
                        }
                )
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .padding(.vertical, 8)
        .background(StudioTheme.graphite)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(StudioTheme.panelBorder, lineWidth: 1)
        )
    }

    private func rulerView(width: CGFloat, pps: CGFloat) -> some View {
        let totalSecs = Int(ceil(coordinator.project.duration)) + 3
        return ZStack(alignment: .leading) {
            Rectangle()
                .fill(StudioTheme.obsidian)
                .frame(width: width + 76, height: 24)

            ForEach(0...totalSecs, id: \.self) { sec in
                VStack(spacing: 1) {
                    Text("\(sec)s")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundColor(StudioTheme.textSecondary)
                    Rectangle()
                        .fill(StudioTheme.textSecondary.opacity(0.4))
                        .frame(width: 1, height: 6)
                }
                .offset(x: 76 + CGFloat(sec) * pps)
            }

            // Legacy Beat Markers fallback when unified timelineMarkers has no beat markers
            if coordinator.project.timelineMarkers.isEmpty {
                ForEach(coordinator.project.beatMarkers) { beat in
                    Circle()
                        .fill(beat.isDownbeat ? StudioTheme.goldBright : StudioTheme.emerald)
                        .frame(width: 6, height: 6)
                        .offset(x: 73 + CGFloat(beat.time) * pps, y: 7)
                }
            }

            // Unified Koza Pro Timeline Markers (Beats, Downbeats, Scene Cuts, Black/Duplicate Frames, Manual)
            ForEach(coordinator.project.timelineMarkers) { marker in
                markerPin(for: marker)
                    .offset(x: 72 + CGFloat(marker.time) * pps, y: 5)
                    .onTapGesture {
                        coordinator.previewEngine.seek(to: marker.time)
                    }
            }
        }
    }

    private func markerPin(for marker: TimelineMarker) -> some View {
        let color: Color
        switch marker.kind {
        case .downbeat: color = StudioTheme.goldBright
        case .strongBeat: color = Color.orange
        case .beat: color = StudioTheme.emerald
        case .sceneCut: color = Color.cyan
        case .blackFrame: color = StudioTheme.danger
        case .duplicateFrame: color = Color.purple
        case .manual: color = Color.white
        }
        return RoundedRectangle(cornerRadius: 2)
            .fill(color)
            .frame(width: marker.kind == .downbeat || marker.kind == .sceneCut ? 6 : 4, height: 10)
    }

    private func trackRow(track: Track, totalWidth: CGFloat, pps: CGFloat) -> some View {
        HStack(spacing: 0) {
            // Track Header with Lock, Hide, Mute & Reorder Controls
            VStack(spacing: 3) {
                HStack(spacing: 3) {
                    Text(track.name)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(track.type == .adjustment ? Color.purple : StudioTheme.gold)
                    Button {
                        coordinator.commitEdit(actionName: "Move Track Up") { proj in
                            TimelineEngine.reorderTrack(trackID: track.id, moveHigher: true, in: &proj.timeline)
                        }
                    } label: {
                        Image(systemName: "chevron.up").font(.system(size: 8)).foregroundColor(StudioTheme.textSecondary)
                    }
                    Button {
                        coordinator.commitEdit(actionName: "Move Track Down") { proj in
                            TimelineEngine.reorderTrack(trackID: track.id, moveHigher: false, in: &proj.timeline)
                        }
                    } label: {
                        Image(systemName: "chevron.down").font(.system(size: 8)).foregroundColor(StudioTheme.textSecondary)
                    }
                }
                HStack(spacing: 5) {
                    Button {
                        coordinator.commitEdit(actionName: "Toggle Track Mute") { proj in
                            if let idx = proj.timeline.tracks.firstIndex(where: { $0.id == track.id }) {
                                proj.timeline.tracks[idx].isMuted.toggle()
                            }
                        }
                    } label: {
                        Image(systemName: track.isMuted ? "speaker.slash.fill" : "speaker.wave.1.fill")
                            .font(.system(size: 9))
                            .foregroundColor(track.isMuted ? StudioTheme.danger : StudioTheme.textSecondary)
                    }
                    Button {
                        coordinator.commitEdit(actionName: "Toggle Track Hide") { proj in
                            TimelineEngine.toggleTrackVisibility(trackID: track.id, in: &proj.timeline)
                        }
                    } label: {
                        Image(systemName: track.isHidden ? "eye.slash" : "eye")
                            .font(.system(size: 9))
                            .foregroundColor(track.isHidden ? StudioTheme.danger : StudioTheme.textSecondary)
                    }
                    Button {
                        coordinator.commitEdit(actionName: "Toggle Track Lock") { proj in
                            TimelineEngine.toggleTrackLock(trackID: track.id, in: &proj.timeline)
                        }
                    } label: {
                        Image(systemName: track.isLocked ? "lock.fill" : "lock.open")
                            .font(.system(size: 9))
                            .foregroundColor(track.isLocked ? StudioTheme.goldBright : StudioTheme.textSecondary)
                    }
                }
            }
            .frame(width: 76, height: 42)
            .background(StudioTheme.panel)

            // Clips Lane
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(StudioTheme.obsidian.opacity(0.65))
                    .frame(width: totalWidth, height: 42)

                ForEach(track.clips) { clip in
                    let isSelected = coordinator.selectedClipID == clip.id
                    let clipWidth = max(28, CGFloat(clip.timelineDuration) * pps)
                    let clipX = CGFloat(clip.timelineStart) * pps

                    HStack(spacing: 4) {
                        Text(clip.name)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        if !clip.effects.isEmpty {
                            Image(systemName: "sparkles")
                                .font(.system(size: 9))
                                .foregroundColor(StudioTheme.goldBright)
                        }
                        if clip.isReversed {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.system(size: 9))
                                .foregroundColor(StudioTheme.emerald)
                        }
                    }
                    .padding(.horizontal, 6)
                    .frame(width: clipWidth, height: 36, alignment: .leading)
                    .background(clipColor(for: track.type, selected: isSelected))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(isSelected ? StudioTheme.goldBright : Color.white.opacity(0.18), lineWidth: isSelected ? 2 : 1)
                    )
                    .offset(x: clipX)
                    .onTapGesture {
                        coordinator.selectedClipID = clip.id
                    }
                }
            }
        }
    }

    private func clipColor(for type: TrackType, selected: Bool) -> Color {
        let base: Color
        switch type {
        case .video: base = Color(red: 0.18, green: 0.34, blue: 0.56)
        case .overlay: base = Color(red: 0.34, green: 0.24, blue: 0.56)
        case .text: base = Color(red: 0.56, green: 0.42, blue: 0.16)
        case .adjustment: base = Color(red: 0.46, green: 0.24, blue: 0.42)
        case .audio, .voiceover: base = Color(red: 0.14, green: 0.44, blue: 0.36)
        }
        return selected ? base.opacity(0.95) : base.opacity(0.75)
    }
}
