import SwiftUI
import DevbarCore

/// Area "Progetto" di AI setup: si sceglie un repo, si vede cosa non è a posto per il risparmio
/// token (RTK, caveman, tokensave, TokenEconomizer, AGENTS.md e CLAUDE.md) e "Correggi" lo scrive,
/// dopo la conferma con l'elenco dei file.
struct ProjectSection: View {
    let model: ProjectInitModel

    var body: some View {
        Section("Progetto") {
            HStack {
                Menu(model.selected.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "Scegli un repo") {
                    ForEach(model.repos, id: \.path) { r in
                        Button(r.name) { Task { await model.select(r.path) } }
                    }
                }
                Button("Scegli cartella…") {
                    if let p = FolderPicker.choose(multiple: false, prompt: "Scegli").first {
                        Task { await model.select(p) }
                    }
                }
            }
            if let s = model.selected { Text(s).font(.caption).foregroundStyle(.secondary) }
            if model.loading { Text("Controllo…").foregroundStyle(.secondary) }
            if let e = model.error { Text(e).foregroundStyle(.red) }
            ForEach(model.rows) { row in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Image(systemName: row.ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                            .foregroundStyle(row.ok ? .green : .orange)
                        Text(Self.title(row.tool)).bold()
                        if !row.ok { Text("da correggere").font(.caption).foregroundStyle(.orange) }
                    }
                    Text(row.detail).font(.callout).foregroundStyle(.secondary).padding(.leading, 22)
                    ForEach(row.willWrite, id: \.self) { w in
                        Text(w).font(.caption.monospaced()).foregroundStyle(.secondary).padding(.leading, 22)
                    }
                }
            }
            // azione lunga in background (fino a 600 s): poi lo stato si ricarica
            if model.confirmation.busy { Text("in corso…").font(.caption).foregroundStyle(.secondary) }
            if let e = model.confirmation.error { Text(e).font(.caption).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("Correggi") { Task { await model.requestApply() } }.disabled(!model.canApply)
            }
        }
    }

    static func title(_ tool: String) -> String {
        switch tool {
        case "rtk": "RTK"
        case "tokeneconomizer": "TokenEconomizer"
        case "agents": "AGENTS.md e CLAUDE.md"
        default: tool
        }
    }
}
