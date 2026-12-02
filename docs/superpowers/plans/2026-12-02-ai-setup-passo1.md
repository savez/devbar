# AI setup, passo 1: finestra, strumenti globali, barra in sola lettura

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Spostare il setup degli strumenti di risparmio token dalla barra a una finestra "AI setup" aperta dalle Impostazioni, con interruttori globali (installa/disinstalla con piano di conferma) e scelta degli harness.

**Architecture:** Il motore bash (`lib/ai/*.sh`) guadagna l'azione generica `ai-uninstall`, con una coppia di funzioni per strumento come già per `ai-install`. Il core Swift (`DevbarCore`) sostituisce `AISetupModel` (uno strumento alla volta) con `AIToolsModel` (quattro strumenti, stato aggregato per interruttore). Una nuova vista sostituisce `HarnessPicker`; le Impostazioni tengono solo un pulsante; il pannello perde la riga AI setup e la riga caveman diventa sola lettura.

**Tech Stack:** bash + jq + bats (motore), Swift 5 / SwiftUI / swift-testing (app), shellcheck.

**Spec:** `docs/superpowers/specs/2026-12-02-ai-setup-design.md` (passo 1 di 3; i passi 2 e 3 hanno piani a parte).

## Global Constraints

- Testi, commenti ed errori in italiano.
- Ogni scrittura su file di altri programmi passa dal registro (`journal_before` / `devbar_write_file` / `inject_block`).
- Si disinstalla un harness alla volta e solo gli harness scelti (`config.harnesses`); mai `tokensave uninstall` senza `--agent`.
- `tokensave uninstall` si lancia sempre con `--keep-git-hooks` (scelta mia: gli hook git globali servono ai progetti); il piano lo scrive.
- I piani sono solo testo: la UI non esegue mai i comandi che mostra (`PlanConfirmation`).
- Caveman: l'interruttore è il cambio di modalità (`caveman-mode`); nessuna disinstallazione.
- Deselezionare un harness non disinstalla nulla.
- Comandi di verifica: `just lint`, `bats tests`, `just app-test`, `just app-build`.
- Commit convenzionali (`feat(ai-setup): …`), un commit per task.

## Review Focus

- Interruttore su "parziale" (strumento solo in alcuni harness scelti): "Acceso" installa solo i mancanti, "Spento" disinstalla solo gli installati. Test nel task 5.
- Nessun harness scelto: gli interruttori sono disabilitati con una nota, nessun piano vuoto. Task 5.
- `ai-uninstall` con harness non supportato o strumento assente: rc 2, nessuna modifica. Task 1.
- Config rotta (`SettingsModel.configError`) con la finestra aperta: nessuna scrittura senza conferma, come oggi. Task 7.
- Piano che dichiara i limiti noti (`~/.claude.json` non annullabile, TokenEconomizer non annullabile da devbar, hook git). Task 2, 3, 4.

---

### Task 1: azione `ai-uninstall` (dispatch generico)

**Files:**
- Modify: `lib/ai/ai.sh` (nuova `action_ai_uninstall` accanto a `action_ai_install`, e riga d'interfaccia nel commento di testa)
- Test: `tests/ai-uninstall.bats` (nuovo; stesso schema di `tests/ai-rtk-tokensave.bats`, `setup_env`, `make_stub`)

**Interfaces:**
- Consumes: `_ai_tool_valid`, `_ai_harness_valid`, `_ai_fn`, `_ai_error`, `action_ai_status` (da `ai.sh`).
- Produces: `devbar run ai-uninstall <tool> <harness>... [--yes]`. Senza `--yes`: `{"tool":…,"plan":true,"commands":[…]}`. Con `--yes`: esegue, poi stampa `action_ai_status <tool>`. Interfaccia per strumento: `ai_<t>_uninstall_cmds <harness>...` (righe del piano) e `ai_<t>_uninstall <harness>...` (rc != 0 = errore). Uno strumento senza `uninstall_cmds` dà rc 2 "disinstallazione non disponibile per: <tool>". Non modifica `config.harnesses`.

- [ ] **Step 1: scrivere i test** in `tests/ai-uninstall.bats`: (a) `ai-uninstall rtk claude` senza `--yes` stampa il piano e non esegue (`rtk.calls` assente); (b) tool sconosciuto, harness non valido e harness non supportato danno rc 2 con `.status == "error"`; (c) `ai-uninstall caveman claude` dà rc 2 con "disinstallazione non disponibile"; (d) con `--yes` la config `harnesses` resta invariata.
- [ ] **Step 2: eseguire** `bats tests/ai-uninstall.bats` e verificare che falliscano ("azione sconosciuta").
- [ ] **Step 3: implementare `action_ai_uninstall`** in `lib/ai/ai.sh` ricalcando `action_ai_install`: stessa validazione e stesso formato del piano; con `--yes` controlla `installed`, esegue `ai_<t>_uninstall "${harnesses[@]}" >&2`, rc != 0 → `_ai_error "disinstallazione $tool fallita (rc $rc)"`, poi `action_ai_status "$tool"`.
- [ ] **Step 4: eseguire** `bats tests/ai-uninstall.bats` (i test (a) e (d) useranno gli strumenti dei task 2-4: qui si provano con uno stub di funzioni definito nel test; gli stub dei tool reali arrivano dopo).
- [ ] **Step 5: commit** `feat(ai-setup): azione ai-uninstall generica`.

### Task 2: disinstallazione RTK

**Files:**
- Modify: `lib/ai/rtk.sh` (nuove `ai_rtk_uninstall_cmds`, `ai_rtk_uninstall`)
- Test: `tests/ai-uninstall.bats` (casi rtk; stub `rtk` e `STUB_RTK_FIXTURE` come in `ai-rtk-tokensave.bats`)

**Interfaces:**
- Consumes: `_rtk_init_paths <harness>` (file da registrare), `journal_before`, `_rtk_setup_copilot` (per il verso inverso sul copilot).
- Produces: per `claude` `rtk init -g --uninstall`, `opencode` `rtk init -g --opencode --uninstall` (e rimozione di `~/.config/opencode/plugins/rtk.ts` se è quello di devbar), `cursor` `rtk init -g --agent cursor --uninstall`, `copilot` rimozione del blocco `<!-- BEGIN RTK MANAGED BLOCK -->…END` da `~/.copilot/copilot-instructions.md` e di `~/.local/bin/rtk-run` (le stesse due cose che `_rtk_setup_copilot` scrive). Il piano di `opencode`/`copilot` elenca anche i file toccati. Prima di scrivere, `journal_before` sui percorsi noti.

- [ ] **Step 1: test** rtk: piano per ciascun harness (`claude`, `opencode`, `cursor`, `copilot`) con la riga attesa; con `--yes` per `claude` lo stub registra `init -g --uninstall`; con `--yes` per `copilot` il blocco sparisce e il resto del file resta.
- [ ] **Step 2: eseguire** i test e vederli fallire.
- [ ] **Step 3: implementare** le due funzioni; il blocco copilot si toglie con un nuovo helper `remove_block <file> <begin> <end>` in `lib/common.sh` (complementare a `inject_block`, stessa scrittura via `devbar_write_file`, file senza marcatori = nessuna scrittura).
- [ ] **Step 4: eseguire** `bats tests/ai-uninstall.bats tests/common.bats` e `shellcheck`.
- [ ] **Step 5: commit** `feat(ai-setup): disinstallazione RTK per harness`.

### Task 3: disinstallazione tokensave

**Files:**
- Modify: `lib/ai/tokensave.sh` (`ai_tokensave_uninstall_cmds`, `ai_tokensave_uninstall`)
- Test: `tests/ai-uninstall.bats` (stub `tokensave`)

**Interfaces:**
- Consumes: `_tokensave_install_paths`, `_tokensave_unjournaled_paths`, `_TOKENSAVE_CLAUDE_BEGIN/END`, `remove_block` (task 2), `journal_before`.
- Produces: per ogni harness `tokensave uninstall --agent <h> --keep-git-hooks </dev/null`; per `claude` anche la rimozione del blocco devbar da `~/.claude/CLAUDE.md`. Piano: i comandi, la riga "gli hook git globali restano (--keep-git-hooks)", e per `claude` la riga sul `~/.claude.json` non annullabile (come in `ai_tokensave_install_cmds`).

- [ ] **Step 1: test**: il piano per `claude` contiene `tokensave uninstall --agent claude --keep-git-hooks` e la nota su `~/.claude.json`; con `--yes` lo stub registra la chiamata, il blocco `<!-- devbar:tokensave:begin -->` sparisce da `$CLAUDE_CONFIG_DIR/CLAUDE.md` e il resto resta; il piano non contiene mai `uninstall` senza `--agent`.
- [ ] **Step 2: eseguire** e vedere fallire.
- [ ] **Step 3: implementare** le due funzioni (journal prima di scrivere, poi lo stesso ordine dell'install).
- [ ] **Step 4: eseguire** `bats tests/ai-uninstall.bats` e `shellcheck`.
- [ ] **Step 5: commit** `feat(ai-setup): disinstallazione tokensave per harness`.

### Task 4: disinstallazione TokenEconomizer

**Files:**
- Modify: `lib/ai/tokeneconomizer.sh` (`ai_tokeneconomizer_uninstall_cmds`, `ai_tokeneconomizer_uninstall`)
- Test: `tests/ai-uninstall.bats` (stub `claude`, come in `tests/ai-tokeneconomizer.bats`)

**Interfaces:**
- Consumes: `DEVBAR_TE_PLUGIN`, `ai_tokeneconomizer_supports`.
- Produces: per ogni harness `<h> plugin uninstall $DEVBAR_TE_PLUGIN </dev/null`; piano con la riga "questa modifica non si può annullare da devbar" (testo già usato nell'install). Un `plugin uninstall` che fallisce dà rc != 0. Il marketplace aggiunto resta (si dice nel piano).

- [ ] **Step 1: test**: piano per `claude`, harness non supportato rifiutato dal dispatch, `--yes` chiama `claude plugin uninstall <plugin>`; rc del CLI != 0 → `ai-uninstall` rc 2.
- [ ] **Step 2: eseguire** e vedere fallire.
- [ ] **Step 3: implementare** le due funzioni.
- [ ] **Step 4: eseguire** `bats tests` (intera suite, perché toccano `ai.sh`) e `just lint`.
- [ ] **Step 5: contratto**: se `tests/contract.bats` o gli schemi in `schemas/` richiedono l'azione, aggiungere lo schema di `ai-uninstall` (stessa forma di `ai-install`) e lanciare `just contract`.
- [ ] **Step 6: commit** `feat(ai-setup): disinstallazione TokenEconomizer per harness`.

### Task 5: logica pura degli interruttori (Swift)

**Files:**
- Modify: `app/Sources/DevbarCore/AISetupModel.swift` (aggiungere `SwitchState`, `AISetup.switchState`, `AISetup.uninstallAction`, `AISetup.switchActions`)
- Test: `app/Tests/DevbarCoreTests/AISetupTests.swift` (usa `statusJSON`, `decode`, `FakeActions` già presenti)

**Interfaces:**
- Consumes: `AIStatus`, `AIHarnessState` (Models.swift), `ConfirmableAction`.
- Produces:
  - `public enum SwitchState: Equatable, Sendable { case on, partial, off, unavailable }`
  - `AISetup.switchState(status: AIStatus, managed: [String]) -> SwitchState`: considera solo gli harness in `managed` con stato diverso da `unsupported`; nessuno → `.unavailable`; tutti `installed` → `.on`; nessuno `installed` → `.off`; altrimenti `.partial`. `outdated` conta come non installato.
  - `AISetup.uninstallAction(tool: String, harnesses: [String]) -> ConfirmableAction` (titolo "Disinstalla <tool> da <harness…>", args `["run","ai-uninstall",tool] + harnesses`).
  - `AISetup.switchActions(status: AIStatus, managed: [String], turningOn: Bool) -> [ConfirmableAction]`: acceso → `installAction` sui gestiti `missing`/`outdated`; spento → `uninstallAction` sui gestiti `installed`; array vuoto se non c'è nulla da fare.

- [ ] **Step 1: test** `switchStateAllCombinations` (on / partial / off / unavailable, con un harness `unsupported` ignorato e uno non gestito ignorato) e `switchActionsOnlyTouchManagedHarnesses` (parziale: acceso installa solo il mancante, spento disinstalla solo l'installato; mai un harness fuori da `managed`).
- [ ] **Step 2: eseguire** `just app-test` e vedere fallire (simboli non definiti).
- [ ] **Step 3: implementare** i quattro simboli in `enum AISetup`.
- [ ] **Step 4: eseguire** `just app-test`.
- [ ] **Step 5: commit** `feat(ai-setup): stato aggregato degli interruttori`.

### Task 6: `AIToolsModel` al posto di `AISetupModel`

**Files:**
- Modify: `app/Sources/DevbarCore/AISetupModel.swift` (togliere `AISetupModel`, `HarnessRow`, `AISetup.rows`, `needsHarnessChoice`, `preselected` e quanto resta senza riferimenti; tenere `AISetup.tools`, `cliName`, `installAction`, `installsForNewHarness`, `binaryInstallable`)
- Create: `app/Sources/DevbarCore/AIToolsModel.swift`
- Modify: `app/Sources/Devbar/PanelActions.swift` (`aiSetup: AISetupModel` → `aiTools: AIToolsModel`, stesso `locks`, `onApplied` come ora)
- Test: `app/Tests/DevbarCoreTests/AISetupTests.swift` (rimuovere i test di `AISetupModel`/`rows`, aggiungere quelli di `AIToolsModel`)

**Interfaces:**
- Consumes: `AISetup.switchState/switchActions` (task 5), `PlanConfirmation` (`request(title:actions:)`, `confirm() -> Bool`, `busy`, `error`), `ActionRunning`, `DetectResult`, `AIStatus`, `ConfigStore` (harness gestiti).
- Produces:
  - `public struct ToolRow: Equatable, Identifiable, Sendable { id: String; display: String; state: SwitchState; binaryMissing: Bool }` con `id` = nome CLI.
  - `@Observable @MainActor public final class AIToolsModel` con `init(runner: any ActionRunning, configStore: ConfigStore, locks: SectionLocks?)`, `public private(set) var rows: [ToolRow]`, `public private(set) var phase` (idle/loading/ready/failed come ora), `public let confirmation: PlanConfirmation`, `@ObservationIgnored public var onApplied: () async -> Void`, `public var hasManagedHarness: Bool`, `public func load() async` (per `rtk`, `caveman`, `tokensave`, `tokeneconomizer`: `detect` + `ai-status <tool>`, harness gestiti da `config.harnesses`), `public func requestToggle(_ tool: String, on: Bool) async` (piano da `switchActions`; binario mancante e acceso → `tool-install`), `public func confirm() async` (conferma, `onApplied`, `load`). Nessun piano se `switchActions` è vuoto.

- [ ] **Step 1: test** con `FakeActions`: `loadBuildsRowsFromStatus`; `toggleOffPlansUninstallForInstalledManagedHarnesses` (args `["run","ai-uninstall","tokensave","claude"]` nel piano e nessuna chiamata con `--yes` prima di `confirm`); `toggleOnWithMissingBinaryPlansToolInstall`; `noManagedHarnessDisablesSwitches` (`hasManagedHarness == false`, `requestToggle` non chiama il runner).
- [ ] **Step 2: eseguire** `just app-test` e vedere fallire.
- [ ] **Step 3: implementare** `AIToolsModel`; togliere il vecchio modello e aggiornare `PanelActions` (compilare: gli usi nelle viste li sistemano i task 7 e 9).
- [ ] **Step 4: eseguire** `just app-test` (il target di app può non compilare finché i task 7 e 9 non toccano le viste; in quel caso eseguire solo il target `DevbarCoreTests`).
- [ ] **Step 5: commit** `feat(ai-setup): AIToolsModel con piano di installazione e disinstallazione`.

### Task 7: finestra "AI setup"

**Files:**
- Create: `app/Sources/Devbar/AISetup/AISetupView.swift`
- Delete: `app/Sources/Devbar/AISetup/HarnessPicker.swift`
- Modify: `app/Sources/Devbar/DevbarApp.swift` (la `Window("AI setup", id: WindowID.aiSetup)` mostra `AISetupView`), `app/Sources/Devbar/Panel/Components.swift` (nessun cambio a `WindowID`)

**Interfaces:**
- Consumes: `AIToolsModel`, `SettingsModel` (`harnessRows`, `setHarness`, `confirmation`, `confirmInstalls`, `configError`), `CavemanControl` + `CavemanPanel` (menu modalità), `WindowID.initProject`, `ProjectInitModel.loadRepos()`.
- Produces: `struct AISetupView: View` con `init(tools: AIToolsModel, settings: SettingsModel, caveman: CavemanControl, cavemanPanel: CavemanPanel?)` (il pannello caveman lo calcola `DevbarApp` da `PanelModel(all:detect:).caveman`, come fa `PanelView`). Sezioni: **Strumenti globali** (una riga per `ToolRow`: nome, stato "acceso/parziale/spento", interruttore; per caveman l'interruttore resta `CavemanControl.set` col menu delle modalità; "Installa" se il plugin manca; interruttori disabilitati con nota se `!hasManagedHarness`), **Harness** (il blocco "Harness gestiti" tolto da `SettingsView`, con la sua conferma `settings.confirmation`), **Progetto** (pulsante "Init progetto" che apre la finestra esistente e chiama `projectInit.loadRepos()`: segnaposto fino al passo 2). Due `.confirmationDialog`: quello di `tools.confirmation` ("Conferma" → `tools.confirm()`) e quello di `settings.confirmation` come oggi in `SettingsView.swift:98-106`; testo solo lettura. Messaggio d'errore `settings.configError` in cima, come in `SettingsView`.

- [ ] **Step 1: scrivere la vista** seguendo `SettingsView`/`HarnessPicker` per stile (`Form` con `.formStyle(.grouped)`), `.task { await tools.load(); await settings.load() }`, frame minimo 520×560.
- [ ] **Step 2: cablare** in `DevbarApp.swift` e cancellare `HarnessPicker.swift`.
- [ ] **Step 3: verificare** `just app-build` (compila solo dopo il task 8 per le Impostazioni e il 9 per il pannello; fino ad allora basta che gli errori restino in quei file).
- [ ] **Step 4: commit** `feat(ai-setup): finestra AI setup con strumenti globali e harness`.

### Task 8: Impostazioni, solo un pulsante

**Files:**
- Modify: `app/Sources/Devbar/Settings/SettingsView.swift` (togliere la sezione "Harness gestiti", il `.confirmationDialog(model.confirmation…)` dell'install per nuovo harness, aggiungere `Section("AI setup")` con il pulsante "Apri AI setup…" che fa `openWindow(id: WindowID.aiSetup)` e `NSApp.activate(ignoringOtherApps: true)`)

**Interfaces:**
- Consumes: `WindowID.aiSetup`, `@Environment(\.openWindow)`.
- Produces: nessuna API nuova.

- [ ] **Step 1: modificare** la vista come sopra; `SettingsModel` non cambia (`harnessRows`/`setHarness`/`confirmation` li usa la nuova finestra).
- [ ] **Step 2: eseguire** `just app-build`.
- [ ] **Step 3: commit** `feat(ai-setup): le impostazioni aprono la finestra AI setup`.

### Task 9: barra in sola lettura

**Files:**
- Modify: `app/Sources/Devbar/Panel/PanelView.swift` (array `shown`: via la riga AI setup; `CavemanRow` senza interruttore né menu), `app/Sources/Devbar/Panel/Components.swift` (togliere `AISetupRow`, rendere `CavemanRow` sola lettura), `app/Sources/DevbarCore/PanelModel.swift` (togliere `showsAISetup` e `aiTools`), `app/Sources/Devbar/Snapshots.swift` (se usa i simboli tolti)
- Test: `app/Tests/DevbarCoreTests/PanelModelTests.swift` (togliere i due `#expect` su `aiTools`, righe ~143-144; i test di `toggleTarget` restano, sono logica di `CavemanPanel` usata dalla finestra)

**Interfaces:**
- Consumes: `CavemanPanel` (`statusText`, `tone`, `mode`, `version`).
- Produces: `CavemanRow(panel: CavemanPanel)` mostra solo pallino di stato, testo ("attivo", "spento", "plugin disattivato"), modalità e versione; nessun controllo. `AISetupRow` non esiste più; `CavemanControl` non è più creato dal pannello.

- [ ] **Step 1: aggiornare i test** di `PanelModelTests` (rimuovere gli `aiTools`) ed eseguire `just app-test` per vedere l'errore di compilazione dove `aiTools` manca ancora.
- [ ] **Step 2: modificare** modello e viste, ricalcolare l'array `shown` (sei righe) e gli indici `shown[n]`/`line(n)` di conseguenza.
- [ ] **Step 3: eseguire** `just app-test && just app-build`.
- [ ] **Step 4: istantanee**: `just app-snapshots` e controllare a occhio il pannello (nessun pulsante di setup, caveman senza interruttore).
- [ ] **Step 5: commit** `feat(ai-setup): barra in sola lettura, setup solo in AI setup`.

### Task 10: documenti e verifica finale

**Files:**
- Modify: `README.md` (voce "Strumenti AI": dove si trova ora, riga su disinstallazione con piano), `docs/RIFERIMENTO.md` (azione `ai-uninstall <tool> <harness>... [--yes]`), `TASKS.md` se elenca la riga "AI setup" della barra

**Interfaces:** nessuna.

- [ ] **Step 1: aggiornare** i tre file.
- [ ] **Step 2: eseguire** `just lint`, `bats tests`, `just app-test`, `just app-build` e verificare che tutto passi.
- [ ] **Step 3: prova a mano** (indicata nel messaggio finale, non eseguita da noi): aprire Impostazioni → "Apri AI setup…", spegnere un interruttore e controllare che il piano elenchi comandi e limiti; confermare solo dopo averlo letto.
- [ ] **Step 4: commit** `docs(ai-setup): finestra AI setup e ai-uninstall`.
