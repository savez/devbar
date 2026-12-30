import Foundation

// MARK: - JSON del check `colima`

public struct ColimaProfile: Decodable, Equatable, Sendable {
    public var name: String
    public var status: String
    public var cpus: Int
    public var memoryBytes: Int
    public var diskBytes: Int
    public var isRunning: Bool { status == "Running" }
    public init(from decoder: Decoder) throws {
        let c = try top(decoder)
        name = try c.decode(String.self, forKey: AnyKey("name"))
        status = c.opt("status") ?? "Unknown"
        cpus = c.opt("cpus") ?? 0
        memoryBytes = c.opt("memoryBytes") ?? 0
        diskBytes = c.opt("diskBytes") ?? 0
    }
}

public struct ColimaStatus: Decodable, Equatable, Sendable {
    public var result: CheckResult
    public var profiles: [ColimaProfile]
    public var containers: [ContainerInfo]
    /// Il JSON non ha una chiave `running`: si deriva dai profili.
    public var running: Bool { profiles.contains { $0.isRunning } }
    public init(from decoder: Decoder) throws {
        result = try CheckResult(from: decoder)
        let c = try top(decoder)
        profiles = c.list("profiles")
        containers = c.list("containers")
    }
}

// MARK: - Stato dell'area

/// Stato di colima per il pannello e i Dettagli, calcolato da `check all`.
public struct ColimaPanel: Equatable, Sendable {
    public var kind: SectionKind
    public var summary: String
    public var running: Bool
    /// Profilo attivo (o il primo): quello che Avvia/Ferma del pannello comanda.
    public var profile: String?
    public var profiles: [ColimaProfile]
    public var containers: [ContainerInfo]

    public init(all: AllChecks) {
        let col = all.typed(ColimaStatus.self, "colima")
        kind = SectionKind.of(all.rows["colima"]?.state, hasRow: all.rows["colima"] != nil)
        // Non installato ma Kiri sì: l'area colima sparisce (Init solo se manca anche Kiri).
        if kind == .initOnly, let k = all.rows["kiri"]?.state, k != .unconfigured { kind = .hidden }
        running = col?.running ?? false
        containers = col?.containers ?? []
        profiles = col?.profiles ?? []
        let prof = col?.profiles.first(where: { $0.isRunning }) ?? col?.profiles.first
        profile = prof?.name
        if let p = prof {
            summary = (col?.running ?? false) ? "attivo, \(p.cpus) CPU, \(Fmt.gb(p.memoryBytes))" : "spento"
        } else {
            summary = all.rows["colima"]?.summary ?? ""
        }
    }

    /// "Avvia" se spento, "Ferma" se acceso.
    public var toggleTitle: String { running ? "Ferma" : "Avvia" }

    /// Un motore per profilo, quelli accesi prima.
    public var engines: [ContainerEngine] {
        guard kind == .shown else { return [] }
        let all = profiles.map { p in
            ContainerEngine(id: "colima/\(p.name)", title: p.name == "default" ? "colima" : "colima \(p.name)",
                            state: p.isRunning ? .running : .stopped, cpus: p.cpus, memoryBytes: p.memoryBytes,
                            containers: containers.filter { ($0.profile ?? "default") == p.name })
        }
        // Mai avviato: nessun profilo, ma "Avvia" lo crea.
        guard !all.isEmpty else {
            return [ContainerEngine(id: "colima/default", title: "colima", state: .stopped, cpus: 0, memoryBytes: 0, containers: [])]
        }
        return all.filter(\.isOn) + all.filter { !$0.isOn }
    }

    public var readout: Readout {
        switch kind {
        case .hidden: Readout()
        case .initOnly: Readout(tone: .info, subtitle: "non installato")
        case .shown: ContainerEngine.readout(engines)
        }
    }

    /// `run colima-start|colima-stop [profilo]`: il profilo "default" non si nomina.
    static func toggleArgs(running: Bool, profile: String?) -> [String] {
        var args = ["run", running ? "colima-stop" : "colima-start"]
        if let profile, profile != "default" { args.append(profile) }
        return args
    }
}
