import SwiftUI
import DevbarCore

/// Motore di inferenza in avvio o attivo, con il link alla sua dashboard; Strata anche se da aggiornare.
struct EngineRow: View {
    let engine: InferenceEngine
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
        ReadoutRow(title: engine.name, subtitle: engine.detail ?? "motore di inferenza",
                   note: engine.id == "strata" ? update?.note : nil, content: { EmptyView() }, accessory: {
            HStack(spacing: 6) {
                CapsuleBadge(text: engine.stateLabel, color: color)
                if let url = engine.dashboardURL {
                    Button("Dashboard") { openURL(url) }.controlSize(.small)
                }
            }
        })
    }
}
