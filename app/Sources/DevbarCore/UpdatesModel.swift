import Foundation
import Observation

/// Release di devbar più nuova di quella installata (`check devbar`).
public struct DevbarRelease: Decodable, Equatable, Sendable {
    public var installed: String
    public var latest: String
}

public extension AllChecks {
    /// nil se devbar è aggiornato, non controllato o non installato da una release.
    var devbarUpdate: DevbarRelease? {
        rows["devbar"]?.state == .action ? typed(DevbarRelease.self, "devbar") : nil
    }
}

/// Le notifiche sugli aggiornamenti di devbar.
public enum UpdateNotice: Equatable, Sendable {
    case available(DevbarRelease)
    case updated(String)
    case failed(String)

    public var title: String {
        switch self {
        case .available: "devbar: patch disponibile 🤓"
        case .updated: "devbar: sudo make me a sandwich 🥪"
        case .failed: "devbar: exit code 1 💥"
        }
    }

    public var body: String {
        switch self {
        case .available(let r):
            "$ diff installed latest: v\(r.installed) → v\(r.latest). Il tuo binario è ufficialmente legacy."
        case .updated(let v): "Ora giri su v\(v). Uptime azzerato, dignità intatta."
        case .failed(let e): "Aggiornamento fallito: \(e). Rollback mentale eseguito, resti sulla versione di prima."
        }
    }

    /// Pulsante "Aggiorna" nella notifica.
    public var offersUpdate: Bool { if case .updated = self { false } else { true } }

    public var changelogURL: URL {
        switch self {
        case .available(let r): AppInfo.releaseURL(r.latest)
        case .updated(let v): AppInfo.releaseURL(v)
        case .failed: AppInfo.repositoryURL.appendingPathComponent("releases")
        }
    }
}

@MainActor public protocol UpdateNotifying: AnyObject {
    func post(_ notice: UpdateNotice)
}

/// Aggiornamenti di devbar: avvisa una volta per release o, con `autoUpdate`, la installa.
/// L'installazione chiude l'app: l'esito si sa al riavvio (`started`).
@Observable @MainActor
public final class UpdatesModel {
    public nonisolated static let actions = FeatureActionSpec(section: "devbar", verbPrefixes: ["self-update"],
                                                              longVerbs: ["self-update"])
    static let notifiedKey = "updates.notified"
    static let installingKey = "updates.installing"
    static let failedKey = "updates.failed"

    public private(set) var release: DevbarRelease?
    public private(set) var updating = false
    public private(set) var error: String?
    /// nil fuori dal bundle (istantanee, `swift run`): nessuna notifica e nessun auto update.
    @ObservationIgnored public weak var notifier: (any UpdateNotifying)?

    @ObservationIgnored private let runner: any ActionRunning
    @ObservationIgnored private let locks: SectionLocks
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let idlePoll: TimeInterval
    @ObservationIgnored private let installGrace: TimeInterval

    public init(runner: any ActionRunning, locks: SectionLocks = SectionLocks(), defaults: UserDefaults = .standard,
                idlePoll: TimeInterval = 10, installGrace: TimeInterval = 120) {
        self.runner = runner
        self.locks = locks
        self.defaults = defaults
        self.idlePoll = idlePoll
        self.installGrace = installGrace
    }

    /// All'avvio: se prima si stava installando una versione, dice com'è andata.
    public func started(version: String?) {
        guard let target = defaults.string(forKey: Self.installingKey) else { return }
        defaults.removeObject(forKey: Self.installingKey)
        if target == version {
            notifier?.post(.updated(target))
        } else {
            fail("v\(target) non installata, vedi ~/.cache/devbar/self-update.log", version: target)
        }
    }

    /// Dopo ogni `check all`. Una versione che è già fallita non si ritenta da sola.
    public func handle(_ all: AllChecks, autoUpdate: Bool) async {
        release = all.devbarUpdate
        guard let r = release, let notifier, !updating else { return }
        if autoUpdate, defaults.string(forKey: Self.failedKey) != r.latest {
            await update()
        } else if defaults.string(forKey: Self.notifiedKey) != r.latest {
            defaults.set(r.latest, forKey: Self.notifiedKey)
            notifier.post(.available(r))
        }
    }

    /// Scarica, verifica e installa. Aspetta che finiscano le azioni in corso: l'app viene chiusa.
    public func update() async {
        guard !updating else { return }
        updating = true
        defer { updating = false }
        error = nil
        while !locks.running.isEmpty { try? await Task.sleep(nanoseconds: UInt64(idlePoll * 1_000_000_000)) }
        let args = ["run", "self-update", "--yes"]
        var r: (rc: Int32, stdout: Data) = (2, Data())
        _ = await locks.occupy(args) { r = await runner.run(action: args) }
        guard r.rc < 2, case .object(let o)? = try? JSONDecoder().decode(JSONValue.self, from: r.stdout),
              case .string(let version)? = o["version"] else {
            fail(PlanConfirmation.engineError(r.stdout) ?? "rc \(r.rc)", version: release?.latest)
            return
        }
        defaults.set(version, forKey: Self.installingKey)
        // Di norma l'app viene chiusa durante questa attesa.
        try? await Task.sleep(nanoseconds: UInt64(installGrace * 1_000_000_000))
        started(version: nil)
    }

    private func fail(_ message: String, version: String?) {
        error = message
        if let version { defaults.set(version, forKey: Self.failedKey) }
        notifier?.post(.failed(message))
    }
}
