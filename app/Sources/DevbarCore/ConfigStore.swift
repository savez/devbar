import Foundation

/// Config di devbar. Chiavi e default come nei Global Constraints.
public struct DevbarConfig: Codable, Equatable, Sendable {
    public var repoRoots: [String] = []
    public var scanDepth: Int = 4
    public var dailyCheckTime: String = "09:00"
    public var harnesses: [String] = []
    public var brewExclude: [String] = []
    public var terminal: String = "Terminal"
    public var launchAtLogin: Bool = true
    /// Ogni quanto rifare la scansione delle vulnerabilità: "12h", "1d" o "1w".
    public var vulnCheckEvery: String = "1d"
    /// Ogni quante ore rifare `brew update`: 1, 3, 6, 12 o 24.
    public var brewCheckHours: Int = 6
    /// Finestra delle advisory recenti, in giorni (1...90).
    public var advisoriesDays: Int = 7

    /// Finestra del risparmio tokensave: "all", "30d", "7d" o "today".
    public var tokensaveRange: String = "all"

    /// Installa da solo le nuove release di devbar; spento: solo notifica.
    public var autoUpdate: Bool = false

    public static let tokensaveRangeValues = ["all", "30d", "7d", "today"]
    public static let vulnCheckValues = ["12h", "1d", "1w"]
    public static let brewCheckValues = [1, 3, 6, 12, 24]

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case repoRoots, scanDepth, dailyCheckTime, harnesses, brewExclude, terminal, launchAtLogin, vulnCheckEvery, brewCheckHours, advisoriesDays, tokensaveRange, autoUpdate
    }

    /// Tollerante: chiavi mancanti o di tipo errato tornano al default.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = DevbarConfig()
        repoRoots = (try? c.decodeIfPresent([String].self, forKey: .repoRoots)) ?? d.repoRoots
        scanDepth = (try? c.decodeIfPresent(Int.self, forKey: .scanDepth)) ?? d.scanDepth
        dailyCheckTime = (try? c.decodeIfPresent(String.self, forKey: .dailyCheckTime)) ?? d.dailyCheckTime
        harnesses = (try? c.decodeIfPresent([String].self, forKey: .harnesses)) ?? d.harnesses
        brewExclude = (try? c.decodeIfPresent([String].self, forKey: .brewExclude)) ?? d.brewExclude
        terminal = (try? c.decodeIfPresent(String.self, forKey: .terminal)) ?? d.terminal
        launchAtLogin = (try? c.decodeIfPresent(Bool.self, forKey: .launchAtLogin)) ?? d.launchAtLogin
        autoUpdate = (try? c.decodeIfPresent(Bool.self, forKey: .autoUpdate)) ?? d.autoUpdate
        // Valori fuori elenco: default, come fa il motore.
        let v = (try? c.decodeIfPresent(String.self, forKey: .vulnCheckEvery)) ?? d.vulnCheckEvery
        vulnCheckEvery = Self.vulnCheckValues.contains(v) ? v : d.vulnCheckEvery
        let b = (try? c.decodeIfPresent(Int.self, forKey: .brewCheckHours)) ?? d.brewCheckHours
        brewCheckHours = Self.brewCheckValues.contains(b) ? b : d.brewCheckHours
        let a = (try? c.decodeIfPresent(Int.self, forKey: .advisoriesDays)) ?? d.advisoriesDays
        advisoriesDays = (1...90).contains(a) ? a : d.advisoriesDays
        let r = (try? c.decodeIfPresent(String.self, forKey: .tokensaveRange)) ?? d.tokensaveRange
        tokensaveRange = Self.tokensaveRangeValues.contains(r) ? r : d.tokensaveRange
    }
}

public final class ConfigStore {
    public let url: URL

    /// `DEVBAR_CONFIG` ha la precedenza, poi `~/.config/devbar/config.json`.
    public static func defaultURL(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        if let p = environment["DEVBAR_CONFIG"], !p.isEmpty { return URL(fileURLWithPath: p) }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/devbar/config.json")
    }

    public init(url: URL = ConfigStore.defaultURL()) { self.url = url }

    /// File assente: default, nessun errore. JSON rotto: default + messaggio.
    public func load() -> (DevbarConfig, error: String?) {
        guard FileManager.default.fileExists(atPath: url.path) else { return (DevbarConfig(), nil) }
        do {
            let data = try Data(contentsOf: url)
            guard (try JSONSerialization.jsonObject(with: data)) is [String: Any] else {
                return (DevbarConfig(), "config non valida: non è un oggetto JSON")
            }
            return (try JSONDecoder().decode(DevbarConfig.self, from: data), nil)
        } catch {
            return (DevbarConfig(), "config non valida: \(error.localizedDescription)")
        }
    }

    public struct InvalidConfig: Error, LocalizedError, Sendable {
        public var message: String
        public var errorDescription: String? { message }
    }

    /// Rilegge il file, applica `mutate` all'ultima versione e salva: le scritture del motore
    /// (brew-exclude, ai-install) fatte nel frattempo restano. File rotto: errore, niente scritto.
    @discardableResult
    public func update(_ mutate: (inout DevbarConfig) -> Void) throws -> DevbarConfig {
        let (latest, err) = load()
        if let err { throw InvalidConfig(message: err) }
        var c = latest
        mutate(&c)
        try save(c)
        return c
    }

    /// Scrittura atomica; le chiavi sconosciute già nel file restano.
    public func save(_ config: DevbarConfig) throws {
        var dict: [String: Any] = [:]
        if let data = try? Data(contentsOf: url),
           let old = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            dict = old
        }
        let encoded = try JSONEncoder().encode(config)
        if let known = try JSONSerialization.jsonObject(with: encoded) as? [String: Any] {
            dict.merge(known) { _, new in new }
        }
        let out = try JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted, .sortedKeys])
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try out.write(to: url, options: .atomic)
    }
}
