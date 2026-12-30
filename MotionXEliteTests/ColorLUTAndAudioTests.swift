import XCTest
@testable import MotionXElite

final class ColorLUTAndAudioTests: XCTestCase {

    func testCubeLUTGenerateAndParseRoundTrip() {
        var grade = ColorGrade()
        grade.exposure = 0.5
        grade.contrast = 1.15
        grade.temperature = 0.2
        grade.saturation = 1.1

        let cubeText = ColorGradingEngine.generateCubeLUTText(from: grade, title: "Cinema Gold", dimension: 5)
        let parsed = ColorGradingEngine.parseCubeLUT(text: cubeText)
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.title, "Cinema Gold")
        XCTAssertEqual(parsed?.dimension, 5)
        XCTAssertEqual(parsed?.values.count, 5 * 5 * 5 * 4)
    }

    func testAudioDuckingKeyframesAndCompressorLimiter() {
        let ducking = AudioDuckingConfig(isEnabled: true, duckAmountDB: -12.0, thresholdDB: -24.0, fadeDuration: 0.2)
        let keys = AudioStudioEngine.generateDuckingKeyframes(dialogueRanges: [(start: 2.0, end: 5.0)], config: ducking)
        XCTAssertEqual(keys.count, 4)
        XCTAssertEqual(keys[0].value, 1.0, accuracy: 0.001)
        XCTAssertLessThan(keys[1].value, 0.3)

        var samples: [Float] = [0.1, 0.95, -0.98, 0.001]
        var settings = AudioClipSettings()
        settings.compressor.isEnabled = true
        settings.limiter.isEnabled = true
        settings.limiter.ceilingDB = -1.0
        AudioStudioEngine.processAudioSamples(&samples, settings: settings)
        let maxCeiling = pow(10.0, Float(-1.0) / 20.0)
        XCTAssertLessThanOrEqual(abs(samples[1]), maxCeiling + 0.001)
        XCTAssertLessThanOrEqual(abs(samples[2]), maxCeiling + 0.001)
    }

    func testBeatDetectionOnSyntheticPulseTrain() {
        let sampleRate = 44_100.0
        let totalSamples = Int(sampleRate * 4.0) // 4 seconds
        var pcm = [Float](repeating: 0.01, count: totalSamples)
        // Inject strong 120 BPM drum transients every 0.5s
        for beat in 1..<7 {
            let center = Int(Double(beat) * 0.5 * sampleRate)
            for offset in 0..<1500 where (center + offset) < totalSamples {
                pcm[center + offset] = 0.9 * sin(Float(offset) * 0.1)
            }
        }
        let beats = pcm.withUnsafeBufferPointer { buf in
            AudioStudioEngine.detectBeatsFromPCM(samples: buf, sampleRate: sampleRate, sensitivity: 1.5)
        }
        XCTAssertGreaterThanOrEqual(beats.count, 4)
    }
}
