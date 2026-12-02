import Testing
import Foundation
@testable import DevbarCore

/// Stato aggregato degli interruttori globali dell'AI setup (solo logica pura).
struct AISwitchTests {
    private func status(_ hs: [(String, String)]) -> AIStatus { decode(statusJSON("tokensave", hs)) }

    @Test func switchStateAllCombinations() {
        let hs = [("claude", "installed"), ("opencode", "installed"), ("codex", "unsupported"), ("cursor", "missing")]
        // cursor non è gestito, codex non è supportato: contano solo claude e opencode
        #expect(AISetup.switchState(status: status(hs), managed: ["claude", "opencode", "codex"]) == .on)
        #expect(AISetup.switchState(status: status(hs), managed: ["claude", "cursor"]) == .partial)
        #expect(AISetup.switchState(status: status(hs), managed: ["cursor"]) == .off)
        #expect(AISetup.switchState(status: status(hs), managed: ["codex"]) == .unavailable)
        #expect(AISetup.switchState(status: status(hs), managed: []) == .unavailable)
        // outdated conta come non installato
        let old = status([("claude", "installed"), ("opencode", "outdated")])
        #expect(AISetup.switchState(status: old, managed: ["claude", "opencode"]) == .partial)
        // tutto outdated: installato ma da aggiornare, non "spento" (si deve poter disinstallare)
        let allOld = status([("claude", "outdated"), ("opencode", "outdated")])
        #expect(AISetup.switchState(status: allOld, managed: ["claude", "opencode"]) == .partial)
    }

    @Test func switchActionsOnlyTouchManagedHarnesses() {
        let s = status([("claude", "installed"), ("opencode", "missing"), ("cursor", "installed"), ("codex", "outdated")])
        let on = AISetup.switchActions(status: s, managed: ["claude", "opencode", "codex"], turningOn: true)
        #expect(on.map(\.args) == [["run", "ai-install", "tokensave", "opencode", "codex"]])
        let off = AISetup.switchActions(status: s, managed: ["claude", "opencode", "codex"], turningOn: false)
        #expect(off.map(\.args) == [["run", "ai-uninstall", "tokensave", "claude"]])   // cursor non gestito: mai toccato
        #expect(off.first?.title == "Disinstalla tokensave da claude")
        // niente da fare: nessuna azione
        let done = status([("claude", "installed")])
        #expect(AISetup.switchActions(status: done, managed: ["claude"], turningOn: true).isEmpty)
        #expect(AISetup.switchActions(status: done, managed: [], turningOn: false).isEmpty)
    }
}
