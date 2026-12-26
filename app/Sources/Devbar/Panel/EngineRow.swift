import SwiftUI
import DevbarCore

/// Motore di inferenza in avvio o attivo, con il link alla sua dashboard.
struct EngineRow: View {
    let engine: InferenceEngine
    @Environment(\.openURL) private var openURL

    var body: some View {
        ReadoutRow(title: engine.name, subtitle: engine.detail ?? "motore di inferenza", content: { EmptyView() }, accessory: {
            HStack(spacing: 6) {
                CapsuleBadge(text: engine.stateLabel, color: (engine.state == .ready ? Tone.ok : Tone.action).color)
                if let url = engine.dashboardURL {
                    Button("Dashboard") { openURL(url) }.controlSize(.small)
                }
            }
        })
    }
}
