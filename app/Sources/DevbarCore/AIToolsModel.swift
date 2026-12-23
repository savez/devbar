import Foundation
import Observation

/// Una riga della sezione "Strumenti globali": lo stato aggregato sugli harness gestiti.
public struct ToolRow: Equatable, Identifiable, Sendable {
    /// Nome per la CLI (rtk, caveman, tokensave, tokeneconomizer).
    public var id: String
    public var display: String
    public var state: SwitchState
    /// Il binario (o il plugin) non è installato: prima va installato con `tool-install`.
    public var binaryMissing: Bool
}

/// Stato della finestra "AI setup": quattro strumenti, un interruttore ciascuno. Accendere
/// installa sugli harness gestiti dove manca, spegnere disinstalla dove c'è: sempre un piano da
/// confermare, mai eseguito da solo. Gli harness gestiti sono quelli della config (`harnesses`).
@Observable @MainActor
public final class AIToolsModel {
    public enum Phase: Equatable, Sendable { case idle, loading, ready, failed(String) }

    public static let tools = ["rtk", "caveman", "tokensave", "tokeneconomizer", "statusline"]
    /// Strumenti che devbar non disinstalla: caveman cambia modalità, la statusline resta installata.
    /// Strumento che devbar non installa più: si mostra solo se già presente, per consigliarne la rimozione.
    nonisolated public static let removalOnly = "tokeneconomizer"
    static let neverUninstalled: Set = ["caveman", "statusline"]
    static let displayNames = ["rtk": "RTK", "caveman": "caveman", "tokensave": "tokensave",
                               "tokeneconomizer": "TokenEconomizer", "statusline": "statusline"]

    public private(set) var rows: [ToolRow] = []
    public private(set) var phase: Phase = .idle
    public private(set) var managed: [String] = []
    public let confirmation: PlanConfirmation

    @ObservationIgnored private var statuses: [String: AIStatus] = [:]
    @ObservationIgnored private let runner: any ActionRunning
    @ObservationIgnored private let configStore: ConfigStore
    /// Dopo una modifica riuscita: aggiorna pannello e config.
    @ObservationIgnored public var onApplied: () async -> Void = {}

    public init(runner: any ActionRunning, configStore: ConfigStore = ConfigStore(), locks: SectionLocks? = nil) {
        self.runner = runner
        self.configStore = configStore
        confirmation = PlanConfirmation(runner: runner, locks: locks)
    }

    public var hasManagedHarness: Bool { !managed.isEmpty }

    public func load() async {
        phase = .loading
        managed = configStore.load().0.harnesses
        var fresh: [String: AIStatus] = [:]
        for t in Self.tools {
            // ai-status esce 3 con lo strumento assente: il JSON c'è comunque
            let r = await runner.run(action: ["run", "ai-status", t])
            guard let s = try? JSONDecoder().decode(AIStatus.self, from: r.stdout) else {
                phase = .failed("stato non disponibile")
                return
            }
            fresh[t] = s
        }
        statuses = fresh
        rows = Self.tools.compactMap { t in
            guard let s = fresh[t] else { return nil }
            return ToolRow(id: t, display: Self.displayNames[t] ?? t,
                           state: AISetup.switchState(status: s, managed: scope(t, s)), binaryMissing: !s.installed)
        }
        phase = .ready
    }

    /// Piano di ciò che l'interruttore farebbe; nessun piano se non c'è nulla da fare. Caveman
    /// si spegne dal cambio di modalità (`caveman-mode`) e la statusline non si disinstalla.
    public func requestToggle(_ tool: String, on: Bool) async {
        guard hasManagedHarness || tool == Self.removalOnly, let s = statuses[tool], !confirmation.busy else { return }
        // TokenEconomizer non si installa più da devbar: l'interruttore può solo toglierlo.
        if on && tool == Self.removalOnly { return }
        if on && !s.installed {
            guard AISetup.binaryInstallable.contains(tool) else { return }
            await confirmation.request(title: "Conferma installazione",
                                       actions: [ConfirmableAction(title: "Installa \(tool)", args: ["run", "tool-install", tool])])
            return
        }
        if !on && Self.neverUninstalled.contains(tool) { return }
        let actions = AISetup.switchActions(status: s, managed: scope(tool, s), turningOn: on)
        guard !actions.isEmpty else { return }
        await confirmation.request(title: on ? "Conferma installazione" : "Conferma disinstallazione", actions: actions)
    }

    /// Harness su cui agisce l'interruttore: i gestiti; per lo strumento in sola rimozione tutti,
    /// così si può togliere anche da un harness non gestito.
    private func scope(_ tool: String, _ s: AIStatus) -> [String] {
        tool == Self.removalOnly && s.installed ? s.harnesses.map(\.id) : managed
    }

    public func confirm() async {
        if await confirmation.confirm() { await onApplied() }
        await load()
    }
}
