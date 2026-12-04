import SwiftUI
import AppKit
import DevbarCore

struct FooterBar: View {
    let store: StatusStore
    let actions: PanelActions
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let s = PanelModel.footerStatus(engineBusy: store.engineBusy, refreshError: store.refreshError,
                                               isRefreshing: store.isRefreshing) ?? actions.lastError
                ?? Fmt.checked(store.lastRefresh, isRefreshing: store.isRefreshing) {
                Text(s).font(Typo.note).foregroundStyle(.secondary).lineLimit(2)
            }
            HStack(spacing: 14) {
                Button("Impostazioni") {
                    NSApp.activate(ignoringOtherApps: true)
                    openSettings()
                }
                Button("Scansiona skill") {
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: WindowID.skillspector)
                }
                Spacer()
                Button("Ricontrolla") { Task { await store.refresh(force: true) } }
                    .disabled(store.isRefreshing)
                    .help("Rilancia tutti i controlli ignorando la cache")
                Button("Esci") { NSApplication.shared.terminate(nil) }
            }
            .buttonStyle(.link)
            .font(.system(size: 12))
        }
        .padding(.top, 8)
    }
}
