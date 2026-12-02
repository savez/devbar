import Testing
import Foundation
@testable import DevbarCore

@MainActor
struct CodeModeModelTests {
    func status(enabled: Bool = false, valid: Bool = true, found: Bool = true, version: String? = "2.1.330") -> String {
        let v = version.map { "\"\($0)\"" } ?? "null"
        return "{\"enabled\":\(enabled),\"settingsValid\":\(valid),\"claudeFound\":\(found),\"version\":\(v)}"
    }

    @Test func codeModeIsInAISection() {
        #expect(ActionSection.of(["run", "code-mode", "on"]) == ActionSection.ai)
    }

    @Test func versionWarningBelowMinimumOnly() {
        #expect(CodeMode.versionWarning("2.1.300") != nil)
        #expect(CodeMode.versionWarning("2.0.999") != nil)
        #expect(CodeMode.versionWarning("2.1.323") == nil)
        #expect(CodeMode.versionWarning("2.2.0") == nil)
        #expect(CodeMode.versionWarning("3.0.0") == nil)
        #expect(CodeMode.versionWarning(nil) == nil)   // versione ignota: nessun avviso
    }

    @Test func loadReadsStatusAndGatesToggle() async {
        let f = FakeActions()
        f.responses["run code-mode status"] = (0, status(enabled: true))
        let m = CodeModeModel(runner: f)
        await m.load()
        #expect(m.status?.enabled == true && m.canToggle)
        f.responses["run code-mode status"] = (0, status(found: false))
        await m.load()
        #expect(!m.canToggle)                       // claude non trovato: interruttore disabilitato
        f.responses["run code-mode status"] = (0, status(valid: false))
        await m.load()
        #expect(!m.canToggle)                       // settings.json non valido: non si scrive
    }

    @Test func toggleOnPlansThenConfirmRunsWithYesAndReloads() async {
        let f = FakeActions()
        f.responses["run code-mode status"] = (0, status())
        f.responses["run code-mode on"] = (0, "{\"plan\":true,\"commands\":[\"imposta env\"]}")
        let m = CodeModeModel(runner: f)
        var applied = 0
        m.onApplied = { applied += 1 }
        await m.load()
        await m.requestToggle(on: true)
        #expect(m.confirmation.dialogShown && f.confirmed.isEmpty)
        await m.confirm()
        #expect(f.confirmed == [["run", "code-mode", "on", "--yes"]])
        #expect(applied == 1)
        #expect(f.calls.filter { $0 == ["run", "code-mode", "status"] }.count == 2)
    }

    @Test func toggleDoesNothingWhenDisabled() async {
        let f = FakeActions()
        f.responses["run code-mode status"] = (0, status(found: false))
        let m = CodeModeModel(runner: f)
        await m.load()
        let before = f.calls.count
        await m.requestToggle(on: true)
        #expect(f.calls.count == before && !m.confirmation.dialogShown)
    }
}
