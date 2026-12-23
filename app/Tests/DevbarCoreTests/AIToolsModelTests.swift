import Testing
import Foundation
@testable import DevbarCore

@MainActor
struct AIToolsModelTests {
    func store(harnesses: [String]) -> ConfigStore {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("devbar-ai-\(UUID().uuidString)/config.json")
        let s = ConfigStore(url: url)
        _ = try? s.update { $0.harnesses = harnesses }
        return s
    }
    func fake(_ statuses: [String: String]) -> FakeActions {
        let f = FakeActions()
        for (tool, json) in statuses { f.responses["run ai-status \(tool)"] = (0, json) }
        return f
    }
    let all = [
        "rtk": statusJSON("rtk", [("claude", "installed"), ("opencode", "installed")]),
        "caveman": statusJSON("caveman", [("claude", "installed"), ("opencode", "missing")]),
        "tokensave": statusJSON("tokensave", [("claude", "installed"), ("opencode", "missing")]),
        "tokeneconomizer": statusJSON("tokeneconomizer", installed: false, [("claude", "missing"), ("opencode", "unsupported")]),
        "statusline": statusJSON("statusline", [("claude", "missing"), ("opencode", "unsupported")]),
    ]

    @Test func uninstallActionIsInAISection() {
        #expect(ActionSection.of(["run", "ai-uninstall", "rtk", "claude"]) == ActionSection.ai)
    }

    @Test func loadBuildsRowsFromStatus() async {
        let m = AIToolsModel(runner: fake(all), configStore: store(harnesses: ["claude", "opencode"]))
        await m.load()
        #expect(m.phase == .ready && m.hasManagedHarness)
        #expect(m.rows.map(\.id) == ["rtk", "caveman", "tokensave", "tokeneconomizer", "statusline"])
        #expect(m.rows.map(\.display) == ["RTK", "caveman", "tokensave", "TokenEconomizer", "statusline"])
        #expect(m.rows.map(\.state) == [.on, .partial, .partial, .off, .off])
        #expect(m.rows.map(\.binaryMissing) == [false, false, false, true, false])
    }

    @Test func toggleOffPlansUninstallForInstalledManagedHarnesses() async {
        let f = fake(all)
        f.responses["run ai-uninstall tokensave claude"] = (0, "{\"plan\":true,\"commands\":[\"tokensave uninstall --agent claude --keep-git-hooks\"]}")
        let m = AIToolsModel(runner: f, configStore: store(harnesses: ["claude", "opencode"]))
        await m.load()
        await m.requestToggle("tokensave", on: false)
        #expect(m.confirmation.dialogShown)
        #expect(m.confirmation.text == "tokensave uninstall --agent claude --keep-git-hooks")
        #expect(f.calls.last == ["run", "ai-uninstall", "tokensave", "claude"])
        #expect(f.confirmed.isEmpty)   // il piano non esegue nulla
    }

    @Test func confirmRunsWithYesThenReloadsAndNotifies() async {
        let f = fake(all)
        f.responses["run ai-uninstall tokensave claude"] = (0, "{\"plan\":true,\"commands\":[\"c\"]}")
        let m = AIToolsModel(runner: f, configStore: store(harnesses: ["claude"]))
        var applied = 0
        m.onApplied = { applied += 1 }
        await m.load()
        await m.requestToggle("tokensave", on: false)
        await m.confirm()
        #expect(f.confirmed == [["run", "ai-uninstall", "tokensave", "claude", "--yes"]])
        #expect(applied == 1)
        #expect(f.calls.filter { $0 == ["run", "ai-status", "tokensave"] }.count == 2)   // load + dopo la conferma
    }

    @Test func tokenEconomizerRemovalCoversUnmanagedHarnesses() async {
        var s = all
        s["tokeneconomizer"] = statusJSON("tokeneconomizer", installed: true, [("claude", "missing"), ("copilot", "installed"), ("opencode", "unsupported")])
        let f = fake(s)
        f.responses["run ai-uninstall tokeneconomizer copilot"] = (0, "{\"plan\":true,\"commands\":[\"copilot plugin uninstall x\"]}")
        let m = AIToolsModel(runner: f, configStore: store(harnesses: ["claude"]))
        await m.load()
        #expect(m.rows.first { $0.id == "tokeneconomizer" }?.state == .partial)
        await m.requestToggle("tokeneconomizer", on: false)
        #expect(f.calls.last == ["run", "ai-uninstall", "tokeneconomizer", "copilot"])
    }

    @Test func tokenEconomizerCannotBeTurnedOn() async {
        let f = fake(all)
        let m = AIToolsModel(runner: f, configStore: store(harnesses: ["claude"]))
        await m.load()
        let before = f.calls.count
        await m.requestToggle("tokeneconomizer", on: true)
        #expect(f.calls.count == before)
        #expect(!m.confirmation.dialogShown)
    }

    @Test func cavemanSwitchOffAndMissingPluginPlanNothing() async {
        let f = fake(all)
        let m = AIToolsModel(runner: f, configStore: store(harnesses: ["claude"]))
        await m.load()
        let before = f.calls.count
        await m.requestToggle("caveman", on: false)   // spegnere caveman è il cambio di modalità, non qui
        #expect(f.calls.count == before && !m.confirmation.dialogShown)
    }

    @Test func statuslineOnlyWithClaudeManagedAndNeverUninstalls() async {
        let f = fake(all)
        f.responses["run ai-install statusline claude"] = (0, "{\"plan\":true,\"commands\":[\"imposta statusLine\"]}")
        let m = AIToolsModel(runner: f, configStore: store(harnesses: ["opencode"]))
        await m.load()
        #expect(m.rows.first { $0.id == "statusline" }?.state == .unavailable)   // claude non gestito: la riga non compare in UI
        let c = AIToolsModel(runner: f, configStore: store(harnesses: ["claude"]))
        await c.load()
        #expect(c.rows.first { $0.id == "statusline" }?.state == .off)
        await c.requestToggle("statusline", on: true)
        #expect(f.calls.last == ["run", "ai-install", "statusline", "claude"])
        c.confirmation.cancel()
        let before = f.calls.count
        await c.requestToggle("statusline", on: false)   // nessuna disinstallazione della statusline
        #expect(f.calls.count == before && !c.confirmation.dialogShown)
    }

    @Test func noManagedHarnessDisablesSwitches() async {
        let f = fake(all)
        let m = AIToolsModel(runner: f, configStore: store(harnesses: []))
        await m.load()
        #expect(!m.hasManagedHarness)
        #expect(m.rows.allSatisfy { $0.state == .unavailable })
        let before = f.calls.count
        await m.requestToggle("rtk", on: false)
        #expect(f.calls.count == before && !m.confirmation.dialogShown)
    }

    @Test func unreadableStatusFails() async {
        let f = FakeActions()
        f.responses["run ai-status rtk"] = (0, "boh")
        let m = AIToolsModel(runner: f, configStore: store(harnesses: ["claude"]))
        await m.load()
        #expect(m.phase == .failed("stato non disponibile"))
    }
}
