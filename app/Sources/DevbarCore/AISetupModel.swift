import Foundation
import Observation

/// Stato aggregato di uno strumento sugli harness gestiti (l'interruttore globale).
public enum SwitchState: Equatable, Sendable { case on, partial, off, unavailable }

/// Logica pura dell'AI setup. Nessuna scelta sta nelle viste.
public enum AISetup {
    /// Strumenti noti, nome per la CLI.
    public static let tools = ["rtk", "caveman", "tokensave", "tokeneconomizer", "statusline"]
    /// Strumenti il cui binario si può installare con `tool-install`.
    public static let binaryInstallable: Set<String> = ["rtk", "tokensave"]

    /// "RTK" -> "rtk": il pannello mostra i nomi, la CLI vuole il minuscolo.
    public static func cliName(_ display: String) -> String { display.lowercased() }

    public static func installAction(tool: String, harnesses: [String]) -> ConfirmableAction {
        ConfirmableAction(title: "Installa \(tool) su \(harnesses.joined(separator: ", "))",
                          args: ["run", "ai-install", tool] + harnesses)
    }

    public static func uninstallAction(tool: String, harnesses: [String]) -> ConfirmableAction {
        ConfirmableAction(title: "Disinstalla \(tool) da \(harnesses.joined(separator: ", "))",
                          args: ["run", "ai-uninstall", tool] + harnesses)
    }

    /// Harness gestiti che lo strumento supporta (stato diverso da `unsupported`), in ordine di stato.
    private static func managedStates(_ status: AIStatus, _ managed: [String]) -> [AIHarnessState] {
        status.harnesses.filter { managed.contains($0.id) && $0.state != "unsupported" }
    }

    /// Tutti installati: acceso; nessuno presente (né installato né `outdated`): spento; altrimenti
    /// parziale. `outdated` è presente ma da aggiornare: si deve poter disinstallare.
    /// Nessun harness gestito che lo strumento supporti: non disponibile.
    public static func switchState(status: AIStatus, managed: [String]) -> SwitchState {
        let hs = managedStates(status, managed)
        guard !hs.isEmpty else { return .unavailable }
        if hs.allSatisfy({ $0.state == "installed" }) { return .on }
        return hs.contains { $0.state == "installed" || $0.state == "outdated" } ? .partial : .off
    }

    /// Acceso: `ai-install` sui gestiti `missing`/`outdated`. Spento: `ai-uninstall` sui gestiti
    /// `installed`. Mai un harness fuori da `managed`. Vuoto se non c'è nulla da fare.
    public static func switchActions(status: AIStatus, managed: [String], turningOn: Bool) -> [ConfirmableAction] {
        let hs = managedStates(status, managed)
        if turningOn {
            let ids = hs.filter { $0.state == "missing" || $0.state == "outdated" }.map(\.id)
            return ids.isEmpty ? [] : [installAction(tool: status.tool, harnesses: ids)]
        }
        let ids = hs.filter { $0.state == "installed" }.map(\.id)
        return ids.isEmpty ? [] : [uninstallAction(tool: status.tool, harnesses: ids)]
    }

    /// Nuovo harness spuntato in impostazioni: per ogni strumento già `installed` su almeno un
    /// altro harness gestito, si propone `ai-install` per il nuovo. Mai eseguito da solo.
    public static func installsForNewHarness(_ new: String, otherManaged: [String],
                                             statuses: [AIStatus]) -> [ConfirmableAction] {
        let others = Set(otherManaged).subtracting([new])
        return statuses.compactMap { s in
            guard s.installed, s.tool != "tokeneconomizer",
                  let mine = s.harnesses.first(where: { $0.id == new })?.state,
                  mine == "missing" || mine == "outdated",
                  s.harnesses.contains(where: { others.contains($0.id) && $0.state == "installed" })
            else { return nil }
            return installAction(tool: s.tool, harnesses: [new])
        }
    }
}
