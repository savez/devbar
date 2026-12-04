import Foundation
import Observation

/// Formato del report di una scansione.
public enum ReportFormat: String, CaseIterable, Sendable {
    case json, markdown, sarif

    public var label: String {
        switch self {
        case .json: return "JSON"
        case .markdown: return "Markdown"
        case .sarif: return "SARIF"
        }
    }
}

/// Output di `skillspector-status`. `outdated`: la versione installata è più vecchia della minima
/// (2.13.9, serve per `scan --report`); `version` è nil se non leggibile.
public struct SkillSpectorStatus: Decodable, Equatable, Sendable {
    public var installed: Bool
    public var uv: Bool
    public var brew: Bool
    public var version: String?
    public var outdated: Bool

    public init(installed: Bool, uv: Bool, brew: Bool, version: String? = nil, outdated: Bool = false) {
        self.installed = installed; self.uv = uv; self.brew = brew
        self.version = version; self.outdated = outdated
    }

    /// Serve l'installazione (o l'aggiornamento) prima di poter scansionare.
    public var needsInstall: Bool { !installed || outdated }
}

/// Output di `skillspector-scan`. `exit` è il codice di SkillSpector (1: trovati problemi, non un errore).
public struct SkillSpectorScan: Decodable, Equatable, Sendable {
    public var input: String
    public var format: String
    public var report: String
    public var score: Int?
    public var severity: String?
    public var recommendation: String?
    public var findings: Int?
    public var exit: Int
}

/// Scansione di skill e repository con SkillSpector (sempre senza LLM, lato motore).
@Observable @MainActor
public final class SkillSpectorModel {
    public enum Phase: Equatable {
        case idle, scanning, done(SkillSpectorScan), failed(String)
    }

    public nonisolated static let actions = FeatureActionSpec(section: "skillspector", verbPrefixes: ["skillspector-"],
                                                  longVerbs: ["skillspector-scan", "skillspector-install"])

    public var input = ""
    public var format: ReportFormat = .markdown
    public private(set) var status: SkillSpectorStatus?
    /// true se l'ultima lettura dello stato è fallita (status nil): la finestra mostra errore e "Ricontrolla".
    public private(set) var statusFailed = false
    public private(set) var phase: Phase = .idle
    public let confirmation: PlanConfirmation

    @ObservationIgnored private let runner: any ActionRunning
    @ObservationIgnored private let locks: SectionLocks?

    public init(runner: any ActionRunning, locks: SectionLocks? = nil) {
        self.runner = runner
        self.locks = locks
        confirmation = PlanConfirmation(runner: runner, locks: locks)
    }

    public func loadStatus() async {
        let r = await runner.run(action: ["run", "skillspector-status"])
        status = r.rc < 2 ? try? JSONDecoder().decode(SkillSpectorStatus.self, from: r.stdout) : nil
        statusFailed = status == nil
    }

    /// Piano senza `--yes`. L'installazione gira nel Terminale e `confirmInstall` torna subito:
    /// lo stato si rilegge con `loadStatus` (tasto "Ricontrolla", app o finestra di nuovo attive).
    public func requestInstall() async {
        await confirmation.request(title: "Installare SkillSpector?",
                                   actions: [ConfirmableAction(title: "Installa SkillSpector",
                                                               args: ["run", "skillspector-install"])])
    }

    public func confirmInstall() async {
        _ = await confirmation.confirm()
    }

    public func scan() async {
        if case .scanning = phase { return }
        let text = Self.normalizedInput(input)
        if let e = Self.inputError(text) { phase = .failed(e); return }
        phase = .scanning
        let args = ["run", "skillspector-scan", text, format.rawValue]
        var r: (rc: Int32, stdout: Data) = (0, Data())
        if let locks {
            guard await locks.occupy(args, { r = await runner.run(action: args) }) else {
                phase = .failed("un'altra operazione di SkillSpector è in corso"); return
            }
        } else {
            r = await runner.run(action: args)
        }
        if r.rc < 2, let s = try? JSONDecoder().decode(SkillSpectorScan.self, from: r.stdout) {
            phase = .done(s)
        } else {
            phase = .failed(PlanConfirmation.engineError(r.stdout) ?? "scansione fallita (rc \(r.rc))")
        }
    }

    private nonisolated static func isGitURL(_ t: String) -> Bool {
        t.range(of: "^(https?://|git@)[^[:space:]]+$", options: .regularExpression) != nil
    }

    /// Testo ripulito per la scansione: spazi tolti e `~` espansa nei percorsi (gli URL restano intatti).
    public nonisolated static func normalizedInput(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty || isGitURL(t) { return t }
        return t.hasPrefix("~") ? (t as NSString).expandingTildeInPath : t
    }

    /// nil se valido: URL git (https://, http://, git@) o percorso assoluto (anche con `~`). Non tocca il disco.
    /// Rifiuta opzioni (`-x`), trasporti come `ext::` e percorsi relativi (la cartella di lavoro dell'app non conta).
    public nonisolated static func inputError(_ s: String) -> String? {
        let t = normalizedInput(s)
        if t.isEmpty { return "indica una cartella, un file o un URL" }
        if t.hasPrefix("-") { return "input non valido" }
        if isGitURL(t) { return nil }
        if t.contains("::") || t.contains("://") { return "URL non supportato: usa https://, http:// o git@" }
        if !t.hasPrefix("/") { return "percorso non assoluto: usa un percorso completo, ~/… o un URL" }
        return nil
    }
}
