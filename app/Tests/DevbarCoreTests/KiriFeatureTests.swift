import Foundation
import Testing
@testable import DevbarCore

@Suite struct KiriFeatureTests {
    private func row(_ status: String, rc: Int) throws -> (CheckResult, JSONValue) {
        let d = Data(#"{"status":"\#(status)","rc":\#(rc),"count":0,"summary":"","items":[]}"#.utf8)
        return (try JSONDecoder().decode(CheckResult.self, from: d), try JSONDecoder().decode(JSONValue.self, from: d))
    }

    private func all(colima: String, kiri: String) throws -> AllChecks {
        var a = AllChecks(rows: [:], raw: [:])
        for (name, st) in [("colima", colima), ("kiri", kiri)] {
            let (r, j) = try row(st, rc: st == "unconfigured" ? 3 : 1)
            a.rows[name] = r
            a.raw[name] = j
        }
        return a
    }

    @Test func showsOnlyInstalledRuntime() throws {
        let both = try all(colima: "ok", kiri: "ok")
        #expect(ColimaPanel(all: both).kind == .shown && KiriPanel(all: both).kind == .shown)
        let onlyKiri = try all(colima: "unconfigured", kiri: "ok")
        #expect(ColimaPanel(all: onlyKiri).kind == .hidden && KiriPanel(all: onlyKiri).kind == .shown)
        let onlyColima = try all(colima: "ok", kiri: "unconfigured")
        #expect(ColimaPanel(all: onlyColima).kind == .shown && KiriPanel(all: onlyColima).kind == .hidden)
        let none = try all(colima: "unconfigured", kiri: "unconfigured")
        #expect(ColimaPanel(all: none).kind == .initOnly && KiriPanel(all: none).kind == .hidden)
    }

    private func panel(running: Int, stopped: Int, state: String = "awake", previous: KiriPanel? = nil) throws -> KiriPanel {
        var a = try Fixture.all("all-rich")
        guard case .object(var k)? = a.raw["kiri"], case .object(var e)? = k["engine"] else { throw CancellationError() }
        (e["state"], e["containersRunning"], e["containersStopped"]) = (.string(state), .number(Double(running)), .number(Double(stopped)))
        k["engine"] = .object(e)
        k["containers"] = .array([])
        a.raw["kiri"] = .object(k)
        return KiriPanel(all: a, previous: previous)
    }

    @Test func groupsByProjectRunningFirst() throws {
        let e = KiriPanel(all: try Fixture.all("all-rich")).containerEngine
        #expect(e.groups.map(\.title) == ["negozio", "Senza progetto", "blog"])
        #expect(e.groups.map(\.countLabel) == ["3 di 4 accesi", "acceso", "2 spenti"])
        let shop = try #require(e.groups.first)
        #expect(shop.containers.map { shop.label($0) } == ["api", "db", "web", "migrazioni"])
        #expect(shop.containers.map(\.tone) == [.action, .ok, .ok, .info])
        #expect(e.runningCount == 4)
        #expect(e.memoryText == "1.4 GB di 8 GB" && e.cpuText == "0.5 di 4 core")
    }

    @Test func portsOpenOnlyWebServices() {
        #expect(ContainerPort(host: 5173, container: 5173).url?.absoluteString == "http://localhost:5173")
        #expect(ContainerPort(host: 8443, container: 443).url?.absoluteString == "https://localhost:8443")
        #expect(ContainerPort(host: 5433, container: 5432).url == nil)
    }

    /// Senza container accesi il motore non li elenca: restano quelli già letti, spenti.
    @Test func keepsKnownContainersWhenAllStop() throws {
        let before = KiriPanel(all: try Fixture.all("all-rich"))
        let after = try panel(running: 0, stopped: 7, previous: before)
        #expect(after.containers.count == 7 && after.containers.allSatisfy { !$0.running && $0.memoryBytes == 0 })
        #expect(after.readout.subtitle == "attivo, nessun container acceso")
        // Il numero non torna (rimossi altrove): elenco vecchio scartato.
        let changed = try panel(running: 0, stopped: 2, state: "asleep", previous: before)
        #expect(changed.containers.isEmpty)
        #expect(changed.containerEngine.emptyMessage == "Nessun container acceso, 2 spenti.")
    }

    @Test func dockerNotAnsweringIsNotEmpty() throws {
        let p = try panel(running: 3, stopped: 0)
        #expect(p.readout.value == "3")
        #expect(p.containerEngine.emptyMessage == "I container ci sono, ma docker non risponde.")
    }
}
