import XCTest
@testable import MotionXElite

final class ArabicTextAndSRTTests: XCTestCase {

    func testArabicDetectionAndBiDiDirection() {
        XCTAssertTrue(TextAndArabicEngine.containsArabic("موشن إكس إيليت"))
        XCTAssertTrue(TextAndArabicEngine.containsArabic("MOTION X — مونتاج احترافي 2026"))
        XCTAssertFalse(TextAndArabicEngine.containsArabic("Pure English Title 2026"))

        XCTAssertEqual(
            TextAndArabicEngine.resolvedWritingDirection(for: "مرحباً بكم في MOTION X ELITE", mode: .auto),
            .rightToLeft
        )
        XCTAssertEqual(
            TextAndArabicEngine.resolvedWritingDirection(for: "Cinema Studio", mode: .auto),
            .leftToRight
        )
    }

    func testEasternAndWesternArabicNumeralsConversion() {
        let convertedToArabic = TextAndArabicEngine.formatNumerals("المشهد 12 - 2026", style: .easternArabic)
        XCTAssertEqual(convertedToArabic, "المشهد ١٢ - ٢٠٢٦")

        let convertedToWestern = TextAndArabicEngine.formatNumerals("المشهد ١٢ - ٢٠٢٦", style: .westernArabic)
        XCTAssertEqual(convertedToWestern, "المشهد 12 - 2026")
    }

    func testArabicSRTRoundTripParseAndExport() {
        let sampleSRT = """
        1
        00:00:01,000 --> 00:00:04,500
        مرحباً بكم في استوديو موشن إكس إيليت

        2
        00:00:05,250 --> 00:00:08,750
        تحرير فيديو احترافي مع دعم كامل للغة العربية
        """
        let cues = TextAndArabicEngine.parseSRT(sampleSRT)
        XCTAssertEqual(cues.count, 2)
        XCTAssertEqual(cues[0].languageCode, "ar")
        XCTAssertEqual(cues[0].startTime, 1.0, accuracy: 0.001)
        XCTAssertEqual(cues[0].endTime, 4.5, accuracy: 0.001)
        XCTAssertEqual(cues[1].text, "تحرير فيديو احترافي مع دعم كامل للغة العربية")

        let exported = TextAndArabicEngine.exportSRT(cues: cues)
        let reparsed = TextAndArabicEngine.parseSRT(exported)
        XCTAssertEqual(reparsed.count, 2)
        XCTAssertEqual(reparsed[0].text, cues[0].text)
        XCTAssertEqual(reparsed[1].text, cues[1].text)
    }
}
