import Foundation
import Observation

/// Esito di `devbar run code-mode status`.
public struct CodeModeStatus: Decodable, Equatable, Sendable {
    public var enabled: Bool
    public var settingsValid: Bool
    public var claudeFound: Bool
    public var version: String?
}

public enum CodeMode {
    public static let minVersion = "2.1.323"
    public static let docsURL = "https://code.claude.com/docs/en/code-mode"
    public static let note = "Sperimentale: può cambiare o sparire. Solo terminale interattivo di Claude Code; chi riprende una sessione (--continue, --resume) deve avere la variabile ancora impostata. Se la variabile è impostata nella shell, da qui non si vede."

    /// Avviso (non blocco) sotto la versione minima; versione ignota: nessun avviso.
    public static func versionWarning(_ version: String?) -> String? {
        guard let version else { return nil }
        let have = version.split(separator: ".").compactMap { Int($0) }
        let need = minVersion.split(separator: ".").compactMap { Int($0) }
        guard have.count == 3 else { return nil }
        for (h, n) in zip(have, need) where h != n { return h < n ? "Claude Code \(version): Code Mode richiede \(minVersion) o successivo." : nil }
        return nil
    }
}

/// Interruttore globale di Code Mode (solo Claude Code). Scrive `env` in ~/.claude/settings.json
/// con un piano da confermare, mai da solo. Disabilitato se claude non c'è o settings.json è rotto.
@Observable @MainActor
public final class CodeModeModel {
    public private(set) var status: CodeModeStatus?
    public private(set) var loadError: String?
    public let confirmation: PlanConfirmation

    @ObservationIgnored private let runner: any ActionRunning
    @ObservationIgnored public var onApplied: () async -> Void = {}

    public init(runner: any ActionRunning, locks: SectionLocks? = nil) {
        self.runner = runner
        confirmation = PlanConfirmation(runner: runner, locks: locks)
    }

    public var canToggle: Bool {
        guard let s = status else { return false }
        return s.claudeFound && s.settingsValid && !confirmation.busy
    }

    public func load() async {
        let r = await runner.run(action: ["run", "code-mode", "status"])
        if let s = try? JSONDecoder().decode(CodeModeStatus.self, from: r.stdout) {
            status = s; loadError = nil
        } else {
            status = nil; loadError = "stato di Code Mode non disponibile"
        }
    }

    public func requestToggle(on: Bool) async {
        guard canToggle else { return }
        await confirmation.request(title: on ? "Attivare Code Mode?" : "Disattivare Code Mode?",
                                   actions: [ConfirmableAction(title: on ? "Attiva Code Mode" : "Disattiva Code Mode",
                                                               args: ["run", "code-mode", on ? "on" : "off"])])
    }

    public func confirm() async {
        if await confirmation.confirm() { await onApplied() }
        await load()
    }
}
