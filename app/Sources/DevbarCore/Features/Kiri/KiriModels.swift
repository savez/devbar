import Foundation

// MARK: - JSON del check `kiri`

public struct KiriEngine: Decodable, Equatable, Sendable {
    /// "awake", "asleep" (VM in pausa) o "stopped".
    public var state: String
    public var version: String
    public var cpus: Int
    public var memoryBytes: Int
    public var containersRunning: Int
    public var isRunning: Bool { state != "stopped" }
    public init(from decoder: Decoder) throws {
        let c = try top(decoder)
        state = c.opt("state") ?? "stopped"
        version = c.opt("version") ?? ""
        cpus = c.opt("cpus") ?? 0
        memoryBytes = c.opt("memoryBytes") ?? 0
        containersRunning = c.opt("containersRunning") ?? 0
    }
}

public struct KiriStatus: Decodable, Equatable, Sendable {
    public var result: CheckResult
    public var engine: KiriEngine?
    public var containers: [ColimaContainer]
    public var running: Bool { engine?.isRunning ?? false }
    public init(from decoder: Decoder) throws {
        result = try CheckResult(from: decoder)
        let c = try top(decoder)
        engine = c.opt("engine")
        containers = c.list("containers")
    }
}

// MARK: - Stato dell'area

/// Stato di Kiri per il pannello e i Dettagli, calcolato da `check all`.
public struct KiriPanel: Equatable, Sendable {
    public var kind: SectionKind
    public var summary: String
    public var running: Bool
    public var engine: KiriEngine?
    public var containers: [ColimaContainer]

    public init(all: AllChecks) {
        let k = all.typed(KiriStatus.self, "kiri")
        // Non installato: nascosta (l'Init resta a colima).
        let k0 = SectionKind.of(all.rows["kiri"]?.state, hasRow: all.rows["kiri"] != nil)
        kind = k0 == .initOnly ? .hidden : k0
        running = k?.running ?? false
        engine = k?.engine
        containers = k?.containers ?? []
        if let e = k?.engine {
            switch e.state {
            case "stopped": summary = "spento"
            case "asleep": summary = "in pausa, \(e.cpus) CPU, \(Fmt.gb(e.memoryBytes))"
            default: summary = "attivo, \(e.cpus) CPU, \(Fmt.gb(e.memoryBytes))"
            }
        } else {
            summary = all.rows["kiri"]?.summary ?? ""
        }
    }

    /// "Avvia" se spento, "Ferma" se acceso (anche in pausa).
    public var toggleTitle: String { running ? "Ferma" : "Avvia" }

    /// Container in esecuzione (dal motore: non sveglia la VM in pausa) e stato.
    public var readout: Readout {
        switch kind {
        case .hidden: return Readout()
        case .initOnly: return Readout()
        case .shown:
            let n = engine?.containersRunning ?? 0
            return Readout(value: running && n > 0 ? "\(n)" : nil, tone: .info, subtitle: summary,
                           note: running && n > 0 ? (n == 1 ? "container attivo" : "container attivi") : nil)
        }
    }

    public var containerRows: [ContainerRow] {
        containers.map { ContainerRow(id: $0.id, name: $0.name, cpu: $0.cpu, mem: $0.mem) }
    }

    /// `run kiri-start|kiri-stop`.
    static func toggleArgs(running: Bool) -> [String] { ["run", running ? "kiri-stop" : "kiri-start"] }
}
