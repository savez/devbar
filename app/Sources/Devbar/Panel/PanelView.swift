import SwiftUI
import AppKit
import Charts
import DevbarCore

struct PanelView: View {
    let store: StatusStore
    let actions: PanelActions
    /// Solo per le istantanee: niente `.task` che rilancia i controlli.
    var loadsOnAppear = true
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let model = PanelModel(all: AllChecks(rows: store.results, raw: store.raw), detect: actions.detect)
        let open = DetailsOpener(actions: actions, openWindow: openWindow)
        VStack(alignment: .leading, spacing: 0) {
            if store.results.isEmpty {
                if store.isRefreshing {
                    RefreshingBadge(large: true).padding(.vertical, 10)
                } else {
                    Text("Nessun dato")
                        .font(Typo.title).foregroundStyle(.secondary)
                        .padding(.vertical, 10)
                }
            } else {
                rows(model, open: open)
            }
            Divider()
            FooterBar(store: store, actions: actions)
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .frame(width: 380)
        .task {
            guard loadsOnAppear else { return }
            await actions.loadDetect()
            await store.panelOpened()
        }
        .modifier(ConfirmationHost(actions: actions, origin: .panel))
    }

    /// Righe nell'ordine del pannello; la linea di separazione va tra una riga e la successiva,
    /// mai sopra la prima.
    @ViewBuilder private func rows(_ model: PanelModel, open: DetailsOpener) -> some View {
        let shown = [model.brewState == .shown, model.showsVulns || model.advisoryState == .shown, actions.colima.readout != nil,
                     actions.kiri.readout != nil, model.showsTokenSection, model.showsLimits, model.caveman != nil]
        let line = { (i: Int) in shown[..<i].contains(true) }
        if shown[0] {
            BrewRow(model: model, actions: actions, open: open)
        }
        if shown[1] {
            if line(1) { Divider() }
            if model.showsVulns { VulnsRow(model: model, open: open) }
            if model.advisoryState == .shown {
                if model.showsVulns { Divider() }
                AdvisoriesRow(model: model, open: open)
                if model.certReadout != nil {
                    Divider()
                    CertAlertsRow(model: model, open: open)
                }
            }
        }
        if shown[2] {
            if line(2) { Divider() }
            ColimaRow(feature: actions.colima, open: open)
        }
        if shown[3] {
            if line(3) { Divider() }
            KiriRow(feature: actions.kiri, open: open)
        }
        if shown[4] {
            if line(4) { Divider() }
            TokensRow(model: model, actions: actions, open: open)
        }
        if shown[5] {
            if line(5) { Divider() }
            LimitsRow(model: model, actions: actions)
        }
        if shown[6], let cv = model.caveman {
            if line(6) { Divider() }
            CavemanRow(panel: cv)
        }
    }
}

// MARK: - Righe

struct BrewRow: View {
    let model: PanelModel
    let actions: PanelActions
    let open: DetailsOpener

    var body: some View {
        let r = model.brewReadout
        ReadoutRow(title: "Homebrew", subtitle: r.subtitle, readout: r.value, tone: r.tone,
                   busy: actions.isRunning("brew"), onDetails: { open(.homebrew) }, content: { EmptyView() }, accessory: {
            if model.brewUpgradeEnabled && !model.brewItems.isEmpty {
                Button("Aggiorna pacchetti") { Task { await actions.run(["run", "brew-upgrade"], refresh: false) } }
                    .controlSize(.small).disabled(actions.isRunning("brew"))
            }
        })
    }
}

struct VulnsRow: View {
    let model: PanelModel
    let open: DetailsOpener

    var body: some View {
        let r = model.vulnReadout
        ReadoutRow(title: "Vulnerabilità", subtitle: r.subtitle, note: r.note, readout: r.value, tone: r.tone,
                   onDetails: { open(model.vulnRows.contains { $0.id == "brew" } ? .vulns : .audit) },
                   content: { EmptyView() }, accessory: { EmptyView() })
    }
}

struct AdvisoriesRow: View {
    let model: PanelModel
    let open: DetailsOpener

    var body: some View {
        let r = model.advisoryReadout
        ReadoutRow(title: "Advisory", subtitle: r.subtitle, readout: r.value, tone: r.tone,
                   onDetails: { open.advisories(.packages) }, content: { EmptyView() }, accessory: { EmptyView() })
    }
}

/// Alert CSIRT Italia: riga a parte, mai dentro il numero delle advisory.
struct CertAlertsRow: View {
    let model: PanelModel
    let open: DetailsOpener

    var body: some View {
        if let r = model.certReadout {
            ReadoutRow(title: "Alert CSIRT", subtitle: r.subtitle, readout: r.value, tone: r.tone,
                       onDetails: { open.advisories(.alerts) }, content: { EmptyView() }, accessory: { EmptyView() })
        }
    }
}

/// Una riga per strumento: colore, nome, numero (o stato) e una frase su cosa misura.
/// Il grafico a barre sta nella riga di RTK, perché è di RTK.
struct TokensRow: View {
    @Environment(\.openWindow) private var openWindow
    let model: PanelModel
    let actions: PanelActions
    let open: DetailsOpener

    var body: some View {
        let r = model.tokensReadout
        ReadoutRow(title: "Token risparmiati", subtitle: r.subtitle, readout: r.value, tone: r.tone,
                   busy: actions.isRunning("tokens"), onDetails: { open(.tokens) }) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(model.tokenRows) { row in TokenToolLine(row: row) }
                if model.tokenEconomizerInstalled {
                    HStack(spacing: 8) {
                        Text("Rimuovi TokenEconomizer").font(Typo.note).foregroundStyle(.orange).fixedSize()
                            .padding(.horizontal, 7).padding(.vertical, 1)
                            .overlay(Capsule().stroke(Color.orange, lineWidth: 1))
                        Text("Non dà vantaggi misurabili: si può togliere da AI setup.")
                            .font(Typo.note).foregroundStyle(.secondary).lineLimit(2)
                        Spacer(minLength: 4)
                        Button("AI setup") { openWindow(id: WindowID.aiSetup) }.controlSize(.small)
                    }
                }
                let inits = initTools
                if !inits.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(inits, id: \.tool) { t in
                            Button("Init \(t.title)") {
                                Task { await actions.request(.init(title: "Installa \(t.title)",
                                                                   args: ["run", "tool-install", t.tool])) }
                            }.controlSize(.small).disabled(actions.isRunning("tokens"))
                        }
                    }
                }
            }
        }
    }

    private var initTools: [(title: String, tool: String)] {
        var out: [(String, String)] = []
        if model.rtkState == .initOnly { out.append(("RTK", "rtk")) }
        if model.tokensaveState == .initOnly { out.append(("tokensave", "tokensave")) }
        return out
    }
}

struct TokenToolLine: View {
    let row: TokenToolRow

    /// Un colore fisso per strumento, lo stesso in riga e nelle barre.
    static func color(for id: String) -> Color {
        switch id {
        case "rtk": return .blue
        case "tokensave": return .purple
        default: return .orange
        }
    }

    var body: some View {
        let color = Self.color(for: row.id)
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 10, height: 10)
                Text(row.title).font(Typo.title)
                if !row.daily.isEmpty {
                    MiniBars(daily: row.daily, color: color).frame(width: 56, height: 16)
                }
                Spacer(minLength: 8)
                if let v = row.value {
                    Text(v).font(Typo.title.monospacedDigit())
                } else if let active = row.active {
                    Text(active ? "attivo" : "non attivo").font(Typo.note)
                        .foregroundStyle(active ? Tone.ok.color : .secondary)
                        .fixedSize()
                        .padding(.horizontal, 7).padding(.vertical, 1)
                        .overlay(Capsule().stroke(active ? Tone.ok.color : Color.secondary.opacity(0.5), lineWidth: 1))
                }
            }
            Text(row.detail).font(Typo.note).foregroundStyle(.secondary)
                .lineLimit(2).padding(.leading, 18)
        }
    }
}

/// Limiti di consumo di Claude: non sono risparmi, hanno una sezione loro.
struct LimitsRow: View {
    let model: PanelModel
    let actions: PanelActions

    var body: some View {
        ReadoutRow(title: "Limiti di Claude", busy: actions.isRunning("tokens")) {
            VStack(alignment: .leading, spacing: 5) {
                if !model.usageMeters.isEmpty {
                    UsageMeters(meters: model.usageMeters)
                }
                if let n = model.usageNote { Text(n).font(Typo.note).foregroundStyle(.secondary) }
                if model.usageState == .initOnly {
                    Button("Init claude-usage") {
                        Task { await actions.request(.init(title: "Installa claude-usage",
                                                           args: ["run", "tool-install", "claude-usage"])) }
                    }.controlSize(.small).disabled(actions.isRunning("tokens"))
                }
            }
        }
    }
}

/// caveman: stato e modalità di default, sola lettura. Si cambia da AI setup (Impostazioni).
struct CavemanRow: View {
    let panel: CavemanPanel

    var body: some View {
        ReadoutRow(title: "caveman", subtitle: CavemanPanel.note, content: {
            HStack(spacing: 8) {
                Circle().fill(panel.tone.color).frame(width: 8, height: 8)
                Text(panel.statusText).font(Typo.note).foregroundStyle(.secondary).fixedSize()
                Spacer(minLength: 8)
                Text(panel.mode.label).font(Typo.note).foregroundStyle(.secondary)
            }
        })
    }
}

/// Barre minime degli ultimi giorni RTK (Swift Charts, senza assi).
struct MiniBars: View {
    let daily: [DailySaving]
    var color: Color = Tone.info.color
    var body: some View {
        Chart(daily, id: \.date) { d in
            BarMark(x: .value("Giorno", d.date), y: .value("Token risparmiati", d.saved))
                .foregroundStyle(color)
                .cornerRadius(1)
        }
        .chartXAxis(.hidden).chartYAxis(.hidden)
        .help("RTK, ultimi \(daily.count) giorni")
    }
}
