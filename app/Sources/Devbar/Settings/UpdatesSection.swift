import SwiftUI
import DevbarCore

struct UpdatesSection: View {
    let model: SettingsModel

    var body: some View {
        Section("Aggiornamenti di devbar") {
            Toggle("Aggiorna devbar da solo", isOn: Binding(get: { model.config.autoUpdate },
                                                            set: { model.setAutoUpdate($0) }))
            Text("Controlla ogni ora. Acceso: installa la nuova release e riavvia devbar. Spento: manda solo una notifica.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
