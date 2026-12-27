import SwiftUI
import DevbarCore

/// Nuova release di devbar: resta nel pannello anche se le notifiche sono disattivate.
struct UpdateRow: View {
    let release: DevbarRelease
    let model: UpdatesModel
    @Environment(\.openURL) private var openURL

    var body: some View {
        ReadoutRow(title: "devbar \(release.latest)", subtitle: "hai la \(release.installed)", note: model.error,
                   busy: model.updating, content: { EmptyView() }, accessory: {
            HStack(spacing: 6) {
                Button("Changelog") { openURL(AppInfo.releaseURL(release.latest)) }.controlSize(.small)
                Button("Aggiorna") { Task { await model.update() } }.controlSize(.small).disabled(model.updating)
            }
            .fixedSize()
        })
        .help(model.error ?? "")
    }
}
