import Foundation

/// Porta pubblicata sul Mac e porta nel container.
public struct ContainerPort: Decodable, Equatable, Hashable, Sendable {
    public var host: Int
    public var container: Int

    /// Database e code: aprirli nel browser non serve.
    private static let notWeb: Set<Int> = [1433, 1521, 3306, 5432, 5672, 6379, 9092, 11211, 27017]
    public var url: URL? {
        Self.notWeb.contains(container) ? nil : URL(string: "\([443, 3443, 8443].contains(container) ? "https" : "http")://localhost:\(host)")
    }
}

/// Container di colima o Kiri, anche spento (`docker_containers` nel motore).
public struct ContainerInfo: Decodable, Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var state: String
    public var health: String
    public var project: String
    public var service: String
    public var image: String
    public var ports: [ContainerPort]
    /// 100 = un core.
    public var cpuPercent: Double
    public var memoryBytes: Int
    /// Solo colima.
    public var profile: String?

    public init(from decoder: Decoder) throws {
        let c = try top(decoder)
        id = c.opt("id") ?? ""
        name = c.opt("name") ?? ""
        state = c.opt("state") ?? ""
        health = c.opt("health") ?? ""
        project = c.opt("project") ?? ""
        service = c.opt("service") ?? ""
        image = c.opt("image") ?? ""
        ports = c.list("ports")
        cpuPercent = c.opt("cpuPercent") ?? 0
        memoryBytes = c.opt("memoryBytes") ?? 0
        profile = c.opt("profile")
    }

    public var running: Bool { state == "running" }

    public var tone: Tone {
        if state == "restarting" || state == "dead" || (running && health == "unhealthy") { return .action }
        return running ? .ok : .info
    }

    public var stateLabel: String {
        switch state {
        case "running": health == "unhealthy" ? "non in salute" : health == "starting" ? "in avvio" : "acceso"
        case "paused": "in pausa"
        case "restarting": "si riavvia"
        case "created": "mai avviato"
        case "dead": "in errore"
        default: "spento"
        }
    }

    /// Lo stesso container, spento.
    func stopped() -> ContainerInfo {
        var c = self
        (c.state, c.health, c.ports, c.cpuPercent, c.memoryBytes) = ("exited", "", [], 0, 0)
        return c
    }
}

/// Container dello stesso progetto compose; `project` vuoto: avviati a mano.
public struct ContainerGroup: Equatable, Sendable, Identifiable {
    public var id: String { project }
    public var project: String
    public var containers: [ContainerInfo]

    public var title: String { project.isEmpty ? "Senza progetto" : project }
    public var runningCount: Int { containers.filter(\.running).count }
    public var countLabel: String {
        switch runningCount {
        case 0: containers.count == 1 ? "spento" : "\(containers.count) spenti"
        case containers.count: containers.count == 1 ? "acceso" : "\(containers.count) accesi"
        default: "\(runningCount) di \(containers.count) accesi"
        }
    }

    /// Nel progetto basta il nome del servizio, se non è ripetuto.
    public func label(_ c: ContainerInfo) -> String {
        guard !project.isEmpty else { return c.name }
        if !c.service.isEmpty, containers.filter({ $0.service == c.service }).count == 1 { return c.service }
        return c.name.hasPrefix(project + "-") ? String(c.name.dropFirst(project.count + 1)) : c.name
    }
}

/// Un motore di container: Kiri o un profilo colima.
public struct ContainerEngine: Equatable, Sendable, Identifiable {
    public enum State: Equatable, Sendable { case running, paused, stopped }

    public var id: String
    public var title: String
    public var state: State
    public var cpus: Int
    /// Memoria assegnata alla VM.
    public var memoryBytes: Int
    public var containers: [ContainerInfo]
    /// Accesi e spenti secondo il motore, quando l'elenco non c'è (Kiri senza container accesi).
    public var reportedRunning = 0
    public var reportedStopped = 0

    public var isOn: Bool { state != .stopped }
    public var toggleTitle: String { isOn ? "Ferma" : "Avvia" }
    public var stateLabel: String {
        switch state {
        case .running: "attivo"
        case .paused: "in pausa"
        case .stopped: "spento"
        }
    }

    public var runningCount: Int { containers.isEmpty ? reportedRunning : containers.filter(\.running).count }
    public var usedMemory: Int { containers.reduce(0) { $0 + $1.memoryBytes } }
    public var usedCores: Double { containers.reduce(0) { $0 + $1.cpuPercent } / 100 }
    public var memoryFraction: Double { memoryBytes > 0 ? min(1, Double(usedMemory) / Double(memoryBytes)) : 0 }
    public var cpuFraction: Double { cpus > 0 ? min(1, usedCores / Double(cpus)) : 0 }
    public var memoryText: String { "\(Fmt.memory(usedMemory)) di \(Fmt.memory(memoryBytes))" }
    public var cpuText: String { String(format: "%.1f di %d core", usedCores, cpus) }

    /// Progetti con qualcosa di acceso prima, poi per nome; "Senza progetto" in fondo al suo gruppo.
    public var groups: [ContainerGroup] {
        Dictionary(grouping: containers, by: \.project).map { project, list in
            ContainerGroup(project: project, containers: list.sorted {
                $0.running != $1.running ? $0.running : $0.name < $1.name
            })
        }
        .sorted { a, b in
            if (a.runningCount > 0) != (b.runningCount > 0) { return a.runningCount > 0 }
            if a.project.isEmpty != b.project.isEmpty { return b.project.isEmpty }
            return a.project < b.project
        }
    }

    /// Cosa dire quando non c'è un elenco; nil se c'è o se il motore è spento.
    public var emptyMessage: String? {
        guard containers.isEmpty, isOn else { return nil }
        if reportedRunning > 0 {
            return state == .paused ? "In pausa: i container riprendono quando servono."
                : "I container ci sono, ma docker non risponde."
        }
        switch reportedStopped {
        case 0: return "Nessun container acceso."
        case 1: return "Nessun container acceso, 1 spento."
        default: return "Nessun container acceso, \(reportedStopped) spenti."
        }
    }

    /// Riga del pannello per uno o più motori dello stesso tipo.
    static func readout(_ engines: [ContainerEngine]) -> Readout {
        let on = engines.filter(\.isOn)
        guard !on.isEmpty else { return Readout(tone: .info, subtitle: "spento") }
        let n = on.reduce(0) { $0 + $1.runningCount }
        guard n > 0 else {
            return Readout(tone: .info, subtitle: on.contains { $0.state == .running } ? "attivo, nessun container acceso" : "in pausa")
        }
        let used = on.reduce(0) { $0 + $1.usedMemory }, total = on.reduce(0) { $0 + $1.memoryBytes }
        return Readout(value: "\(n)", tone: .info, subtitle: n == 1 ? "container acceso" : "container accesi",
                       note: used > 0 ? "RAM \(Fmt.memory(used)) di \(Fmt.memory(total))" : nil)
    }
}

public extension Fmt {
    /// Sotto 1 GB in MB: 162424422 -> "155 MB"; altrimenti come `gb`.
    static func memory(_ bytes: Int) -> String {
        bytes < 1_073_741_824 ? "\(Int((Double(bytes) / 1_048_576).rounded())) MB" : gb(bytes)
    }
}

/// Modulo che possiede motori di container (colima, Kiri): l'area "Container" li mostra insieme.
@MainActor public protocol ContainerFeature: Feature {
    var engines: [ContainerEngine] { get }
    var busy: Bool { get }
    func toggle(_ engine: ContainerEngine) async
    func toggle(_ container: ContainerInfo) async
    func openLogs(_ container: ContainerInfo) async
}
