import XCTest
@testable import MotionXElite

final class IntegrationPipelineTests: XCTestCase {

    @MainActor
    func testProjectPersistenceBackupDuplicateAndRecovery() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("MXE_Test_\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let pm = ProjectManager(baseDirectory: tempDir)
        var project = try pm.createProject(name: "مشروع اختبار", aspectRatio: .portrait9x16, frameRate: 60.0)
        project.subtitles.append(SubtitleCue(index: 1, startTime: 0, endTime: 2.5, text: "اختبار التصدير العربي"))
        try pm.saveProject(project, createBackup: true)
        try pm.writeRecoverySnapshot(project)

        XCTAssertTrue(pm.hasRecoverableSession)
        let recovered = try pm.recoverLastSession()
        XCTAssertEqual(recovered.name, "مشروع اختبار")
        XCTAssertEqual(recovered.subtitles.first?.text, "اختبار التصدير العربي")

        let duplicated = try pm.duplicateProject(id: project.id)
        XCTAssertNotEqual(duplicated.id, project.id)
        XCTAssertEqual(pm.projects.count, 2)
    }

    func testExportConfigurationEvenDimensionsAndCodecs() {
        var config = ExportConfiguration()
        config.resolution = .uhd4k
        let dims16x9 = config.outputDimensions(for: .landscape16x9)
        XCTAssertEqual(Int(dims16x9.width) % 2, 0)
        XCTAssertEqual(Int(dims16x9.height) % 2, 0)
        XCTAssertEqual(Int(dims16x9.width), 3840)
        XCTAssertEqual(Int(dims16x9.height), 2160)

        config.resolution = .custom
        config.customWidth = 1081
        config.customHeight = 1921
        let dimsCustom = config.outputDimensions(for: .portrait9x16)
        XCTAssertEqual(Int(dimsCustom.width), 1080)
        XCTAssertEqual(Int(dimsCustom.height), 1920)
    }
}
