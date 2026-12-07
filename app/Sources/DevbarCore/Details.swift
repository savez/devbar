import Foundation

// MARK: - Righe della finestra Dettagli

public struct BrewDetailRow: Equatable, Sendable, Identifiable {
    public var id: String { name }
    public var name: String
    public var installed: String
    public var available: String
    /// "Formula" | "Cask"
    public var kind: String
}

public struct VulnDetailRow: Equatable, Sendable, Identifiable {
    public var id: String { "\(formula) \(cve)" }
    public var formula: String
    public var cve: String
    /// "Critica", "Alta", "Media", "Bassa", "Sconosciuta"
    public var severity: String
    /// 4 critica … 0 sconosciuta: per ordinare per gravità.
    public var severityRank: Int
    public var fix: String
    public var tone: Tone
}

public struct AuditDetailRow: Equatable, Sendable, Identifiable {
    public var id: String { "\(tool) \(path)" }
    public var repo: String
    public var path: String
    /// "npm" | "composer"
    public var tool: String
    public var critical: Int
    public var high: Int
    public var moderate: Int
    public var low: Int
    public var error: String?
    /// Dal più grave al meno grave.
    public var packages: [AuditPackage] = []
    /// Comando che applica le correzioni sicure; `--force` solo se serve un salto di versione major.
    public var fixHint: String? {
        guard !packages.isEmpty else { return nil }
        if tool == "composer" { return "composer update" }
        let hasMajor = packages.contains { $0.fix.contains("(major)") }
        return hasMajor ? "npm audit fix  ·  npm audit fix --force (salti di versione major)" : "npm audit fix"
    }
    public var tone: Tone {
        if error != nil { return .info }
        if critical + high > 0 { return .risk }
        return moderate + low > 0 ? .action : .ok
    }
}

public struct AdvisoryDetailRow: Equatable, Sendable, Identifiable {
    public var id: String
    /// "Critica", "Alta", "Media", "Bassa", "Sconosciuta" o "Alert CERT"
    public var severity: String
    /// 5 alert, 4 critica … 0 sconosciuta.
    public var severityRank: Int
    /// "9.1", vuoto se il feed non lo dà.
    public var score: String
    public var package: String
    public var ecosystem: String
    public var title: String
    /// "27/11"
    public var published: String
    /// Solo http e https: il feed è esterno, `file:` o altri schemi non si aprono.
    public var url: URL?
    public var tone: Tone
}

public enum VulnFilter: String, Equatable, Sendable, CaseIterable, Identifiable {
    case all, severe
    public var id: String { rawValue }
    public var title: String { self == .all ? "Tutte" : "Alte e critiche" }
}

public extension Tone {
    /// Gravità di una CVE: alta/critica rischio, media/bassa da fare, sconosciuta ardesia.
    static func severity(_ s: String) -> Tone {
        switch s.uppercased() {
        case "CRITICAL", "HIGH": .risk
        case "MEDIUM", "MODERATE", "LOW": .action
        default: .info
        }
    }
}

public extension PanelModel {
    var brewDetailRows: [BrewDetailRow] {
        brewItems.map {
            BrewDetailRow(name: $0.name, installed: $0.installed ?? "?", available: $0.current ?? "?",
                          kind: $0.kind == "cask" ? "Cask" : "Formula")
        }
    }

    /// Righe CVE filtrate, di default dalle più gravi.
    func vulnDetailRows(filter: VulnFilter) -> [VulnDetailRow] {
        brewVulnItems
            .filter { filter == .all || Self.severeLevels.contains($0.severity.uppercased()) }
            .map { v in
                let (label, rank) = Self.severityLabel(v.severity)
                return VulnDetailRow(formula: v.formula, cve: v.id, severity: label, severityRank: rank,
                                     fix: v.fixAvailable ? "disponibile" : "nessuna", tone: Tone.severity(v.severity))
            }
            .sorted { ($0.severityRank, $1.formula, $1.cve) > ($1.severityRank, $0.formula, $0.cve) }
    }

    /// Advisory recenti, dalla più recente; `search` filtra (senza maiuscole) su pacchetto, id e titolo.
    func advisoryDetailRows(search: String, alerts: Bool = false) -> [AdvisoryDetailRow] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return advisoryItems
            .filter { ($0.severity.uppercased() == "ALERT") == alerts }
            .filter { q.isEmpty || [$0.package, $0.id, $0.title].contains { $0.lowercased().contains(q) } }
            .sorted { $0.published > $1.published }
            .map { a in
                let (label, rank) = a.severity.uppercased() == "ALERT" ? ("Alert CSIRT", 5) : Self.severityLabel(a.severity)
                return AdvisoryDetailRow(
                    id: "\(a.id) \(a.package)", severity: label, severityRank: rank,
                    score: a.score.map { String(format: "%.1f", $0) } ?? "",
                    package: a.package, ecosystem: a.ecosystem, title: a.title,
                    published: Fmt.day(String(a.published.prefix(10))), url: URL(string: a.url).flatMap { ["http", "https"].contains($0.scheme?.lowercased() ?? "") ? $0 : nil },
                    tone: a.severity.uppercased() == "ALERT" ? .risk : Tone.severity(a.severity))
            }
    }

    /// Riga del pannello: numero di advisory gravi (critiche e alte, mai gli alert CSIRT) e la frase del check.
    var advisoryReadout: Readout {
        if let e = advisoryError { return Readout(value: nil, tone: .info, subtitle: e) }
        let severe = advisoryItems.filter { Self.severeLevels.contains($0.severity.uppercased()) }.count
        return Readout(value: "\(severe)", tone: advisoriesTone, subtitle: advisorySummary)
    }

    /// Alert CSIRT Italia nella finestra, dal più recente.
    var certAlerts: [AdvisoryItem] {
        advisoryItems.filter { $0.severity.uppercased() == "ALERT" }.sorted { $0.published > $1.published }
    }

    /// Riga a parte per gli alert CSIRT: numero e titolo dell'ultimo. Nessuna riga se non ce ne sono.
    var certReadout: Readout? {
        guard advisoryState == .shown, advisoryError == nil, let last = certAlerts.first else { return nil }
        let n = certAlerts.count
        return Readout(value: "\(n)", tone: .action, subtitle: "Ultimo: \(last.title)")
    }

    private var advisoriesTone: Tone {
        guard advisoryState == .shown, advisoryError == nil else { return .info }
        if advisoryItems.contains(where: { Self.severeLevels.contains($0.severity.uppercased()) }) { return .risk }
        let packages = advisoryItems.filter { $0.severity.uppercased() != "ALERT" }
        return packages.isEmpty ? .ok : .action
    }

    static func severityLabel(_ s: String) -> (String, Int) {
        switch s.uppercased() {
        case "CRITICAL": ("Critica", 4)
        case "HIGH": ("Alta", 3)
        case "MEDIUM", "MODERATE": ("Media", 2)
        case "LOW": ("Bassa", 1)
        default: ("Sconosciuta", 0)
        }
    }

    var auditDetailRows: [AuditDetailRow] {
        let tag = { (tool: String, items: [AuditItem]) in
            items.map { i in
                AuditDetailRow(repo: URL(fileURLWithPath: i.repo).lastPathComponent, path: i.repo, tool: tool,
                               critical: i.critical, high: i.high, moderate: i.moderate, low: i.low, error: i.error,
                               packages: i.packages.sorted { ($0.severityRank, $1.name) > ($1.severityRank, $0.name) })
            }
        }
        return tag("npm", npmItems) + tag("composer", composerItems)
    }

    /// L'area Audit repo ha senso solo se npm o composer sono configurati.
    var showsAudit: Bool { vulnRows.contains { $0.id != "brew" } }

    /// Pallino di stato per un'area della barra laterale. Le aree con un modulo (`Feature`)
    /// prendono il tono dal modulo: qui restano ardesia.
    func tone(of area: Area) -> Tone {
        switch area {
        case .homebrew: brewReadout.tone
        case .vulns: vulnRows.contains { $0.id == "brew" } ? brewOnlyVulnTone : .info
        case .audit:
            auditDetailRows.contains { $0.tone == .risk } ? .risk
                : (auditDetailRows.contains { $0.tone == .action } ? .action : (showsAudit ? .ok : .info))
        case .advisories: advisoriesTone
        case .tokens: tokensTone
        default: .info
        }
    }

    private var brewOnlyVulnTone: Tone {
        if brewVulnError != nil { return .info }
        if !severeFormulae.isEmpty { return .risk }
        return brewVulnItems.isEmpty ? .ok : .action
    }
}

/// Scheda della finestra Advisory: pacchetti (CVE) oppure alert CSIRT Italia.
public enum AdvisoryTab: String, CaseIterable, Sendable {
    case packages, alerts
}
