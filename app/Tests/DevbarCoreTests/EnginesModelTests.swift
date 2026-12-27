import Testing
import Foundation
@testable import DevbarCore

@MainActor
struct EnginesModelTests {
    private func loaded(_ f: FakeActions) async throws -> EnginesModel {
        let url = try #require(Bundle.module.url(forResource: "engines-status", withExtension: "json", subdirectory: "Fixtures/contract"))
        f.responses["run engines-status"] = (0, try String(contentsOf: url, encoding: .utf8))
        let m = EnginesModel(runner: f)
        await m.load()
        return m
    }

    @Test func panelShowsInstalledEngines() async throws {
        let m = try await loaded(FakeActions())
        #expect(m.engines.map(\.id) == ["strata", "omlx"])
        #expect(m.running.map(\.id) == ["omlx"])
        #expect(m.panelRows.map(\.id) == ["strata", "omlx"])   // strata è installato ma spento
        #expect(m.panelRows.map(\.toggleTitle) == ["Avvia", "Ferma"])
        #expect(m.running.first?.dashboardURL?.absoluteString == "http://127.0.0.1:8000/admin/dashboard")
        #expect(m.engines.allSatisfy { !$0.badge.isEmpty && !$0.advantages.isEmpty })
    }

    @Test func failedLoadDropsOldState() async throws {
        let f = FakeActions()
        let m = try await loaded(f)
        f.responses["run engines-status"] = (2, "")
        await m.load()
        #expect(m.loadFailed && m.running.isEmpty)
    }

    @Test func dashboardOpensOnlyHTTP() async throws {
        var e = try #require(try await loaded(FakeActions()).running.first)
        e.dashboard = "file:///etc/passwd"
        #expect(e.dashboardURL == nil)
        e.models.bytes = 4096
        #expect(!e.hasModels)
    }

    @Test func toggleStartsOrStopsAndKeepsTheError() async throws {
        let f = FakeActions()
        let m = try await loaded(f)
        await m.toggle(m.engines[1])
        #expect(f.calls.contains(["run", "engine-stop", "omlx"]))
        #expect(m.toggling == nil && m.toggleErrors.isEmpty && !m.busy)
        f.responses["run engine-start strata"] = (2, #"{"error":"memoria insufficiente"}"#)
        await m.toggle(m.engines[0])
        #expect(m.toggleErrors == ["strata": "memoria insufficiente"])
        #expect(ActionTimeout.isLong(["run", "engine-start", "strata"]))
    }

    @Test func removingModelsAsksBeforeRunning() async throws {
        let f = FakeActions()
        let m = try await loaded(f)
        f.responses["run engine-models-remove omlx"] = (0, #"{"tool":"omlx","plan":true,"commands":["rm -rf /x"]}"#)
        await m.requestRemoveModels(m.engines[1])
        #expect(m.confirmation.dialogShown && m.confirmation.text == "rm -rf /x")
        #expect(ActionSection.of(["run", "engine-models-remove", "omlx"]) == "engines")
    }
}
