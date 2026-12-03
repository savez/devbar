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
}
