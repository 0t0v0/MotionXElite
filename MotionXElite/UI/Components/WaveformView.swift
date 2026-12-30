import SwiftUI

/// Renders normalized vDSP RMS audio waveform samples with overlaid musical beat markers.
public struct WaveformView: View {
    public let samples: [Float]
    public let beats: [BeatMarker]
    public let duration: Double

    public init(samples: [Float], beats: [BeatMarker] = [], duration: Double = 1.0) {
        self.samples = samples
        self.beats = beats
        self.duration = max(0.1, duration)
    }

    public var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                HStack(alignment: .center, spacing: 2) {
                    let displaySamples = samples.isEmpty ? Array(repeating: Float(0.12), count: 64) : samples
                    ForEach(Array(displaySamples.enumerated()), id: \.offset) { _, amp in
                        Capsule()
                            .fill(StudioTheme.goldGradient)
                            .frame(maxWidth: .infinity)
                            .frame(height: max(4, CGFloat(amp) * geo.size.height * 0.9))
                    }
                }

                ForEach(beats) { beat in
                    let x = CGFloat(beat.time / duration) * geo.size.width
                    Rectangle()
                        .fill(beat.isDownbeat ? StudioTheme.emerald : Color.white.opacity(0.6))
                        .frame(width: 1.5, height: geo.size.height)
                        .offset(x: x)
                }
            }
        }
        .frame(height: 68)
        .padding(8)
        .background(StudioTheme.obsidian)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .environment(\.layoutDirection, .leftToRight)
    }
}
