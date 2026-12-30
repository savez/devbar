import Foundation
import Observation

/// Area colima: stato (da `check all`) e azioni. Le azioni dirette passano dal runner comune
/// (`StatusStore`) e occupano la sezione dichiarata in `actions` nei `SectionLocks` condivisi,
/// così non partono due `colima start`; l'installazione passa dalla conferma comune dell'host.
@Observable @MainActor
public final class ColimaFeature: ContainerFeature {
    public let areas: [Area] = [.containers]
    public private(set) var panel: ColimaPanel

    /// `colima-*` e `container-*` occupano "colima"; avvio e arresto restano in background.
    public nonisolated static let actions = FeatureActionSpec(
        section: "colima", verbPrefixes: ["colima-", "container-"], longVerbs: ["colima-start", "colima-stop"])

    @ObservationIgnored private let runner: any ActionRunning
    @ObservationIgnored private let locks: SectionLocks
    /// `unowned`: l'host (PanelActions) possiede il modulo.
    @ObservationIgnored private unowned let host: any FeatureHost

    public init(runner: any ActionRunning, locks: SectionLocks, host: any FeatureHost) {
        self.runner = runner
        self.locks = locks
        self.host = host
        panel = ColimaPanel(all: AllChecks(rows: [:], raw: [:]))
    }

    // MARK: Feature

    /// Sezione informativa: sempre ardesia.
    public func tone(of area: Area) -> Tone { .info }
    public var readout: Readout? {
        guard panel.kind != .hidden else { return nil }
        var r = panel.readout
        r.tone = tone(of: .containers)
        return r
    }

    public func update(from input: FeatureInput) {
        let p = ColimaPanel(all: input.all)
        if p != panel { panel = p }
    }

    // MARK: Azioni

    /// Un'azione colima è in corso (anche l'installazione confermata).
    public var busy: Bool { locks.isRunning(Self.actions.section) }

    /// Avvia o ferma il profilo del pannello.
    public func toggle() async {
        await run(ColimaPanel.toggleArgs(running: panel.running, profile: panel.profile), refresh: true)
    }

    public var engines: [ContainerEngine] { panel.engines }

    /// Avvia o ferma un profilo (id del motore: `colima/<profilo>`).
    public func toggle(_ engine: ContainerEngine) async {
        await run(ColimaPanel.toggleArgs(running: engine.isOn, profile: String(engine.id.dropFirst("colima/".count))), refresh: true)
    }

    public func toggle(_ c: ContainerInfo) async {
        await run(["run", c.running ? "container-stop" : "container-start"] + Self.target(c), refresh: true)
    }

    /// Apre i log nel terminale: niente da ricontrollare.
    public func openLogs(_ c: ContainerInfo) async { await run(["run", "colima-logs"] + Self.target(c), refresh: false) }

    /// Id e profilo: il profilo "default" non si nomina.
    private static func target(_ c: ContainerInfo) -> [String] {
        [c.id] + (c.profile.flatMap { $0 == "default" ? nil : [$0] } ?? [])
    }

    public func installColima(from origin: DialogOrigin = .panel) async {
        await host.request(ConfirmableAction(title: "Installa colima", args: ["run", "colima-install"]), from: origin)
    }

    private func run(_ args: [String], refresh: Bool) async {
        _ = await locks.occupy(args) {
            let r = await runner.run(action: args)
            host.report(error: SectionLocks.directError(args, rc: r.rc))
            // Dentro la sezione: il pulsante torna attivo quando lo stato è già quello nuovo.
            if refresh { await host.applied() }
        }
    }
}
