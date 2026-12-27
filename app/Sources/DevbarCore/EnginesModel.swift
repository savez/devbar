import Foundation
import Observation

/// Un motore di inferenza locale, da `engines-status`.
public struct InferenceEngine: Decodable, Equatable, Identifiable, Sendable {
    public enum State: String, Decodable, Sendable { case stopped, starting, ready }
    public struct Models: Decodable, Equatable, Sendable {
        /// Cartelle predefinite non vuote: le sole che devbar cancella.
        public var paths: [String]
        public var bytes: Int
        /// Cartelle scelte dall'utente: devbar non le tocca.
        public var external: [String]
    }

    public var id: String
    public var name: String
    public var installed: Bool
    /// devbar sa togliere il motore (oMLX da DMG o cask: no).
    public var removable: Bool
    public var state: State
    public var detail: String?
    public var dashboard: String?
    public var models: Models

    public var running: Bool { state != .stopped }
    /// Sotto 1 MB sono solo link e metadati (oMLX punta alla cache di Hugging Face).
    public var hasModels: Bool { models.bytes >= 1_048_576 }

    public var toggleTitle: String { running ? "Ferma" : "Avvia" }

    public var stateLabel: String {
        switch state {
        case .stopped: "spento"
        case .starting: "in avvio"
        case .ready: "attivo"
        }
    }

    /// Solo http(s): l'indirizzo viene dal motore e si apre nel browser.
    public var dashboardURL: URL? {
        guard let dashboard, let u = URL(string: dashboard), ["http", "https"].contains(u.scheme) else { return nil }
        return u
    }

    /// Etichetta breve e vantaggi mostrati in AI setup.
    public var badge: String {
        switch id {
        case "strata": "modelli grandi"
        case "omlx": "agenti di coding"
        default: ""
        }
    }

    public var advantages: String {
        switch id {
        case "strata": "Divide i modelli grandi tra GPU, RAM e SSD. Formato GGUF. Dashboard con token/s e richieste."
        case "omlx": "Nativo MLX, più modelli insieme, cache del contesto su SSD. Dashboard con statistiche di utilizzo e token."
        default: ""
        }
    }
}

/// Versioni di Strata, dal check `strata` (oMLX viene da Homebrew ed è già tra i suoi pacchetti).
public struct StrataRelease: Decodable, Equatable, Sendable {
    public var installed: String
    public var latest: String

    /// L'aggiornamento lo fa Strata: chiede lui cosa fare se un modello è in esecuzione.
    public var note: String { "nuova versione \(latest): strata update" }
}

public extension AllChecks {
    /// nil se Strata è aggiornato, assente o non controllato.
    var strataUpdate: StrataRelease? {
        rows["strata"]?.state == .action ? typed(StrataRelease.self, "strata") : nil
    }
}

/// Motori di inferenza locali: stato per il pannello, installazione e rimozione in AI setup.
/// Fuori da `check all`: lo stato si rilegge spesso, ma solo con una finestra aperta (`poll`).
@Observable @MainActor
public final class EnginesModel {
    public nonisolated static let actions = FeatureActionSpec(section: "engines", verbPrefixes: ["engine-"],
                                                              longVerbs: ["engine-start", "engine-stop"])

    public private(set) var engines: [InferenceEngine] = []
    public private(set) var loadFailed = false
    /// Motore che si sta avviando o fermando da qui.
    public private(set) var toggling: String?
    /// Ultimo errore di avvio o arresto, per motore.
    public private(set) var toggleErrors: [String: String] = [:]
    public let confirmation: PlanConfirmation

    @ObservationIgnored private let runner: any ActionRunning
    @ObservationIgnored private let locks: SectionLocks

    public init(runner: any ActionRunning, locks: SectionLocks = SectionLocks()) {
        self.runner = runner
        self.locks = locks
        confirmation = PlanConfirmation(runner: runner, locks: locks)
    }

    public var running: [InferenceEngine] { engines.filter(\.running) }

    /// Righe del pannello: motori installati, anche spenti, e quelli accesi in altro modo.
    public var panelRows: [InferenceEngine] { engines.filter { $0.installed || $0.running } }

    public var busy: Bool { locks.isRunning(Self.actions.section) }

    /// Avvia o ferma, senza conferma (come colima e kiri).
    public func toggle(_ e: InferenceEngine) async {
        let args = ["run", e.running ? "engine-stop" : "engine-start", e.id]
        var r: (rc: Int32, stdout: Data) = (0, Data())
        _ = await locks.occupy(args) {
            toggling = e.id
            toggleErrors[e.id] = nil
            r = await runner.run(action: args)
            if r.rc >= 2 {
                toggleErrors[e.id] = PlanConfirmation.engineError(r.stdout) ?? "\(e.toggleTitle): fallito (rc \(r.rc))"
            }
            await load()
            toggling = nil
        }
    }

    public func load() async {
        struct Status: Decodable { var engines: [InferenceEngine] }
        let r = await runner.run(action: ["run", "engines-status"])
        let s = r.rc < 2 ? try? JSONDecoder().decode(Status.self, from: r.stdout) : nil
        loadFailed = s == nil
        // Lettura fallita: niente stato vecchio, un motore spento sembrerebbe attivo.
        let fresh = s?.engines ?? []
        if fresh != engines { engines = fresh }
    }

    /// Rilegge lo stato finché la vista che lo mostra è aperta (il task viene annullato alla chiusura).
    public func poll(every interval: Duration = .seconds(5)) async {
        while !Task.isCancelled {
            await load()
            try? await Task.sleep(for: interval)
        }
    }

    public func requestInstall(_ e: InferenceEngine) async {
        await request("Installare \(e.name)?", "Installa \(e.name)", "engine-install", e)
    }

    public func requestRemove(_ e: InferenceEngine) async {
        await request("Rimuovere \(e.name)?", "Rimuovi \(e.name)", "engine-remove", e)
    }

    public func requestRemoveModels(_ e: InferenceEngine) async {
        await request("Rimuovere i modelli di \(e.name) (\(Fmt.gb(e.models.bytes)))?", "Rimuovi modelli di \(e.name)",
                      "engine-models-remove", e)
    }

    private func request(_ title: String, _ action: String, _ verb: String, _ e: InferenceEngine) async {
        await confirmation.request(title: title, actions: [ConfirmableAction(title: action, args: ["run", verb, e.id])])
    }

    /// L'azione gira nel terminale: lo stato nuovo arriva da `poll`.
    public func confirm() async { _ = await confirmation.confirm() }
}
