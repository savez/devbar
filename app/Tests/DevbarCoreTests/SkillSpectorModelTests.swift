import Testing
import Foundation
@testable import DevbarCore

@MainActor
struct SkillSpectorModelTests {
    func fixture(_ name: String) throws -> String {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures/contract"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    @Test func loadStatusDecodesFixture() async throws {
        let f = FakeActions()
        f.responses["run skillspector-status"] = (0, try fixture("skillspector-status"))
        let m = SkillSpectorModel(runner: f)
        await m.loadStatus()
        #expect(m.status == SkillSpectorStatus(installed: true, uv: false, brew: true))
    }

    @Test func scanWithExit1IsDone() async throws {
        let f = FakeActions()
        let json = try fixture("skillspector-scan").replacingOccurrences(of: "\"exit\": 0", with: "\"exit\": 1")
        f.responses["run skillspector-scan /Users/example/repos/web markdown"] = (0, json)
        let m = SkillSpectorModel(runner: f)
        m.input = "/Users/example/repos/web"
        await m.scan()
        guard case .done(let s) = m.phase else { Issue.record("phase \(m.phase)"); return }
        #expect(s.exit == 1 && s.findings == 2 && s.score == 42)
    }

    @Test func scanWithRc2IsFailedWithEngineError() async {
        let f = FakeActions()
        f.responses["run skillspector-scan /x json"] = (2, "{\"error\":\"skillspector non installato\"}")
        let m = SkillSpectorModel(runner: f)
        m.input = "/x"; m.format = .json
        await m.scan()
        #expect(m.phase == .failed("skillspector non installato"))
    }

    @Test func scanDoesNotStartWithEmptyInput() async {
        let f = FakeActions()
        let m = SkillSpectorModel(runner: f)
        m.input = "   "
        await m.scan()
        #expect(f.calls.isEmpty)
        #expect(m.phase != .scanning)
        if case .failed = m.phase {} else { Issue.record("atteso failed") }
    }

    @Test func requestInstallOpensPlanWithCommands() async throws {
        let f = FakeActions()
        f.responses["run skillspector-install"] = (0, try fixture("plan.skillspector"))
        let m = SkillSpectorModel(runner: f)
        await m.requestInstall()
        #expect(m.confirmation.dialogShown)
        #expect(m.confirmation.steps.first?.lines.count == 2)
        #expect(m.confirmation.text.contains("brew install uv"))
        f.responses["run skillspector-status"] = (0, "{\"installed\":true,\"uv\":true,\"brew\":true}")
        await m.confirmInstall()
        #expect(f.confirmed == [["run", "skillspector-install", "--yes"]])
        #expect(m.status?.installed == true)
    }

    @Test func inputErrorRejectsExtAndAcceptsHttps() {
        #expect(SkillSpectorModel.inputError("ext::sh -c id") != nil)
        #expect(SkillSpectorModel.inputError("") != nil)
        #expect(SkillSpectorModel.inputError("--help") != nil)
        #expect(SkillSpectorModel.inputError("https://github.com/NVIDIA/skillspector") == nil)
        #expect(SkillSpectorModel.inputError("git@github.com:a/b.git") == nil)
        #expect(SkillSpectorModel.inputError("/Users/me/skills") == nil)
    }

    @Test func actionSpecOwnsVerbs() {
        #expect(FeatureRegistry.spec(forVerb: "skillspector-scan")?.section == "skillspector")
    }
}
