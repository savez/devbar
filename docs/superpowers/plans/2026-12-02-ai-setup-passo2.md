# AI setup, passo 2: area progetto, AGENTS.md e symlink

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (scelto dall'utente per il passo 1, stesso metodo). Steps use checkbox (`- [ ]`) syntax.

**Goal:** Nella finestra "AI setup" l'utente sceglie un progetto, vede cosa non è a posto per il risparmio token e lo corregge; `project-apply` scrive anche un `AGENTS.md` con le regole tokensave e, per Claude Code, il symlink `CLAUDE.md -> AGENTS.md`.

**Architecture:** `lib/project.sh` guadagna un quinto check `agents` e il relativo passo di apply, guidati da una sola funzione di piano (`_proj_agents_plan`) usata da status e apply. Il testo delle regole vive in `lib/project/tokensave-rule.md` (anche per il blocco globale di `tokensave.sh`). La vista "Init progetto" diventa una sezione di `AISetupView`; la finestra a parte sparisce.

**Tech Stack:** bash + jq + bats, Swift/SwiftUI/swift-testing, shellcheck.

**Spec:** `docs/superpowers/specs/2026-12-02-ai-setup-design.md` (passo 2 di 3).

## Global Constraints

- Italiano ovunque. Scritture su file altrui via `devbar_write_file`/`inject_block`/`journal_before`.
- Mai perdere contenuto: `CLAUDE.md` reale si sostituisce col symlink solo dopo `journal_before` (backup) e solo se il contenuto è in `AGENTS.md`.
- Si scrive solo se tokensave è attivo nel progetto (binario presente o `.tokensave/` esistente) e solo con `project-apply --yes` ("Correggi" nella UI).
- Il symlink `CLAUDE.md` solo se `claude` è in `config.harnesses`.
- Marcatori del blocco: `<!-- devbar:tokensave:begin -->` / `<!-- devbar:tokensave:end -->`; il blocco si sostituisce, mai si duplica.
- Verifica: `just lint`, `bats tests`, `just app-test`, `just app-build`. Il test bats 197 (deriva fixture advisories per data) è rosso da prima.

## Review Focus

- Matrice `AGENTS.md`/`CLAUDE.md` (spec "Regole di dettaglio"): nessun contenuto perso in nessun caso. Task 1 e 2.
- `project-apply --yes` due volte: la seconda non scrive nulla. Task 2.
- Symlink verso altro, `AGENTS.md` symlink, file diversi: segnalati, mai toccati. Task 1 e 2.
- Nessun harness `claude` in config: nessuna azione su `CLAUDE.md`. Task 1.

---

### Task 1: template, check `agents`, contratto

**Files:**
- Create: `lib/project/tokensave-rule.md` (le tre righe "Gestione Contesto e TokenSave" già in `~/.claude/CLAUDE.md` del blocco globale)
- Modify: `lib/project.sh` (`_proj_agents_plan`, `_proj_check_agents`, `_proj_status_json`), `lib/ai/tokensave.sh` (`_tokensave_claude_rules` legge il template), `schemas/project-status.schema.json` (5 check, aggiunge `agents`), `tests/contract-fixtures.sh` se serve, fixture `app/Tests/DevbarCoreTests/Fixtures/contract/project-status.json`
- Test: `tests/project.bats`

**Interfaces:**
- Produces: `_proj_agents_plan <root>` stampa una azione per riga fra `create`, `migrate` (AGENTS assente, CLAUDE reale), `refresh` (blocco assente o vecchio in AGENTS.md reale), `link` (CLAUDE assente), `link-replace` (CLAUDE reale identico ad AGENTS.md); più righe `note: <testo>` per ciò che non si tocca (AGENTS symlink, CLAUDE symlink altrove, file diversi). Nessuna riga = tutto a posto. Tokensave non attivo → nessuna riga e check ok. `_proj_check_agents <root>` → JSON `{tool:"agents", ok, detail, willWrite}` (willWrite: `AGENTS.md` e/o `CLAUDE.md`). `_proj_status_json` ora ha 5 check: rtk, caveman, tokensave, tokeneconomizer, agents.

- [ ] **Step 1: test (RED)** in `tests/project.bats`: l'ordine dei check diventa `rtk,caveman,tokensave,tokeneconomizer,agents` (aggiornare il test esistente da 4 a 5); repo vuoto con tokensave stub → `agents` non ok, willWrite `AGENTS.md`; nessun claude in config → willWrite senza `CLAUDE.md`; con `{"harnesses":["claude"]}` e `CLAUDE.md` reale → willWrite `AGENTS.md CLAUDE.md`; `AGENTS.md` con blocco aggiornato e `CLAUDE.md` symlink ad `AGENTS.md` → ok; `CLAUDE.md` symlink altrove e file diversi → `ok:false`? no: si segnalano nel `detail`, willWrite vuoto per quel file; tokensave non installato e senza `.tokensave/` → ok, willWrite vuoto.
- [ ] **Step 2:** eseguire `bats tests/project.bats` e vedere fallire.
- [ ] **Step 3:** implementare template, funzioni, check; `tokensave.sh` legge il template invece del testo inline.
- [ ] **Step 4:** aggiornare schema e fixture (`just contract`, poi ripristinare con `git checkout` le fixture advisories che la data riscrive); `bats tests/project.bats tests/ai-rtk-tokensave.bats` verdi; `just app-test` per le fixture Swift.
- [ ] **Step 5: commit** `feat(project): check agents (AGENTS.md e symlink CLAUDE.md)`.

### Task 2: apply del passo agents

**Files:** Modify `lib/project.sh` (`action_project_apply`: passo agents PRIMA delle scritture caveman); Test `tests/project.bats`.

**Interfaces:** Consumes `_proj_agents_plan`, `inject_block`, `remove_block`, `journal_before`.

- [ ] **Step 1: test (RED)** uno per riga della matrice: (a) niente file → `AGENTS.md` col blocco, `CLAUDE.md` symlink (claude in config); (b) `CLAUDE.md` reale senza AGENTS → `AGENTS.md` = blocco + contenuto originale, `CLAUDE.md` symlink, originale nel journal (`devbar journal`/directory del journal contiene il backup); (c) AGENTS presente senza blocco → blocco aggiunto, testo utente intatto; (d) due file identici → CLAUDE diventa symlink; (e) file diversi → nessuna modifica, `detail` lo dice; (f) CLAUDE symlink altrove → intatto; (g) claude non in config → solo AGENTS; (h) `CLAUDE.md` che contiene già il blocco → non si duplica in AGENTS; (i) due `--yes` di fila → la seconda non cambia nulla (`git status` uguale).
- [ ] **Step 2:** eseguire e vedere fallire.
- [ ] **Step 3:** implementare il passo, azione per azione dal piano; `migrate`: scrivere `AGENTS.md`, poi `journal_before CLAUDE.md`, `rm`, `ln -s AGENTS.md CLAUDE.md`.
- [ ] **Step 4:** `bats tests` interi e `just lint`.
- [ ] **Step 5: commit** `feat(project): project-apply scrive AGENTS.md e il symlink CLAUDE.md`.

### Task 3: sezione Progetto in "AI setup"

**Files:** Create `app/Sources/Devbar/AISetup/ProjectSection.swift`; Modify `app/Sources/Devbar/AISetup/AISetupView.swift` (sezione "Progetto" al posto del pulsante), `app/Sources/Devbar/DevbarApp.swift` (via `Window("Init progetto")`), `app/Sources/Devbar/Panel/Components.swift` (via `WindowID.initProject`), delete `app/Sources/Devbar/AISetup/ProjectInitView.swift`; Modify `docs/RIFERIMENTO.md`, `README.md`.

**Interfaces:** Consumes `ProjectInitModel` (`repos`, `selected`, `rows`, `willWrite`, `canApply`, `requestApply`, `confirmApply`, `confirmation`, `loading`, `error`, `loadRepos`, `select`), `FolderPicker.choose`. Produces `struct ProjectSection: View { let model: ProjectInitModel }`.

- [ ] **Step 1:** vista: menu dei repo e "Scegli cartella…", per riga pallino verde/arancione con `detail`, elenco `willWrite` in monospace, pulsante "Correggi" (`requestApply`), dialogo di conferma come in `ProjectInitView` ("Verranno creati o modificati:"). Righe non ok in evidenza con il testo "da correggere".
- [ ] **Step 2:** cablare in `AISetupView` (`.task` carica `projectInit.loadRepos()`), togliere finestra, id e vista vecchia.
- [ ] **Step 3:** `just app-test && just app-build`.
- [ ] **Step 4:** docs; commit `feat(ai-setup): area progetto nella finestra AI setup`.
