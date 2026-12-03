import Foundation
import Observation

/// Area Kiri: come colima, ma un solo motore (niente profili). Azioni dirette dal runner comune
/// (`StatusStore`), nella sezione "kiri" dei `SectionLocks`: non occupano quella di colima.
@Observable @MainActor
public final class KiriFeature: Feature {
    public let areas: [Area] = [.kiri]
    public private(set) var panel: KiriPanel

    /// `kiri-*` occupa "kiri"; avvio e arresto restano in background.
    public nonisolated static let actions = FeatureActionSpec(
        section: "kiri", verbPrefixes: ["kiri-"], longVerbs: ["kiri-start", "kiri-stop"])

    @ObservationIgnored private let runner: any ActionRunning
    @ObservationIgnored private let locks: SectionLocks
    @ObservationIgnored private unowned let host: any FeatureHost

    public init(runner: any ActionRunning, locks: SectionLocks, host: any FeatureHost) {
        self.runner = runner
        self.locks = locks
        self.host = host
        panel = KiriPanel(all: AllChecks(rows: [:], raw: [:]))
    }

    // MARK: Feature

    /// Sezione informativa: sempre ardesia.
    public func tone(of area: Area) -> Tone { .info }
    public var readout: Readout? {
        guard panel.kind != .hidden else { return nil }
        var r = panel.readout
        r.tone = tone(of: .kiri)
        return r
    }

    public func update(from input: FeatureInput) {
        let p = KiriPanel(all: input.all)
        if p != panel { panel = p }
    }

    // MARK: Azioni

    public var busy: Bool { locks.isRunning(Self.actions.section) }

    public func toggle() async { await run(KiriPanel.toggleArgs(running: panel.running), refresh: true) }

    public func stopContainer(_ id: String) async { await run(["run", "kiri-container-stop", id], refresh: true) }

    public func openLogs(_ id: String) async { await run(["run", "kiri-logs", id], refresh: false) }

    /// Apre l'app desktop Kiri.
    public func openApp() async { await run(["run", "kiri-open"], refresh: false) }

    private func run(_ args: [String], refresh: Bool) async {
        var r: (rc: Int32, stdout: Data) = (0, Data())
        guard await locks.occupy(args, { r = await runner.run(action: args) }) else { return }
        host.report(error: SectionLocks.directError(args, rc: r.rc))
        if refresh { await host.applied() }
    }
}
