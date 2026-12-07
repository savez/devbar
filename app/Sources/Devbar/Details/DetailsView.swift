import SwiftUI
import AppKit
import Charts
import DevbarCore

/// Finestra "devbar — Dettagli": barra laterale con le aree, tabelle native a destra.
struct DetailsView: View {
    let store: StatusStore
    let actions: PanelActions

    var body: some View {
        let model = PanelModel(all: AllChecks(rows: store.results, raw: store.raw), detect: actions.detect)
        NavigationSplitView {
            List(Area.detailsAreas, selection: Bindable(actions).detailsArea) { a in
                HStack(spacing: 8) {
                    Circle().fill(tone(of: a, model).color).frame(width: 7, height: 7)
                    Text(a.title)
                }
                .tag(a)
            }
            .navigationSplitViewColumnWidth(min: 150, ideal: 170, max: 220)
        } detail: {
            Group {
                switch actions.detailsArea ?? .homebrew {
                case .homebrew: BrewDetails(model: model, actions: actions)
                case .vulns: VulnDetails(model: model, actions: actions)
                case .advisories: AdvisoriesDetails(model: model, actions: actions)
                case .audit: AuditDetails(model: model, actions: actions)
                case .colima: ColimaDetails(feature: actions.colima)
                case .kiri: KiriDetails(feature: actions.kiri)
                case .tokens, .aiSetup: TokenDetails(model: model, actions: actions)
                }
            }
            .navigationTitle((actions.detailsArea ?? .homebrew).title)
        }
        .frame(minWidth: 640, minHeight: 400)
        .modifier(ConfirmationHost(actions: actions, origin: .details))
    }

    /// Le aree di un modulo (`Feature`) prendono il tono dal modulo che le possiede;
    /// le altre da `PanelModel`.
    private func tone(of area: Area, _ model: PanelModel) -> Tone {
        actions.features.first { $0.areas.contains(area) }?.tone(of: area) ?? model.tone(of: area)
    }
}

/// Area senza dati: strumento assente o check non configurato.
struct EmptyArea: View {
    let title: String
    let message: String
    var body: some View {
        ContentUnavailableView(title, systemImage: "circle.dashed", description: Text(message))
    }
}

/// Nota a piè di tabella, 11 pt.
struct Footnote: View {
    let text: String
    var body: some View {
        Text(text).font(Typo.note).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, 6)
    }
}

// MARK: - Homebrew

struct BrewDetails: View {
    let model: PanelModel
    let actions: PanelActions

    var body: some View {
        let busy = actions.isRunning("brew")
        Group {
            if model.brewState != .shown {
                EmptyArea(title: "Homebrew", message: "Homebrew non è configurato.")
            } else if model.brewItems.isEmpty {
                EmptyArea(title: "Tutto aggiornato", message: model.brewError ?? "Nessun pacchetto da aggiornare.")
            } else {
                Table(model.brewDetailRows.sorted(using: actions.brewSort), sortOrder: Bindable(actions).brewSort) {
                    TableColumn("Pacchetto", value: \.name).width(min: 100, ideal: 150)
                    TableColumn("Installata", value: \.installed) { Text($0.installed).foregroundStyle(.secondary) }
                        .width(min: 60, ideal: 85)
                    TableColumn("Disponibile", value: \.available).width(min: 60, ideal: 85)
                    TableColumn("Tipo", value: \.kind) { Text($0.kind).foregroundStyle(.secondary) }
                        .width(56)
                    TableColumn("") { row in
                        HStack(spacing: 10) {
                            Button("Aggiorna") { Task { await actions.run(["run", "brew-upgrade", row.name], refresh: false) } }
                            Button("Escludi") { Task { await actions.run(["run", "brew-exclude", row.name]) } }
                        }
                        .buttonStyle(.link).disabled(busy)
                    }
                    .width(min: 118, ideal: 118)
                }
            }
        }
        .toolbar {
            ToolbarItemGroup {
                if busy { Text("in corso…").font(Typo.note).foregroundStyle(.secondary) }
                Button("Aggiorna tutto") { Task { await actions.run(["run", "brew-upgrade"], refresh: false) } }
                    .disabled(busy || !model.brewUpgradeEnabled)
                Button(model.corkButtonTitle) {
                    if model.corkInstalled {
                        Task { await actions.run(["run", "cork-open"], refresh: false) }
                    } else {
                        Task { await actions.request(.init(title: "Installa Cork", args: ["run", "cork-install"]), from: .details) }
                    }
                }
                .disabled(busy)
            }
        }
    }
}

// MARK: - Vulnerabilità

struct VulnDetails: View {
    let model: PanelModel
    let actions: PanelActions

    var body: some View {
        if !model.vulnRows.contains(where: { $0.id == "brew" }) {
            EmptyArea(title: "Vulnerabilità", message: "Il controllo delle formule Homebrew non è configurato.")
        } else {
            VStack(spacing: 0) {
                HStack {
                    Picker("Mostra", selection: Bindable(actions).vulnFilter) {
                        ForEach(VulnFilter.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                    Spacer()
                    if let e = model.brewVulnError { Text(e).font(Typo.note).foregroundStyle(.secondary) }
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                let rows = model.vulnDetailRows(filter: actions.vulnFilter)
                Table(actions.vulnSort.isEmpty ? rows : rows.sorted(using: actions.vulnSort),
                      sortOrder: Bindable(actions).vulnSort) {
                    TableColumn("Formula", value: \.formula).width(min: 90, ideal: 130)
                    TableColumn("ID", value: \.cve) { Text($0.cve).font(.body.monospaced()) }.width(min: 120, ideal: 150)
                    TableColumn("Gravità", value: \.severityRank) { r in
                        HStack(spacing: 6) {
                            Circle().fill(r.tone.color).frame(width: 7, height: 7)
                            Text(r.severity).foregroundStyle(r.tone == .info ? .secondary : .primary)
                        }
                    }
                    .width(110)
                    TableColumn("Correzione", value: \.fix) { Text($0.fix).foregroundStyle(.secondary) }
                        .width(90)
                }
                Divider()
                Footnote(text: "Solo formule Homebrew: i cask non sono coperti.")
            }
        }
    }
}

// MARK: - Advisory

struct AdvisoriesDetails: View {
    let model: PanelModel
    let actions: PanelActions
    private static let site = URL(string: "https://smzstudio.it/advisories/")!

    var body: some View {
        if model.advisoryState != .shown || (model.advisoryItems.isEmpty && actions.advisorySearch.isEmpty) {
            EmptyArea(title: "Advisory", message: model.advisoryError ?? "Nessuna advisory recente.")
        } else {
            let alerts = actions.advisoryTab == .alerts
            VStack(spacing: 0) {
                HStack {
                    Picker("", selection: Bindable(actions).advisoryTab) {
                        Text("Pacchetti (CVE)").tag(AdvisoryTab.packages)
                        Text("Alert CSIRT").tag(AdvisoryTab.alerts)
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 260)
                    TextField(alerts ? "Cerca per titolo" : "Cerca per pacchetto, CVE o titolo", text: Bindable(actions).advisorySearch)
                        .textFieldStyle(.roundedBorder).frame(maxWidth: 280)
                    Spacer()
                    if let e = model.advisoryError { Text(e).font(Typo.note).foregroundStyle(.secondary) }
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                let rows = model.advisoryDetailRows(search: actions.advisorySearch, alerts: alerts)
                Table(actions.advisorySort.isEmpty ? rows : rows.sorted(using: actions.advisorySort),
                      sortOrder: Bindable(actions).advisorySort) {
                    TableColumn("Gravità", value: \.severityRank) { r in
                        HStack(spacing: 6) {
                            Circle().fill(r.tone.color).frame(width: 7, height: 7)
                            Text(r.severity).foregroundStyle(r.tone == .info ? .secondary : .primary)
                        }
                    }
                    .width(110)
                    TableColumn("Punteggio", value: \.score) { Text($0.score).foregroundStyle(.secondary) }.width(70)
                    TableColumn("Pacchetto", value: \.package) { Text($0.package) }.width(min: 110, ideal: 170)
                    TableColumn("Ecosistema", value: \.ecosystem) { Text($0.ecosystem).foregroundStyle(.secondary) }.width(min: 80, ideal: 100)
                    TableColumn("Titolo", value: \.title) { r in
                        if let url = r.url {
                            Button(r.title) { NSWorkspace.shared.open(url) }.buttonStyle(.link)
                        } else {
                            Text(r.title)
                        }
                    }
                    .width(min: 200, ideal: 340)
                    TableColumn("Data", value: \.published) { Text($0.published).foregroundStyle(.secondary) }.width(60)
                }
                Divider()
                VStack(alignment: .leading, spacing: 2) {
                    Footnote(text: alerts
                        ? "Alert di CSIRT Italia (Agenzia per la Cybersicurezza Nazionale): avvisi su prodotti e servizi, spesso senza CVE né punteggio. Non entrano nel numero delle advisory."
                        : "Advisory di pacchetti (GitHub Advisory DB e simili), con CVE e punteggio. Il numero nel pannello conta solo le critiche e le alte della finestra scelta.")
                    Footnote(text: "Dati da smzstudio.it, aggiornati ogni 6 ore. Un clic sul titolo apre la fonte.")
                    Button("Elenco completo su smzstudio.it/advisories") { NSWorkspace.shared.open(Self.site) }
                        .buttonStyle(.link).font(Typo.note)
                        .padding(.horizontal, 12).padding(.bottom, 6)
                }
            }
        }
    }
}

// MARK: - Audit repo

struct AuditDetails: View {
    let model: PanelModel
    let actions: PanelActions

    var body: some View {
        if !model.showsAudit {
            EmptyArea(title: "Audit repo", message: "Configura le cartelle dei repo nelle impostazioni (serve npm o composer).")
        } else if model.auditDetailRows.isEmpty {
            EmptyArea(title: "Nessun repo", message: "Nessun repo npm o composer trovato nelle cartelle configurate.")
        } else {
            let rows = model.auditDetailRows
            VStack(spacing: 0) {
            Table(actions.auditSort.isEmpty ? rows : rows.sorted(using: actions.auditSort),
                  selection: Bindable(actions).auditSelection,
                  sortOrder: Bindable(actions).auditSort) {
                TableColumn("Repo", value: \.repo) { r in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(r.repo)
                        if let e = r.error { Text(e).font(Typo.note).foregroundStyle(.secondary) }
                    }
                }
                .width(min: 90, ideal: 140)
                TableColumn("Tool", value: \.tool) { Text($0.tool).foregroundStyle(.secondary) }.width(70)
                TableColumn("Critiche", value: \.critical) { count($0.critical, .risk) }.width(60)
                TableColumn("Alte", value: \.high) { count($0.high, .risk) }.width(50)
                TableColumn("Moderate", value: \.moderate) { count($0.moderate, .action) }.width(66)
                TableColumn("Basse", value: \.low) { count($0.low, .action) }.width(50)
                TableColumn("") { r in
                    Button { Task { await actions.openRepo(r.path) } } label: { Image(systemName: "terminal") }
                        .buttonStyle(.borderless)
                        .help("Apri nel terminale")
                }
                .width(28)
            }
            .contextMenu(forSelectionType: AuditDetailRow.ID.self) { ids in
                if let id = ids.first, let r = rows.first(where: { $0.id == id }) {
                    Button("Apri nel terminale") { Task { await actions.openRepo(r.path) } }
                }
            }
            if let id = actions.auditSelection, let r = rows.first(where: { $0.id == id }) {
                Divider()
                AuditPackages(row: r)
                    .frame(height: 190)
            }
            }
        }
    }

    private func count(_ n: Int, _ tone: Tone) -> some View {
        Text("\(n)").monospacedDigit()
            .foregroundStyle(n > 0 ? tone.color : Color.secondary)
    }
}

/// Dettaglio dei pacchetti vulnerabili del repo selezionato, con la correzione suggerita dall'audit.
struct AuditPackages: View {
    let row: AuditDetailRow

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if row.packages.isEmpty {
                Text(row.error ?? "Nessun dettaglio: si aggiorna al prossimo audit (⌘R o attendi la scadenza della cache).")
                    .foregroundStyle(.secondary)
                    .padding(10)
                Spacer(minLength: 0)
            } else {
                if let hint = row.fixHint {
                    HStack(spacing: 6) {
                        Text("Suggerito:").foregroundStyle(.secondary)
                        Text(hint).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                    }
                    .padding(.horizontal, 10).padding(.top, 8)
                }
                Table(row.packages) {
                    TableColumn("Pacchetto") { p in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(p.name)
                            if !p.direct { Text("indiretta").font(Typo.note).foregroundStyle(.secondary) }
                        }
                    }
                    .width(min: 90, ideal: 130)
                    TableColumn("Gravità") { p in
                        Text(Self.label(p.severity)).foregroundStyle(Self.tone(p.severity).color)
                    }
                    .width(70)
                    TableColumn("Problema") { p in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(p.title.isEmpty ? "—" : p.title)
                            if !p.range.isEmpty { Text(p.range).font(Typo.note).foregroundStyle(.secondary) }
                        }
                    }
                    .width(min: 120, ideal: 200)
                    TableColumn("Correzione") { p in
                        Text(p.fix).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                    }
                    .width(min: 120, ideal: 190)
                }
            }
        }
    }

    private static func label(_ s: String) -> String {
        ["critical": "Critica", "high": "Alta", "moderate": "Media", "low": "Bassa"][s] ?? "Sconosciuta"
    }

    private static func tone(_ s: String) -> Tone {
        switch s {
        case "critical", "high": .risk
        case "moderate", "low": .action
        default: .info
        }
    }
}

// MARK: - Token

struct TokenDetails: View {
    let model: PanelModel
    let actions: PanelActions

    var body: some View {
        Form {
            Section("RTK") {
                switch model.rtkState {
                case .shown:
                    if !model.rtkAllDaily.isEmpty {
                        Chart(model.rtkAllDaily, id: \.date) { d in
                            BarMark(x: .value("Giorno", Fmt.day(d.date)), y: .value("Token risparmiati", d.saved))
                                .foregroundStyle(Tone.info.color)
                                .cornerRadius(2)
                        }
                        .chartYAxis { AxisMarks { v in
                            AxisGridLine()
                            AxisValueLabel { if let n = v.as(Int.self) { Text(Fmt.tokens(n)) } }
                        } }
                        .frame(height: 140)
                        .padding(.vertical, 4)
                    }
                    if let s = model.rtkSaved { LabeledContent("Token risparmiati", value: Fmt.tokens(s)) }
                    LabeledContent("Percentuale", value: model.rtkLine.replacingOccurrences(of: "RTK ", with: ""))
                    if let c = model.rtkCommands { LabeledContent("Comandi", value: "\(c)") }
                case .initOnly: Text("RTK non è installato.").foregroundStyle(.secondary)
                case .hidden: Text("Nessun dato.").foregroundStyle(.secondary)
                }
            }
            Section("tokensave") {
                if let t = model.tokensave {
                    LabeledContent("Token risparmiati", value: Fmt.tokens(t.saved))
                    LabeledContent("Chiamate", value: "\(t.calls)")
                    LabeledContent("Occasioni perse", value: "\(t.missedTurns)")
                    Button("Monitor live") { Task { await actions.run(["run", "tokensave-monitor"], refresh: false) } }
                } else {
                    Text(model.tokensaveState == .initOnly ? "tokensave non è installato." : "Nessun dato.")
                        .foregroundStyle(.secondary)
                }
            }
            if model.cavemanMode != nil || model.cavemanVersion != nil {
                Section("caveman") {
                    if let m = model.cavemanMode { LabeledContent("Modalità", value: m) }
                    if let v = model.cavemanVersion { LabeledContent("Versione", value: v) }
                }
            }
            Section("Consumo Claude") {
                if model.usageMeters.isEmpty {
                    Text(model.usageNote ?? (model.usageState == .initOnly ? "claude-usage non è installato." : "Nessun dato."))
                        .foregroundStyle(.secondary)
                } else {
                    UsageMeters(meters: model.usageMeters)
                    if let n = model.usageNote { Text(n).font(Typo.note).foregroundStyle(.secondary) }
                }
            }
        }
        .formStyle(.grouped)
    }
}
