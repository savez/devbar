# SkillSpector in devbar Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Un tasto nel pannello di devbar apre una finestra che scansiona una skill (cartella, file o URL git) con `skillspector scan --no-llm`, mostra punteggio e conteggio finding e salva il report nel formato scelto; installa SkillSpector su macOS se manca.

**Architecture:** Come le altre aree: azioni bash `devbar run skillspector-*` che emettono JSON validato da `schemas/`, un modello `@Observable` in `DevbarCore`, una finestra SwiftUI in `Devbar`. Installazione con il flusso piano/conferma (`PlanConfirmation`), che apre il terminale. Una sola scansione produce il JSON (per il riepilogo) e il report del formato scelto (`--report`).

**Tech Stack:** bash + jq + bats; Swift (SwiftUI, swift-testing); `uv` e `brew` per l'installazione.

**Spec:** `docs/superpowers/specs/2026-12-04-skillspector-design.md`

## Global Constraints

- Sempre `--no-llm`. Niente Docker/Colima/Kiri, niente chiavi API.
- Formati: `json`, `markdown`, `sarif` (estensioni file: `.json`, `.md`, `.sarif`).
- Installazione: `uv tool install --python 3.13 git+https://github.com/NVIDIA/skillspector.git`; se manca `uv`, prima `brew install uv`. Mai senza conferma.
- Report in `~/Library/Application Support/devbar/skillspector/<slug>-<YYYYmmdd-HHMMSS>.<ext>`.
- URL git accettati solo se iniziano con `https://`, `http://` o `git@`; passati a SkillSpector così come sono.
- Binario cercato nel PATH, poi in `$HOME/.local/bin/skillspector`.
- Devbar legge dal JSON solo `risk_assessment.score`, `risk_assessment.severity`, `risk_assessment.recommendation` e la lunghezza di `issues`.
- Exit di `skillspector scan`: 0 = ok, 1 = rischio sopra soglia (il report è valido), 2 = errore.
- Errori delle azioni: stdout `{"error":"<testo>"}` con rc 2 (come `ProjectInitModel.errorText`). Testi e commenti in italiano come nel resto del repo.
- Lavorare su un branch `feat/skillspector`, non su `main`. Nessuna modifica a CHANGELOG (lo gestisce release-please).

## Review Focus

- Input che inizia con `-` (es. `--help`): mai passato come opzione; rifiutato se non è un percorso esistente.
- Percorso con spazi o apostrofi: la scansione funziona (argomenti sempre quotati).
- URL con schema diverso (`ext::sh -c …`, `file://`, `ssh://`): rifiutato prima di eseguire nulla.
- `skillspector` esce con 1: è un esito valido, non un errore; report e punteggio mostrati.
- `skillspector` esce con 2 o il JSON è illeggibile: errore chiaro; con JSON illeggibile ma exit 0 il report si consegna e punteggio/finding sono `null`.
- `uv` e `brew` assenti entrambi: il piano di installazione fallisce con un errore che lo dice, senza aprire il terminale.

---

### Task 1: Rilevamento e stato (bash)

**Files:**
- Create: `lib/actions/skillspector.sh`
- Create: `tests/skillspector.bats`, `tests/stubs/skillspector`, `tests/stubs/uv` (seguire `tests/stubs/` esistenti e `make_stub` in `tests/helpers.bash`)
- Modify: `bin/devbar` solo se le azioni non vengono già caricate da `lib/actions/*.sh` (verificarlo leggendo come carica `kiri.sh`)

**Interfaces:**
- Produces: `skillspector_bin()` (stampa il percorso, rc 1 se assente); `action_skillspector_status()` emette `{"installed":bool,"uv":bool,"brew":bool}`, rc 0.

- [ ] **Step 1:** Crea il branch: `git switch -c feat/skillspector`.
- [ ] **Step 2: Test che fallisce** in `tests/skillspector.bats` (setup come `tests/colima.bats`): `status: nessun tool` → `devbar run skillspector-status` dà `{"installed":false,"uv":false,"brew":false}`; `status: skillspector in PATH e uv` (stub) → `installed:true,uv:true`; `status: solo in ~/.local/bin` (file eseguibile in `$HOME/.local/bin` di test, non nel PATH) → `installed:true`.
- [ ] **Step 3:** Esegui `bats tests/skillspector.bats`. Atteso: FAIL (azione inesistente).
- [ ] **Step 4:** Implementa `skillspector_bin` (stesso stile di `kiri_bin` in `lib/checks/kiri.sh`) e `action_skillspector_status` in `lib/actions/skillspector.sh`.
- [ ] **Step 5:** Esegui `bats tests/skillspector.bats`. Atteso: PASS.
- [ ] **Step 6:** Commit: `feat(skillspector): rilevamento e stato`.

### Task 2: Installazione (bash)

**Files:**
- Modify: `lib/actions/skillspector.sh`, `tests/skillspector.bats`

**Interfaces:**
- Consumes: `open_in_terminal` (`lib/actions/terminal.sh`), `skillspector_bin`.
- Produces: `action_skillspector_install [--yes [--here]]`.
  - Senza `--yes`: `{"tool":"skillspector","plan":true,"commands":[…]}` con `brew install uv` (solo se `uv` manca) e il comando `uv tool install` dei vincoli. Se mancano sia `uv` sia `brew`: stdout `{"error":…}`, rc 2.
  - `--yes` senza `--here`: apre il terminale con `devbar run skillspector-install --yes --here`, emette `{"tool":"skillspector","terminal":true}` (stessa forma di `action_tool_install` in `lib/ai/ai.sh`).
  - `--yes --here`: esegue i comandi, emette `{"tool":"skillspector","installed":bool}`; fallimento → `{"error":…}`, rc 2.

- [ ] **Step 1: Test che falliscono:** `install: piano con uv presente` (un solo comando, contiene `--python 3.13` e l'URL git); `install: piano senza uv ma con brew` (due comandi, il primo `brew install uv`); `install: né uv né brew` (rc 2, campo `error`); `install --yes` chiama `osascript` (stub) e emette `terminal:true`; `install --yes --here` chiama lo stub `uv` con gli argomenti attesi (`grep` su `uv.calls`).
- [ ] **Step 2:** Esegui `bats tests/skillspector.bats`. Atteso: FAIL sui nuovi test.
- [ ] **Step 3:** Implementa `action_skillspector_install`, riusando la struttura di `action_tool_install`.
- [ ] **Step 4:** Esegui `bats tests/skillspector.bats`. Atteso: PASS.
- [ ] **Step 5:** Commit: `feat(skillspector): installazione con piano e terminale`.

### Task 3: Scansione (bash)

**Files:**
- Modify: `lib/actions/skillspector.sh`, `tests/skillspector.bats`, `tests/stubs/skillspector`

**Interfaces:**
- Consumes: `skillspector_bin`.
- Produces: `action_skillspector_scan <input> <format>` emette `{"input":str,"format":str,"report":str,"score":int|null,"severity":str|null,"recommendation":str|null,"findings":int|null,"exit":int}`; rc 0 anche con `exit` 1. Errori: `{"error":…}`, rc 2.
  - Validazione prima di eseguire: formato in `json|markdown|sarif`; input = percorso esistente (file o cartella, reso assoluto) oppure URL conforme ai vincoli; altrimenti errore. Binario assente → errore `skillspector non installato`.
  - Comando: `skillspector scan <input> --no-llm --format json --output <tmp>/summary.json` più `--report <format>=<file>` se il formato non è `json`; se è `json` il report è copiato dal summary. Cartella report creata se manca; slug dall'ultimo componente di input, ridotto a `[A-Za-z0-9._-]`.
  - Punteggio e conteggio estratti con `jq` dal summary; campi non leggibili → `null`.

- [ ] **Step 1: Test che falliscono** (lo stub `skillspector` scrive un JSON fisso con `risk_assessment` e 2 `issues` nel file di `--output`, un file nel path di `--report`, registra gli argomenti e esce con `STUB_SKILLSPECTOR_RC`): `scan: cartella, formato markdown` (`score` e `findings` corretti, file `.md` esiste, argomenti contengono `--no-llm` e `--report markdown=`); `scan: formato json` (nessun `--report`, file `.json` esiste); `scan: exit 1 è valido` (rc 0, `exit` = 1); `scan: exit 2` (rc 2, `error`); `scan: JSON illeggibile con exit 0` (`score` null, report consegnato); `scan: input --help` rifiutato e stub mai chiamato; `scan: percorso con spazi`; `scan: url ext::sh` e `file://` rifiutati; `scan: https url` passato intatto agli argomenti; `scan: formato xml` rifiutato.
- [ ] **Step 2:** Esegui `bats tests/skillspector.bats`. Atteso: FAIL sui nuovi test.
- [ ] **Step 3:** Implementa `action_skillspector_scan` come descritto.
- [ ] **Step 4:** Esegui `bats tests/skillspector.bats` e `just lint`. Atteso: PASS, shellcheck pulito.
- [ ] **Step 5:** Commit: `feat(skillspector): scansione con report nel formato scelto`.

### Task 4: Schemi e contratto

**Files:**
- Create: `schemas/skillspector-status.schema.json`, `schemas/skillspector-scan.schema.json`
- Modify: `tests/contract-fixtures.sh`, `tests/contract.bats`; fixture generate in `app/Tests/DevbarCoreTests/Fixtures/contract/` (`skillspector-status.json`, `skillspector-scan.json`)

**Interfaces:**
- Consumes: output dei Task 1-3. Piano e terminale dell'installazione usano gli schemi esistenti (`plan.schema.json`, `tool-install.schema.json`): verificare che combacino, altrimenti schema nuovo `skillspector-install`.
- Produces: fixture decodificate dai modelli del Task 5.

- [ ] **Step 1:** Scrivi i due schemi (campi `required` con tipo esatto, nessun campo extra; `score`/`findings`/`severity`/`recommendation` come `["integer","null"]` o `["string","null"]`), aggiungi i comandi a `tests/contract-fixtures.sh` con gli stub e i casi negativi a `tests/contract.bats` come per gli altri schemi.
- [ ] **Step 2:** Esegui `just contract`. Atteso: PASS, fixture generate.
- [ ] **Step 3:** Esegui `just test`. Atteso: tutto PASS.
- [ ] **Step 4:** Commit: `feat(skillspector): schemi e fixture di contratto`.

### Task 5: Modello Swift

**Files:**
- Create: `app/Sources/DevbarCore/Features/SkillSpector/SkillSpectorModel.swift`, `app/Tests/DevbarCoreTests/SkillSpectorModelTests.swift`
- Modify: `app/Sources/DevbarCore/Features/Feature.swift` (`FeatureRegistry.actionSpecs`), `app/Tests/DevbarCoreTests/ContractTests.swift`

**Interfaces:**
- Consumes: `ActionRunning.run(action:)`, `PlanConfirmation`, `ConfirmableAction`, `SectionLocks`, `FeatureActionSpec`; azioni `skillspector-status`, `skillspector-install`, `skillspector-scan`.
- Produces:
  - `public enum ReportFormat: String, CaseIterable, Sendable { case json, markdown, sarif }` con `label` (JSON, Markdown, SARIF).
  - `public struct SkillSpectorStatus: Decodable, Equatable, Sendable { installed: Bool; uv: Bool; brew: Bool }`
  - `public struct SkillSpectorScan: Decodable, Equatable, Sendable { input: String; format: String; report: String; score: Int?; severity: String?; recommendation: String?; findings: Int?; exit: Int }`
  - `@Observable @MainActor public final class SkillSpectorModel`: `init(runner: any ActionRunning, locks: SectionLocks? = nil)`; `var input: String`; `var format: ReportFormat`; `private(set) var status: SkillSpectorStatus?`; `private(set) var phase: Phase` con `enum Phase: Equatable { case idle, scanning, done(SkillSpectorScan), failed(String) }`; `let confirmation: PlanConfirmation`; `func loadStatus() async`; `func requestInstall() async`; `func scan() async`; `static func inputError(_ s: String) -> String?` (nil se valido: URL conforme o percorso non vuoto, qui senza toccare il disco).
  - `public static let actions = FeatureActionSpec(section: "skillspector", verbPrefixes: ["skillspector-"], longVerbs: ["skillspector-scan", "skillspector-install"])` su `SkillSpectorModel`, aggiunto a `FeatureRegistry.actionSpecs`.

- [ ] **Step 1: Test che falliscono** (runner finto come in `AISetupTests.swift`): `loadStatus decodifica la fixture`; `scan con exit 1 va in done` (fixture con `exit` 1); `scan con rc 2 va in failed con il testo di error`; `scan non parte con input vuoto` (phase resta idle, runner mai chiamato); `requestInstall apre il piano con le righe dei comandi`; `inputError rifiuta ext::sh e accetta https://…`; `ContractTests` decodifica le due fixture e ogni campo usato è valorizzato.
- [ ] **Step 2:** Esegui `just app-test`. Atteso: FAIL (tipi inesistenti).
- [ ] **Step 3:** Implementa i tipi e il modello. `scan()` chiama `["run","skillspector-scan",input,format.rawValue]`; `requestInstall()` passa da `confirmation.request` con un `ConfirmableAction` su `["run","skillspector-install"]` (leggere `ProjectInitModel`/`AIToolsModel` per come si costruisce e come si ricarica lo stato dopo la conferma).
- [ ] **Step 4:** Esegui `just app-test`. Atteso: PASS.
- [ ] **Step 5:** Commit: `feat(skillspector): modello e contratto lato app`.

### Task 6: Finestra e tasto

**Files:**
- Create: `app/Sources/Devbar/SkillSpector/SkillSpectorView.swift`
- Modify: `app/Sources/Devbar/AISetup/FolderPicker.swift` (selettore di un file o cartella), `app/Sources/Devbar/DevbarApp.swift` (nuova `Window("SkillSpector", id: WindowID.skillspector)`), il file che definisce `WindowID`, `app/Sources/Devbar/PanelActions.swift` (proprietà `skillspector`, creata come le altre con runner e locks), `app/Sources/Devbar/Panel/FooterBar.swift` (tasto "Scansiona skill" accanto a "Impostazioni", stesso stile, apre la finestra con `openWindow` e `NSApp.activate`), `README.md` e `docs/RIFERIMENTO.md` (una voce ciascuno).

**Interfaces:**
- Consumes: `SkillSpectorModel` del Task 5; `WindowID`; `FolderPicker`.
- Produces: finestra con: campo testo per input + pulsanti "Cartella…" e "File…" che lo riempiono; `Picker` del formato (`ReportFormat.allCases`); pulsante "Scansiona" (disattivato con input vuoto o `phase == .scanning`); stato di scansione; a fine scansione punteggio `n/100`, severità, raccomandazione, numero finding, pulsante "Mostra nel Finder" sul report (`NSWorkspace.shared.activateFileViewerSelecting`); se `status.installed == false` al posto del modulo un invito con pulsante "Installa…" (`requestInstall`) e l'alert di conferma come in `AISetupView`.

- [ ] **Step 1:** Implementa vista, selettore file/cartella, scena, tasto e proprietà in `PanelActions`; carica lo stato all'apertura (`.task { await model.loadStatus() }`).
- [ ] **Step 2:** Esegui `just app-build`. Atteso: build riuscita.
- [ ] **Step 3:** Esegui `just app-test`, `just test`, `just lint`. Atteso: tutto PASS.
- [ ] **Step 4:** Prova manuale con l'app: apri la finestra, scansiona una cartella con `SKILL.md` per ciascun formato, verifica il file in `~/Library/Application Support/devbar/skillspector/`; scansiona un URL https di un repo pubblico; con `skillspector` non installato verifica piano e conferma (fermarsi prima di confermare, a meno che l'utente lo chieda).
- [ ] **Step 5:** Commit: `feat(skillspector): finestra di scansione e tasto nel pannello`.

---

**Self-review:** ogni sezione dello spec ha un task (tasto/finestra: 6; input: 3, 5, 6; formati: 3; installazione: 2, 5, 6; riepilogo: 3, 5, 6; non-obiettivi rispettati). I nomi di azioni, campi JSON e tipi Swift sono gli stessi tra i task 1-6.
