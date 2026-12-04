import SwiftUI
import AppKit
import DevbarCore

/// Finestra "SkillSpector": scansiona una cartella, un file o un URL git e riassume il report.
/// Lo stato della scansione e dell'installazione vive nel modello `@Observable`, non in `@State` della vista
/// (la finestra è creata da DevbarApp, che possiede il modello).
struct SkillSpectorView: View {
    let model: SkillSpectorModel

    var body: some View {
        Form {
            if let s = model.status, s.needsInstall {
                installSection(s)
            } else if model.statusFailed {
                Section {
                    Text("Impossibile leggere lo stato di SkillSpector.").foregroundStyle(.red)
                    Button("Ricontrolla") { Task { await model.loadStatus() } }
                }
            } else if model.status == nil {
                Section { Text("controllo di SkillSpector…").font(.caption).foregroundStyle(.secondary) }
            } else {
                scanSection
                resultSection
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 520, minHeight: 360)
        .task { await model.loadStatus() }
        // L'installazione gira nel Terminale: tornando all'app o alla finestra lo stato si rilegge.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await model.loadStatus() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            Task { await model.loadStatus() }
        }
        .confirmationDialog(model.confirmation.title, isPresented: Bindable(model.confirmation).dialogShown,
                            titleVisibility: .visible) {
            Button("Conferma") { Task { await model.confirmInstall() } }
            Button("Annulla", role: .cancel) { model.confirmation.cancel() }
        } message: {
            // Solo testo: i comandi non vengono eseguiti da qui.
            Text(model.confirmation.text)
        }
    }

    private func installSection(_ s: SkillSpectorStatus) -> some View {
        Section {
            if s.installed {
                Text("Aggiornamento necessario: SkillSpector \(s.version ?? "?") è troppo vecchio.")
                Text("Serve la versione 2.13.9 o successiva per salvare i report. Prima di aggiornare vedi il piano.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text("SkillSpector non è installato.")
                Text("Serve per analizzare le skill prima di usarle. Prima di installare vedi il piano.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button(s.installed ? "Aggiorna…" : "Installa…") { Task { await model.requestInstall() } }
                    .disabled(model.confirmation.busy)
                Button("Ricontrolla") { Task { await model.loadStatus() } }
            }
            Text("L'installazione si apre nel Terminale: a lavoro finito premi Ricontrolla.")
                .font(.caption).foregroundStyle(.secondary)
            if model.confirmation.busy { Text("in corso…").font(.caption).foregroundStyle(.secondary) }
            if let e = model.confirmation.error { Text(e).font(.caption).foregroundStyle(.red) }
        }
    }

    private var scanSection: some View {
        Section("Scansione") {
            let m = Bindable(model)
            HStack {
                TextField("Cartella, file o URL git", text: m.input).textFieldStyle(.roundedBorder)
                Button("Cartella…") {
                    if let p = FolderPicker.choose(multiple: false, prompt: "Scegli").first { model.input = p }
                }
                Button("File…") {
                    if let p = FolderPicker.chooseFile(prompt: "Scegli") { model.input = p }
                }
            }
            Picker("Formato del report", selection: m.format) {
                ForEach(ReportFormat.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            HStack {
                Button("Scansiona") { Task { await model.scan() } }
                    .disabled(isScanning || model.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if isScanning { Text("scansione in corso…").font(.caption).foregroundStyle(.secondary) }
            }
        }
    }

    private var isScanning: Bool {
        if case .scanning = model.phase { return true }
        return false
    }

    @ViewBuilder private var resultSection: some View {
        switch model.phase {
        case .failed(let e):
            Section { Text(e).foregroundStyle(.red) }
        case .done(let s):
            Section("Risultato") {
                if let score = s.score { LabeledContent("Punteggio", value: "\(score)/100") }
                if let v = s.severity { LabeledContent("Severità", value: v) }
                if let v = s.recommendation { LabeledContent("Raccomandazione", value: v) }
                if let n = s.findings { LabeledContent("Finding", value: "\(n)") }
                Button("Mostra nel Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: s.report)])
                }
            }
        case .idle, .scanning:
            EmptyView()
        }
    }
}
