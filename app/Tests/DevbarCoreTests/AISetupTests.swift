import Testing
import Foundation
@testable import DevbarCore

/// Runner finto: risposte per argomenti; registra le chiamate.
@MainActor
final class FakeActions: ActionRunning {
    var responses: [String: (rc: Int32, out: String)] = [:]
    /// Risposte consumate in ordine (prima di `responses`) per la stessa chiamata.
    var sequences: [String: [(rc: Int32, out: String)]] = [:]
    private(set) var calls: [[String]] = []
    func run(action args: [String]) async -> (rc: Int32, stdout: Data) {
        calls.append(args)
        let key = args.joined(separator: " ")
        var r = responses[key] ?? (0, "{}")
        if var q = sequences[key], !q.isEmpty { r = q.removeFirst(); sequences[key] = q }
        return (r.rc, Data(r.out.utf8))
    }
    var confirmed: [[String]] { calls.filter { $0.last == "--yes" } }
}

func detectJSON(_ hs: [(String, Bool, Bool)]) -> String {
    let items = hs.map { "{\"id\":\"\($0.0)\",\"installed\":\($0.1),\"managed\":\($0.2)}" }.joined(separator: ",")
    return "{\"harnesses\":[\(items)],\"tools\":{}}"
}

func statusJSON(_ tool: String, installed: Bool = true, _ hs: [(String, String)]) -> String {
    let items = hs.map { "{\"id\":\"\($0.0)\",\"state\":\"\($0.1)\"}" }.joined(separator: ",")
    return "{\"tool\":\"\(tool)\",\"installed\":\(installed),\"harnesses\":[\(items)]}"
}

func decode<T: Decodable>(_ s: String) -> T { try! JSONDecoder().decode(T.self, from: Data(s.utf8)) }

@MainActor
struct AISetupTests {
    @Test func cliNameLowercases() {
        #expect(AISetup.cliName("RTK") == "rtk")
        #expect(AISetup.cliName("statusline") == "statusline")
    }

    @Test func newHarnessInstallsOnlyToolsInstalledElsewhere() {
        let rtk: AIStatus = decode(statusJSON("rtk", [("claude", "installed"), ("opencode", "missing")]))
        let caveman: AIStatus = decode(statusJSON("caveman", [("claude", "missing"), ("opencode", "missing")]))
        let ts: AIStatus = decode(statusJSON("tokensave", [("claude", "installed"), ("opencode", "installed")]))
        let abs: AIStatus = decode(statusJSON("statusline", installed: false, [("claude", "installed"), ("opencode", "unsupported")]))
        let acts = AISetup.installsForNewHarness("opencode", otherManaged: ["claude"], statuses: [rtk, caveman, ts, abs])
        #expect(acts.map(\.args) == [["run", "ai-install", "rtk", "opencode"]])
    }

    @Test func newHarnessIgnoresOutdatedElsewhereAndUsesOnlyManaged() {
        let rtk: AIStatus = decode(statusJSON("rtk", [("claude", "outdated"), ("copilot", "installed"), ("opencode", "outdated")]))
        // copilot installato ma non gestito, claude gestito ma non "installed": nessuna azione
        #expect(AISetup.installsForNewHarness("opencode", otherManaged: ["claude"], statuses: [rtk]).isEmpty)
    }
}

@MainActor
struct PlanConfirmationTests {
    @Test func planErrorShowsNoDialog() async {
        let f = FakeActions()
        f.responses["run a"] = (2, "{\"status\":\"error\"}")
        let c = PlanConfirmation(runner: f)
        let ok = await c.request(title: "t", actions: [ConfirmableAction(title: "A", args: ["run", "a"])])
        #expect(!ok && !c.dialogShown && c.error != nil)
    }

    @Test func combinedTextAndSequentialYes() async {
        let f = FakeActions()
        f.responses["run x 1"] = (0, "{\"plan\":true,\"commands\":[\"cmd1\"]}")
        f.responses["run x 2"] = (0, "{\"plan\":true,\"commands\":[\"cmd2\"]}")
        let c = PlanConfirmation(runner: f)
        await c.request(title: "t", actions: [ConfirmableAction(title: "X1", args: ["run", "x", "1"]),
                                              ConfirmableAction(title: "X2", args: ["run", "x", "2"])])
        #expect(c.text == "X1\n  cmd1\nX2\n  cmd2")
        #expect(f.confirmed.isEmpty)
        #expect(await c.confirm())
        #expect(f.confirmed == [["run", "x", "1", "--yes"], ["run", "x", "2", "--yes"]])
        #expect(!c.isPending)
    }

    @Test func stopsAtFirstFailure() async {
        let f = FakeActions()
        f.responses["run x 1"] = (0, "{\"commands\":[\"c\"]}")
        f.responses["run x 2"] = (0, "{\"commands\":[\"c\"]}")
        f.responses["run x 1 --yes"] = (2, "{}")
        let c = PlanConfirmation(runner: f)
        await c.request(title: "t", actions: [ConfirmableAction(title: "X1", args: ["run", "x", "1"]),
                                              ConfirmableAction(title: "X2", args: ["run", "x", "2"])])
        #expect(await c.confirm() == false)
        #expect(f.confirmed.count == 1)
        #expect(c.error == "X1: fallito (rc 2)")
    }

    @Test func cancelClears() async {
        let f = FakeActions()
        f.responses["run x"] = (0, "{\"commands\":[\"c\"]}")
        let c = PlanConfirmation(runner: f)
        await c.request(title: "t", actions: [ConfirmableAction(title: "X", args: ["run", "x"])])
        c.cancel()
        #expect(!c.isPending && !c.dialogShown)
    }
}

@MainActor
struct PlanConfirmationEmptyTests {
    @Test func zeroLinePlanShowsNoDialog() async {
        let f = FakeActions()
        f.responses["run x"] = (0, "")
        let c = PlanConfirmation(runner: f)
        let ok = await c.request(title: "T", actions: [ConfirmableAction(title: "X", args: ["run", "x"])])
        #expect(!ok && !c.dialogShown && !c.isPending && c.error == "T: nessun piano")
    }
}
