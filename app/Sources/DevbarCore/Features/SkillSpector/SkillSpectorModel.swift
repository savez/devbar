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

/// Output di `skillspector-status`.
public struct SkillSpectorStatus: Decodable, Equatable, Sendable {
    public var installed: Bool
    public var uv: Bool
    public var brew: Bool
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
    }

    /// Piano senza `--yes`; dopo la conferma (`confirmInstall`) lo stato si rilegge.
    public func requestInstall() async {
        await confirmation.request(title: "Installare SkillSpector?",
                                   actions: [ConfirmableAction(title: "Installa SkillSpector",
                                                               args: ["run", "skillspector-install"])])
    }

    public func confirmInstall() async {
        _ = await confirmation.confirm()
        await loadStatus()
    }

    public func scan() async {
        if case .scanning = phase { return }
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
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

    /// nil se valido: URL git (https://, http://, git@) o percorso non vuoto. Non tocca il disco.
    /// Rifiuta opzioni (`-x`) e trasporti come `ext::`.
    public nonisolated static func inputError(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return "indica una cartella, un file o un URL" }
        if t.hasPrefix("-") { return "input non valido" }
        let isURL = t.range(of: "^(https?://|git@)[^[:space:]]+$", options: .regularExpression) != nil
        if isURL { return nil }
        if t.contains("::") || t.contains("://") { return "URL non supportato: usa https://, http:// o git@" }
        return nil
    }
}
