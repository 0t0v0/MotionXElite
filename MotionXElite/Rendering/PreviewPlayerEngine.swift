import Foundation
import CoreImage
import UIKit
import QuartzCore

/// Frame-accurate real-time playback and scrubbing engine driven by CADisplayLink
/// and adaptive resolution scaling based on device thermal state.
@MainActor
public final class PreviewPlayerEngine: ObservableObject {
    @Published public private(set) var currentPreviewImage: CGImage?
    @Published public private(set) var isPlaying: Bool = false
    @Published public private(set) var currentTime: Double = 0.0
    @Published public private(set) var actualFPS: Double = 0.0

    private let compositor = VideoCompositorEngine()
    private let renderQueue = DispatchQueue(label: "com.motionxelite.preview.render", qos: .userInteractive)
    private var displayLink: CADisplayLink?
    private var lastTickTimestamp: CFTimeInterval = 0
    private var isRenderingFrame = false

    private var projectProvider: (() -> StudioProject)?
    private var mediaURLResolver: ((MediaAsset, Bool) -> URL)?
    private var qualityProvider: (() -> AdaptivePreviewQuality)?

    public init() {}

    public func configure(
        projectProvider: @escaping () -> StudioProject,
        mediaURLResolver: @escaping (MediaAsset, Bool) -> URL,
        qualityProvider: @escaping () -> AdaptivePreviewQuality
    ) {
        self.projectProvider = projectProvider
        self.mediaURLResolver = mediaURLResolver
        self.qualityProvider = qualityProvider
    }

    public func play() {
        guard !isPlaying else { return }
        isPlaying = true
        lastTickTimestamp = CACurrentMediaTime()
        let link = CADisplayLink(target: self, selector: #selector(handleDisplayLink(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 60, preferred: 30)
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    public func pause() {
        isPlaying = false
        displayLink?.invalidate()
        displayLink = nil
    }

    public func togglePlayPause() {
        isPlaying ? pause() : play()
    }

    public func seek(to time: Double) {
        let duration = projectProvider?().duration ?? 1.0
        currentTime = max(0.0, min(duration, time))
        renderCurrentFrame()
    }

    public func stepFrame(delta: Int) {
        pause()
        guard let project = projectProvider?() else { return }
        currentTime = TimelineEngine.stepFrame(
            playhead: currentTime,
            deltaFrames: delta,
            frameRate: project.frameRate,
            maxDuration: project.duration
        )
        renderCurrentFrame()
    }

    public func renderCurrentFrame() {
        guard let project = projectProvider?(),
              let resolver = mediaURLResolver else { return }
        if isRenderingFrame { return }
        isRenderingFrame = true

        let targetTime = currentTime
        let qualityScale = qualityProvider?().scaleFactor ?? 1.0
        let baseSize = project.aspectRatio.resolution(baseShortSide: 720)
        let previewSize = CGSize(
            width: max(160, (baseSize.width * qualityScale).rounded()),
            height: max(160, (baseSize.height * qualityScale).rounded())
        )

        renderQueue.async { [weak self] in
            guard let self else { return }
            let ciImage = self.compositor.renderFrame(
                project: project,
                at: targetTime,
                outputSize: previewSize,
                mediaURLResolver: resolver,
                includeSubtitles: true
            )
            let cgImage = MetalContext.shared.ciContext.createCGImage(
                ciImage,
                from: CGRect(origin: .zero, size: previewSize)
            )
            DispatchQueue.main.async {
                self.currentPreviewImage = cgImage
                self.isRenderingFrame = false
            }
        }
    }

    @objc private func handleDisplayLink(_ link: CADisplayLink) {
        let now = link.timestamp
        let dt = now - lastTickTimestamp
        lastTickTimestamp = now
        guard dt > 0, let project = projectProvider?() else { return }

        actualFPS = 1.0 / dt
        let nextTime = currentTime + dt
        if nextTime >= project.duration {
            currentTime = 0.0
            pause()
        } else {
            currentTime = nextTime
        }
        renderCurrentFrame()
    }
}
