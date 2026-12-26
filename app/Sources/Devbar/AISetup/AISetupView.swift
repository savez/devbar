import SwiftUI
import DevbarCore

/// Finestra "AI setup": strumenti globali (installa/disinstalla con piano), harness gestiti e
/// ingresso a Init progetto. Il pannello in barra è solo lettura: qui si cambia lo stato.
struct AISetupView: View {
    let store: StatusStore
    let actions: PanelActions

    var body: some View {
        let tools = actions.aiTools
        let settings = actions.settings
        let panel = PanelModel(all: AllChecks(rows: store.results, raw: store.raw), detect: actions.detect).caveman
        Form {
            if let e = settings.configError {
                Section {
                    Text(e).foregroundStyle(.red)
                    Text("Le modifiche non vengono salvate finché non confermi di sovrascrivere la config.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if let e = settings.saveError { Text(e).foregroundStyle(.red) }

            Section("Strumenti globali") {
                if case .failed(let m) = tools.phase { Text(m).foregroundStyle(.red) }
                if !tools.hasManagedHarness {
                    Text("Scegli almeno un harness qui sotto: gli interruttori agiscono solo su quelli.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                ForEach(visibleRows(tools.rows)) { row in
                    if row.id == "caveman" {
                        CavemanToolRow(row: row, tools: tools, control: actions.caveman, panel: panel)
                    } else {
                        ToolSwitchRow(row: row, tools: tools)
                    }
                }
                if tools.confirmation.busy { Text("in corso…").font(.caption).foregroundStyle(.secondary) }
                if let e = tools.confirmation.error { Text(e).font(.caption).foregroundStyle(.red) }
                Text("Spegnere disinstalla lo strumento dagli harness gestiti: prima di eseguire vedi il piano.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            if tools.managed.contains("claude") {
                OptimizationsSection(tools: tools, codeMode: actions.codeMode)
            }

            EnginesSection(model: actions.engines, update: AllChecks(rows: store.results, raw: store.raw).strataUpdate)

            Section("Harness gestiti") {
                ForEach(settings.harnessRows, id: \.id) { h in
                    Toggle(isOn: Binding(get: { h.checked },
                                         set: { on in Task { await settings.setHarness(h.id, on: on); await tools.load() } })) {
                        Text(h.installed ? h.id : "\(h.id) (non trovato)")
                    }
                }
                if settings.harnessRows.isEmpty { Text("Nessun harness trovato.").foregroundStyle(.secondary) }
                Text("Togliere un harness non disinstalla nulla: devbar smette solo di gestirlo.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            ProjectSection(model: actions.projectInit)
        }
        .formStyle(.grouped)
        .frame(minWidth: 520, minHeight: 560)
        .task { await settings.load(); await tools.load(); await actions.codeMode.load(); await actions.projectInit.loadRepos() }
        .task { await actions.engines.poll() }
        .confirmationDialog(tools.confirmation.title, isPresented: Bindable(tools.confirmation).dialogShown,
                            titleVisibility: .visible) {
            Button("Conferma") { Task { await tools.confirm() } }
            Button("Annulla", role: .cancel) { tools.confirmation.cancel() }
        } message: {
            // Solo testo: i comandi non vengono eseguiti da qui.
            Text(tools.confirmation.text)
        }
        .confirmationDialog(settings.confirmation.title, isPresented: Bindable(settings.confirmation).dialogShown,
                            titleVisibility: .visible) {
            Button("Conferma") { Task { await settings.confirmInstalls(); await tools.load() } }
            Button("Annulla", role: .cancel) { settings.confirmation.cancel() }
        } message: {
            Text(settings.confirmation.text)
        }
        .confirmationDialog(actions.codeMode.confirmation.title,
                            isPresented: Bindable(actions.codeMode.confirmation).dialogShown, titleVisibility: .visible) {
            Button("Conferma") { Task { await actions.codeMode.confirm() } }
            Button("Annulla", role: .cancel) { actions.codeMode.confirmation.cancel() }
        } message: {
            Text(actions.codeMode.confirmation.text)
        }
        .confirmationDialog(actions.projectInit.confirmation.title,
                            isPresented: Bindable(actions.projectInit.confirmation).dialogShown, titleVisibility: .visible) {
            Button("Conferma") { Task { await actions.projectInit.confirmApply() } }
            Button("Annulla", role: .cancel) { actions.projectInit.confirmation.cancel() }
        } message: {
            // Solo testo: i file elencati sono quelli che verrebbero scritti.
            Text("Verranno creati o modificati:\n" + actions.projectInit.confirmation.text)
        }
        .confirmationDialog("Sovrascrivere la config non valida?", isPresented: Bindable(settings).overwritePromptShown,
                            titleVisibility: .visible) {
            Button("Sovrascrivi", role: .destructive) { Task { await settings.confirmOverwrite() } }
            Button("Annulla", role: .cancel) { settings.cancelOverwrite() }
        } message: {
            Text("Il file config.json non è leggibile: salvando, il suo contenuto viene sostituito dalle impostazioni mostrate.")
        }
    }
}

/// Senza la statusline; TokenEconomizer solo se già presente (non si installa più).
private func visibleRows(_ rows: [ToolRow]) -> [ToolRow] {
    rows.filter { row in
        if row.id == "statusline" { return false }
        if row.id == AIToolsModel.removalOnly { return !row.binaryMissing }
        return true
    }
}

private func label(_ s: SwitchState) -> String {
    switch s {
    case .on: "acceso"
    case .partial: "parziale"
    case .off: "spento"
    case .unavailable: "non disponibile"
    }
}

/// RTK, tokensave, TokenEconomizer: l'interruttore installa o disinstalla (sempre con piano).
private struct ToolSwitchRow: View {
    let row: ToolRow
    let tools: AIToolsModel

    var body: some View {
        HStack {
            Toggle(row.display, isOn: Binding(get: { row.state == .on || row.state == .partial },
                                              set: { on in Task { await tools.requestToggle(row.id, on: on) } }))
                .disabled(row.state == .unavailable || tools.confirmation.busy)
            Spacer()
            if row.binaryMissing { Text("non installato").font(.caption).foregroundStyle(.orange) }
            if row.id == AIToolsModel.removalOnly {
                Text("rimozione consigliata").font(.caption).foregroundStyle(.orange)
            }
            if row.state == .partial && row.id != AIToolsModel.removalOnly {
                Button("Completa") { Task { await tools.requestToggle(row.id, on: true) } }
                    .controlSize(.small).disabled(tools.confirmation.busy)
            }
            Text(label(row.state)).font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// caveman: l'interruttore è il cambio di modalità; "Installa"/"Completa" mette il plugin negli harness.
private struct CavemanToolRow: View {
    let row: ToolRow
    let tools: AIToolsModel
    let control: CavemanControl
    let panel: CavemanPanel?

    var body: some View {
        HStack {
            if let panel {
                Toggle("caveman", isOn: Binding(
                    get: { panel.active },
                    set: { on in Task { await control.set(panel.toggleTarget(turningOn: on)) } }))
                    .disabled(control.busy || !panel.canToggle)
                Menu(panel.mode.label) {
                    ForEach(CavemanMode.allCases, id: \.self) { m in
                        Button { Task { await control.set(m) } } label: {
                            if m == panel.mode { Label(m.menuTitle, systemImage: "checkmark") } else { Text(m.menuTitle) }
                        }
                    }
                }
                .menuStyle(.borderlessButton).fixedSize().disabled(control.busy)
            } else {
                Text("caveman")
            }
            Spacer()
            if row.state == .off || row.state == .partial {
                Button(row.state == .off ? "Installa" : "Completa") { Task { await tools.requestToggle("caveman", on: true) } }
                    .controlSize(.small).disabled(tools.confirmation.busy)
            }
            Text(control.error ?? label(row.state)).font(.caption)
                .foregroundStyle(control.error == nil ? Color.secondary : Color.red)
        }
    }
}

/// Ottimizzazioni solo per Claude Code: statusline e Code Mode (globale).
private struct OptimizationsSection: View {
    let tools: AIToolsModel
    let codeMode: CodeModeModel

    var body: some View {
        Section("Ottimizzazioni (Claude Code)") {
            if let row = tools.rows.first(where: { $0.id == "statusline" }), row.state != .unavailable {
                HStack {
                    Text("Statusline")
                    Spacer()
                    Text(row.state == .on ? "attiva" : "non attiva").font(.caption).foregroundStyle(.secondary)
                    if row.state != .on {
                        Button("Attiva") { Task { await tools.requestToggle("statusline", on: true) } }
                            .controlSize(.small).disabled(tools.confirmation.busy)
                    }
                }
            }
            HStack {
                Toggle("Code Mode", isOn: Binding(get: { codeMode.status?.enabled ?? false },
                                                  set: { on in Task { await codeMode.requestToggle(on: on) } }))
                    .disabled(!codeMode.canToggle)
                Spacer()
                Link("Cos'è", destination: URL(string: CodeMode.docsURL)!).font(.caption)
            }
            if let s = codeMode.status {
                if !s.claudeFound { Text("Claude Code non trovato.").font(.caption).foregroundStyle(.orange) }
                if !s.settingsValid { Text("settings.json non valido: non si modifica.").font(.caption).foregroundStyle(.red) }
                if let w = CodeMode.versionWarning(s.version) { Text(w).font(.caption).foregroundStyle(.orange) }
            }
            if let e = codeMode.loadError { Text(e).font(.caption).foregroundStyle(.red) }
            if let e = codeMode.confirmation.error { Text(e).font(.caption).foregroundStyle(.red) }
            Text(CodeMode.note).font(.caption).foregroundStyle(.secondary)
        }
    }
}
