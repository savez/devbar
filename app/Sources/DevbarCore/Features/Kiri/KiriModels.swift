import Foundation

// MARK: - JSON del check `kiri`

public struct KiriEngine: Decodable, Equatable, Sendable {
    /// "awake", "asleep" (VM in pausa) o "stopped".
    public var state: String
    public var version: String
    public var cpus: Int
    public var memoryBytes: Int
    public var containersRunning: Int
    public var containersStopped: Int
    public var isRunning: Bool { state != "stopped" }
    public init(from decoder: Decoder) throws {
        let c = try top(decoder)
        state = c.opt("state") ?? "stopped"
        version = c.opt("version") ?? ""
        cpus = c.opt("cpus") ?? 0
        memoryBytes = c.opt("memoryBytes") ?? 0
        containersRunning = c.opt("containersRunning") ?? 0
        containersStopped = c.opt("containersStopped") ?? 0
    }
}

public struct KiriStatus: Decodable, Equatable, Sendable {
    public var result: CheckResult
    public var engine: KiriEngine?
    public var containers: [ContainerInfo]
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
    public var containers: [ContainerInfo]

    /// - Parameter previous: senza container accesi il motore non chiama docker (terrebbe sveglia
    ///   la VM): si tengono quelli già letti, spenti, se il numero torna.
    public init(all: AllChecks, previous: KiriPanel? = nil) {
        let k = all.typed(KiriStatus.self, "kiri")
        // Non installato: nascosta (l'Init resta a colima).
        let k0 = SectionKind.of(all.rows["kiri"]?.state, hasRow: all.rows["kiri"] != nil)
        kind = k0 == .initOnly ? .hidden : k0
        running = k?.running ?? false
        engine = k?.engine
        containers = k?.containers ?? []
        if containers.isEmpty, let e = k?.engine, e.isRunning, e.containersRunning == 0,
           let old = previous?.containers, !old.isEmpty, old.count == e.containersStopped {
            containers = old.map { $0.stopped() }
        }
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

    public var containerEngine: ContainerEngine {
        let state: ContainerEngine.State = !running ? .stopped : engine?.state == "asleep" ? .paused : .running
        return ContainerEngine(id: "kiri", title: "Kiri", state: state, cpus: engine?.cpus ?? 0,
                               memoryBytes: engine?.memoryBytes ?? 0, containers: running ? containers : [],
                               reportedRunning: engine?.containersRunning ?? 0, reportedStopped: engine?.containersStopped ?? 0)
    }

    public var readout: Readout { kind == .shown ? ContainerEngine.readout([containerEngine]) : Readout() }

    /// `run kiri-start|kiri-stop`.
    static func toggleArgs(running: Bool) -> [String] { ["run", running ? "kiri-stop" : "kiri-start"] }
}
