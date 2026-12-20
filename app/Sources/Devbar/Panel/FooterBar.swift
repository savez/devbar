import SwiftUI
import AppKit
import DevbarCore

/// Indicatore del controllo in corso: spinner e testo a colore pieno su fondo tinta, ben distinto dalle note grigie.
struct RefreshingBadge: View {
    var large = false

    var body: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(large ? .regular : .small)
            Text("Controllo in corso…")
                .font(large ? Typo.title : .system(size: 12, weight: .semibold))
        }
        .foregroundStyle(Color.accentColor)
        .padding(.horizontal, large ? 14 : 10).padding(.vertical, large ? 8 : 4)
        .background(Capsule().fill(Color.accentColor.opacity(0.14)))
        .overlay(Capsule().stroke(Color.accentColor.opacity(0.45), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

struct FooterBar: View {
    let store: StatusStore
    let actions: PanelActions
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if store.isRefreshing {
                RefreshingBadge()
            } else if let s = PanelModel.footerStatus(engineBusy: store.engineBusy, refreshError: store.refreshError,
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
