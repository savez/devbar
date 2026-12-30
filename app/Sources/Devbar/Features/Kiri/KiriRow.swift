import SwiftUI
import DevbarCore

/// Riga Kiri del pannello: stato e risorse, Avvia/Ferma o Init.
struct KiriRow: View {
    let feature: KiriFeature
    let open: DetailsOpener

    var body: some View {
        let p = feature.panel
        let r = p.readout
        let busy = feature.busy
        switch p.kind {
        case .hidden, .initOnly: EmptyView()
        case .shown:
            ReadoutRow(title: "Kiri", subtitle: r.subtitle, note: r.note, readout: r.value, tone: r.tone, busy: busy,
                       onDetails: { open(.containers) }, content: { EmptyView() }, accessory: {
                HStack(spacing: 6) {
                    Button("Apri") { Task { await feature.openApp() } }.controlSize(.small).disabled(busy)
                    Button(p.toggleTitle) { Task { await feature.toggle() } }.controlSize(.small).disabled(busy)
                }
            })
        }
    }
}
