import SwiftUI
import DevbarCore

/// Motori di inferenza locali: installa, rimuovi il motore, rimuovi i modelli (sempre con piano).
struct EnginesSection: View {
    let model: EnginesModel
    let update: StrataRelease?

    var body: some View {
        Section("Motori di inferenza locali") {
            ForEach(model.engines) { EngineSetupRow(engine: $0, model: model, update: $0.id == "strata" ? update : nil) }
            if model.loadFailed { Text("stato non disponibile").foregroundStyle(.red) }
            if let e = model.confirmation.error { Text(e).font(.caption).foregroundStyle(.red) }
            Text("Installazione e rimozione si aprono nel terminale, dopo la conferma del piano. Rimuovere il motore non cancella i modelli; quelli nella cache di Hugging Face restano sempre.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .confirmationDialog(model.confirmation.title, isPresented: Bindable(model.confirmation).dialogShown,
                            titleVisibility: .visible) {
            Button("Conferma") { Task { await model.confirm() } }
            Button("Annulla", role: .cancel) { model.confirmation.cancel() }
        } message: {
            // Solo testo: i comandi non vengono eseguiti da qui.
            Text(model.confirmation.text)
        }
    }
}

private struct EngineSetupRow: View {
    let engine: InferenceEngine
    let model: EnginesModel
    let update: StrataRelease?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(engine.name)
                CapsuleBadge(text: engine.badge, color: Tone.info.color)
                Spacer()
                Text(engine.installed || engine.running ? engine.stateLabel : "non installato")
                    .font(.caption).foregroundStyle(.secondary)
                if !engine.installed {
                    Button("Installa") { Task { await model.requestInstall(engine) } }
                } else if engine.removable {
                    Button("Rimuovi motore") { Task { await model.requestRemove(engine) } }
                }
                if engine.hasModels {
                    Button("Rimuovi modelli") { Task { await model.requestRemoveModels(engine) } }
                        .disabled(engine.running)
                        .help(engine.running ? "Ferma il motore prima di rimuovere i modelli" : engine.models.paths.joined(separator: "\n"))
                }
            }
            .controlSize(.small)
            .disabled(model.confirmation.busy)
            Text(engine.advantages).font(.caption).foregroundStyle(.secondary)
            if let update { Text(update.note).font(.caption).foregroundStyle(.orange) }
            if engine.hasModels {
                Text("Modelli: \(Fmt.gb(engine.models.bytes))").font(.caption).foregroundStyle(.secondary)
            }
            if !engine.models.external.isEmpty {
                Text("Altre cartelle di modelli, non gestite da devbar: \(engine.models.external.joined(separator: ", "))")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
