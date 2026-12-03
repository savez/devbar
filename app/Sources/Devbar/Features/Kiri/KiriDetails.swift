import SwiftUI
import DevbarCore

/// Area Kiri dei Dettagli: motore e container attivi (Log, Ferma).
struct KiriDetails: View {
    let feature: KiriFeature

    var body: some View {
        let p = feature.panel
        let busy = feature.busy
        switch p.kind {
        case .hidden, .initOnly:
            EmptyArea(title: "kiri", message: "Kiri non è installato.")
        case .shown:
            VStack(alignment: .leading, spacing: 0) {
                section("Motore")
                Text(p.summary + (p.engine.map { $0.version.isEmpty ? "" : " · Kiri \($0.version)" } ?? ""))
                    .font(Typo.note).foregroundStyle(.secondary)
                    .padding(.horizontal, 12).padding(.bottom, 8)
                section("Container")
                if p.containerRows.isEmpty {
                    Text(emptyMessage(p)).font(Typo.note).foregroundStyle(.secondary)
                        .padding(.horizontal, 12).padding(.bottom, 12)
                    Spacer()
                } else {
                    Table(p.containerRows) {
                        TableColumn("Nome", value: \.name)
                        TableColumn("CPU", value: \.cpu).width(70)
                        TableColumn("Memoria", value: \.mem).width(90)
                        TableColumn("") { c in
                            HStack(spacing: 10) {
                                Button("Log") { Task { await feature.openLogs(c.id) } }
                                Button("Ferma") { Task { await feature.stopContainer(c.id) } }
                                    .disabled(busy)
                            }
                            .buttonStyle(.link)
                        }
                        .width(90)
                    }
                }
            }
            .toolbar {
                ToolbarItem { Button("Apri Kiri") { Task { await feature.openApp() } }.disabled(busy) }
                if busy { ToolbarItem { Text("in corso…").font(Typo.note).foregroundStyle(.secondary) } }
            }
        }
    }

    /// In pausa i container non si elencano (un comando docker sveglierebbe la VM).
    private func emptyMessage(_ p: KiriPanel) -> String {
        guard p.running else { return "kiri è spento." }
        return p.engine?.state == "asleep" ? "Kiri è in pausa: nessun container attivo." : "Nessun container attivo."
    }

    private func section(_ t: String) -> some View {
        Text(t).font(Typo.title)
            .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 6)
    }
}
