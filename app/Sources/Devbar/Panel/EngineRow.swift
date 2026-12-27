import SwiftUI
import DevbarCore

/// Motore di inferenza installato: stato, Avvia/Ferma e, se attivo, il link alla sua dashboard.
struct EngineRow: View {
    let engine: InferenceEngine
    let model: EnginesModel
    let update: StrataRelease?
    @Environment(\.openURL) private var openURL

    private var color: Color {
        switch engine.state {
        case .ready: Tone.ok.color
        case .starting: Tone.action.color
        case .stopped: Tone.info.color
        }
    }

    var body: some View {
        let error = model.toggleErrors[engine.id]
        ReadoutRow(title: engine.name, subtitle: engine.detail ?? "motore di inferenza",
                   note: error ?? (engine.id == "strata" ? update?.note : nil),
                   busy: model.toggling == engine.id, content: { EmptyView() }, accessory: {
            HStack(spacing: 6) {
                if model.toggling != engine.id || engine.state == .starting {
                    CapsuleBadge(text: engine.stateLabel, color: color)
                }
                if let url = engine.dashboardURL {
                    Button("Dashboard") { openURL(url) }.controlSize(.small)
                }
                Button(engine.toggleTitle) { Task { await model.toggle(engine) } }
                    .controlSize(.small).disabled(model.busy)
            }
            .fixedSize()
        })
        .help(error ?? "")
    }
}
