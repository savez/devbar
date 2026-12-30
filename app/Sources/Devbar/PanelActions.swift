import Foundation
import Observation
import DevbarCore

/// Azioni del pannello: esegue solo la CLI. I piani si mostrano, non si eseguono.
@Observable @MainActor
final class PanelActions {
    let store: StatusStore
    private(set) var detect: DetectResult?
    /// Sezioni con un'azione in corso, condivise con i moduli (vedi `SectionLocks`).
    let locks = SectionLocks()
    /// Azione in attesa di conferma, con il piano restituito dalla CLI (senza --yes).
    var pending: ConfirmableAction?
    private(set) var plan: ActionPlan?
    var dialogShown = false
    /// Chi mostra la conferma: il pannello o la finestra Dettagli (solo quella che l'ha chiesta).
    private(set) var dialogOrigin: DialogOrigin = .panel
    /// Stato della finestra Dettagli (`@State` non è disponibile, vedi DevbarApp).
    var detailsArea: Area? = .homebrew
    var vulnFilter: VulnFilter = .all
    var brewSort: [KeyPathComparator<BrewDetailRow>] = [KeyPathComparator(\.name)]
    var vulnSort: [KeyPathComparator<VulnDetailRow>] = []
    var advisorySearch = ""
    var advisoryTab: AdvisoryTab = .packages
    var advisorySort: [KeyPathComparator<AdvisoryDetailRow>] = []
    var auditSort: [KeyPathComparator<AuditDetailRow>] = []
    var auditSelection: AuditDetailRow.ID?
    /// Progetti dell'area Container aperti o chiusi a mano (di partenza è aperto chi ha container accesi).
    var toggledGroups: Set<String> = []
    private(set) var lastError: String?
    /// Finestre AI setup, Init progetto e impostazioni: ognuna con la sua conferma
    /// (stesso schema request/confirm del pannello, in `PlanConfirmation`).
    /// Finestra AI setup: interruttori globali degli strumenti.
    let aiTools: AIToolsModel
    /// Code Mode di Claude Code (ottimizzazione globale in AI setup).
    let codeMode: CodeModeModel
    let projectInit: ProjectInitModel
    let settings: SettingsModel
    /// "Ultime modifiche" nelle impostazioni: registro e annullamento (`devbar journal`/`undo`).
    let journal: JournalModel
    /// Finestra SkillSpector: scansione di skill e repository.
    let skillspector: SkillSpectorModel
    /// Motori di inferenza locali: riga del pannello e sezione di AI setup.
    let engines: EnginesModel
    /// Nuove release di devbar: notifica, riga del pannello e installazione.
    let updates: UpdatesModel
    @ObservationIgnored private var notifier: Notifier?
    /// Riga caveman del pannello: scrive la modalità di default (esecuzione diretta).
    let caveman: CavemanControl
    /// Aree come moduli a sé (logica e stato propri): colima e kiri.
    /// `lazy`: il modulo riceve `self` come host, disponibile solo a init completato.
    @ObservationIgnored private(set) lazy var colima = ColimaFeature(runner: store, locks: locks, host: self)
    @ObservationIgnored private(set) lazy var kiri = KiriFeature(runner: store, locks: locks, host: self)
    var features: [any Feature] { [colima, kiri] }

    init(store: StatusStore, configStore: ConfigStore = ConfigStore()) {
        self.store = store
        // un solo SectionLocks: AI setup, Init progetto, impostazioni e undo si escludono
        aiTools = AIToolsModel(runner: store, configStore: configStore, locks: locks)
        codeMode = CodeModeModel(runner: store, locks: locks)
        caveman = CavemanControl(runner: store)
        projectInit = ProjectInitModel(runner: store, locks: locks)
        settings = SettingsModel(configStore: configStore, runner: store, login: LaunchAgentManager(), locks: locks)
        journal = JournalModel(runner: store, locks: locks)
        skillspector = SkillSpectorModel(runner: store, locks: locks)
        engines = EnginesModel(runner: store, locks: locks)
        updates = UpdatesModel(runner: store, locks: locks)
        updateFeatures(AllChecks(rows: store.results, raw: store.raw))
        store.onResults = { [weak self] all in
            self?.updateFeatures(all)
            Task { [weak self] in
                guard let self else { return }
                await self.updates.handle(all, autoUpdate: self.store.config.autoUpdate)
            }
        }
        aiTools.onApplied = { [weak self] in await self?.refreshAfterChange(force: true) }
        codeMode.onApplied = { [weak self] in await self?.refreshAfterChange(force: true) }
        caveman.onApplied = { [weak self] in await self?.refreshAfterChange(force: true) }
        journal.onApplied = { [weak self] in await self?.refreshAfterChange(force: true) }
        settings.onSaved = { [store] in store.reloadConfig() }
        settings.onApplied = { [weak self] in await self?.refreshAfterChange(force: false) }
    }

    /// Solo dall'app vera (non dalle istantanee): notifiche e, se scelto, auto update.
    func startUpdates() {
        notifier = Notifier { [weak self] in Task { await self?.updates.update() } }
        updates.notifier = notifier
        updates.started(version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String)
    }

    private func refreshAfterChange(force: Bool) async {
        store.reloadConfig()
        await store.refresh(force: force)
        await loadDetect()
    }

    func loadDetect() async {
        let r = await store.run(action: ["detect"])
        if let d = try? JSONDecoder().decode(DetectResult.self, from: r.stdout) {
            detect = d
            updateFeatures(AllChecks(rows: store.results, raw: store.raw))
        }
    }

    /// I moduli ricevono i risultati di `check all` e `detect`: dopo ogni refresh e ogni detect.
    private func updateFeatures(_ all: AllChecks) {
        let input = FeatureInput(all: all, detect: detect)
        for f in features { f.update(from: input) }
    }

    /// Solo colima e Kiri: meno di un secondo, a differenza di `check all`.
    func refreshContainers() async {
        for name in StatusStore.containerChecks { await store.refresh(check: name) }
        updateFeatures(AllChecks(rows: store.results, raw: store.raw))
    }

    /// Consumi aggiornati finché l'area Container è aperta (il task viene annullato alla chiusura).
    func pollContainers() async {
        while !Task.isCancelled {
            await refreshContainers()
            try? await Task.sleep(for: .seconds(3))
        }
    }

    func isRunning(_ section: String) -> Bool { locks.isRunning(section) }

    /// Azione non distruttiva (avvia/ferma, apri): lancia e poi aggiorna.
    func run(_ args: [String], refresh: Bool = true) async {
        var r: (rc: Int32, stdout: Data) = (0, Data())
        guard await locks.occupy(args, { r = await store.run(action: args) }) else { return }
        lastError = SectionLocks.directError(args, rc: r.rc)
        if refresh { await store.refresh(force: false) }
    }

    /// Passo 1: senza --yes per ottenere il piano; poi la vista chiede conferma.
    func request(_ action: ConfirmableAction, from origin: DialogOrigin = .panel) async {
        guard ActionSection.of(action.args).map({ !locks.isRunning($0) }) ?? true else { return }
        let r = await store.run(action: action.args)
        guard r.rc < 2 else { lastError = "\(action.title): piano non disponibile (rc \(r.rc))"; return }
        plan = ActionPlan.parse(r.stdout)
        pending = action
        dialogOrigin = origin
        dialogShown = true
    }

    /// Passo 2: dopo conferma, con --yes.
    func confirmPending() async {
        guard let a = pending else { return }
        pending = nil; plan = nil
        var r: (rc: Int32, stdout: Data) = (0, Data())
        guard await locks.occupy(a.args, { r = await store.run(action: a.confirmedArgs) }) else { return }
        lastError = r.rc >= 2
            ? "\(a.title): " + (PlanConfirmation.engineError(r.stdout) ?? "fallito (rc \(r.rc))") : nil
        await store.refresh(force: true)
        await loadDetect()
    }

    func cancelPending() { pending = nil; plan = nil }

    func openRepo(_ path: String) async { await run(["run", "open-terminal", path], refresh: false) }
}

/// Servizi per i moduli: conferma comune, refresh dopo un'azione, errore nel piede.
extension PanelActions: FeatureHost {
    func applied() async { await refreshContainers() }
    func report(error: String?) { lastError = error }
}
