# AI setup: finestra unica, barra in sola lettura

Data: 2026-12-02. Stato: da approvare.

## Intento

La barra di devbar deve solo dare informazioni sui dati, in modo chiaro e pulito. Oggi mescola
lettura e comandi: la riga caveman ha un interruttore e un menu di modalità, la riga "AI setup" ha i
pulsanti per installare gli strumenti e "Init progetto". Tutto il setup dei strumenti di risparmio
token si sposta in una finestra "AI setup" aperta dalle Impostazioni, dove si gestiscono gli
strumenti a livello globale, gli harness e i singoli progetti.

## Obiettivi

- La barra non contiene azioni di setup: niente interruttore caveman, niente riga AI setup.
- Una finestra "AI setup", aperta da un pulsante nelle Impostazioni, con quattro blocchi:
  1. **Strumenti globali**: RTK, caveman, tokensave, TokenEconomizer, ciascuno con interruttore.
  2. **Harness**: la scelta degli harness usati, spostata qui dalle Impostazioni.
  3. **Progetto**: si sceglie un repo, si vede lo stato degli strumenti di risparmio token, si
     segnala ciò che non è a posto e lo si corregge. Per i progetti si scrive un `AGENTS.md` di base
     con le regole tokensave; se Claude Code è tra gli harness, `CLAUDE.md` diventa un symlink a
     `AGENTS.md`.
  4. **Ottimizzazioni**: statusline (solo se Claude Code è tra gli harness) e Code Mode (solo
     Claude Code, globale).
- Spegnere RTK, tokensave o TokenEconomizer è una vera disinstallazione dagli harness scelti, con
  piano di conferma.
- Ogni scrittura su file di altri programmi passa dal registro delle modifiche (`lib/journal.sh`).

## Non obiettivi

- Nessuna statistica o grafico nella finestra: i dati restano nella barra e nei dettagli.
- Nessun cambio al motore di controllo (`check …`) né ai dettagli esistenti.
- Nessuna riscrittura della logica in Swift: gli script in `lib/` restano il motore.
- Code Mode non si attiva a livello di progetto: Claude Code ignora la variabile nei file di
  progetto.

## Anti-obiettivi

- La barra che torna ad avere pulsanti di setup, anche "solo uno".
- Perdere contenuto dell'utente: un `CLAUDE.md` o `AGENTS.md` esistente non va mai sovrascritto
  senza backup nel registro delle modifiche.
- Una disinstallazione che tocca più harness di quelli scelti.

## Vincoli

- Gli strumenti si gestiscono con i loro comandi: `rtk init --uninstall`, `tokensave uninstall
  --agent <harness>`, `<harness> plugin uninstall …` per TokenEconomizer. Senza `--agent`,
  `tokensave uninstall` rimuove tutti gli agenti: va sempre passato un harness.
- `tokensave uninstall` globale rimuove anche gli hook git globali (a meno di `--keep-git-hooks`).
  Il piano lo dichiara.
- `~/.claude.json` non è nel registro (Claude Code lo riscrive a ogni sessione). Per TokenEconomizer
  l'annullamento da devbar non esiste. Il piano di conferma lo scrive in chiaro.
- Code Mode (https://code.claude.com/docs/en/code-mode): variabile
  `CLAUDE_CODE_EXPERIMENTAL_CODE_MODE=1`, da mettere nella chiave `env` di
  `~/.claude/settings.json`. Richiede Claude Code 2.1.323 o successivo, funziona solo nel terminale
  interattivo, una sessione ripresa con `--continue`/`--resume` richiede la variabile ancora
  impostata, è sperimentale e può cambiare o sparire. La finestra lo dice accanto all'interruttore.
- Gli errori sono in italiano, i piani sono solo testo (i comandi non si eseguono dalla UI).

## Approcci considerati

- **A. Finestra "AI setup" separata (scelta).** Riusa modelli e azioni esistenti (`ai-status`,
  `ai-install`, `project-status`, `project-apply`, `caveman-mode`), più tre azioni nuove. Le
  Impostazioni tengono solo un pulsante. Costo basso, logica già testata.
- **B. Schede nella finestra Impostazioni.** Un posto solo, ma la finestra è larga 480 px e
  l'area progetto starebbe stretta. Scartata.
- **C. Riscrittura in Swift senza script.** Perderebbe registro e undo, che vivono negli script, e
  duplicherebbe logica verificata. Scartata.

## Decisioni

Prese con l'utente:
- Approccio A, consegnato in tre passi, ognuno mergiabile da solo.
- Spegnere = disinstallare dagli harness scelti, con piano di conferma.
- Gestione di `CLAUDE.md` nel progetto: se esiste un `CLAUDE.md` vero (non symlink) e `AGENTS.md`
  non esiste, il contenuto di `CLAUDE.md` viene spostato in `AGENTS.md` sotto le regole tokensave,
  l'originale resta come backup nel registro delle modifiche e solo dopo si crea il symlink. Se
  esistono entrambi con contenuto diverso, non si tocca nulla e si segnala.
- La statusline compare solo se `claude` è tra gli harness scelti.
- Code Mode: interruttore globale nella sezione Ottimizzazioni, con link alle docs.

Scelte mie (da correggere):
- Il blocco "Gestione Contesto e TokenSave" già scritto in `~/.claude/CLAUDE.md` dall'installazione
  globale di tokensave resta come regola globale; `AGENTS.md` di progetto contiene lo stesso testo.
- Code Mode si imposta scrivendo `"1"` in `env` di `~/.claude/settings.json`; si spegne rimuovendo
  la chiave (o mettendo `"0"` se è già presente), altre chiavi preservate, scrittura registrata.
- Caveman nella finestra conserva modalità e interruttore attuali (`caveman-mode`); la barra mostra
  solo lo stato.

## Regole di dettaglio

Verificate sul progetto:
- **RTK** si disinstalla con gli stessi flag d'harness dell'installazione più `--uninstall`
  (`rtk init -g --uninstall`, `--opencode`, `--agent cursor`, `--gemini`, `--codex`, `--copilot`,
  come in `_rtk_init_paths` e `ai_rtk_install_cmds`). Un harness alla volta.
- **TokenEconomizer** si disinstalla solo dove `ai_tokeneconomizer_supports` è vero; per gli altri
  harness non compare nulla.
- **Controlli di progetto**: restano i quattro di `lib/project.sh` (rtk, caveman, tokensave con
  indice e hook, TokenEconomizer), più due nuovi: `AGENTS.md` contiene il blocco tokensave;
  `CLAUDE.md` è il symlink giusto (solo se `claude` è tra gli harness).

Scelte mie (da correggere):
- **Interruttori globali.** Acceso = strumento installato in tutti gli harness scelti che lo
  supportano; spento = in nessuno; altrimenti "parziale", con azione "Completa". Acceso su
  parziale o spento esegue `ai-install` sugli harness mancanti. Deselezionare un harness non
  disinstalla nulla: devbar smette di gestirlo e la finestra lo dice.
- **Caveman.** L'interruttore resta il cambio di modalità (`caveman-mode`), con il menu delle
  modalità. Se il plugin manca, la finestra mostra "Installa" (`ai-install caveman`). Non c'è
  disinstallazione di caveman da devbar (non è portata dagli script).
- **`AGENTS.md` / `CLAUDE.md` nel progetto**, scritti solo con l'azione "Correggi" e solo se
  tokensave è tra gli strumenti attivi del progetto. Il testo viene da un template in repo
  (`lib/project/tokensave-rule.md`), non dal file globale. Il blocco usa i marcatori
  `<!-- devbar:tokensave:begin/end -->` e si sostituisce, mai si duplica.
  - Nessun `AGENTS.md` né `CLAUDE.md`: si crea `AGENTS.md` col blocco.
  - `CLAUDE.md` vero, nessun `AGENTS.md`: regola decisa (sposta, backup, poi symlink).
  - `AGENTS.md` presente, `CLAUDE.md` assente: si aggiunge il blocco se manca, poi il symlink.
  - Entrambi identici: `CLAUDE.md` diventa symlink, originale nel registro.
  - Entrambi diversi: nessuna modifica, segnalato.
  - `CLAUDE.md` già symlink a `AGENTS.md`: a posto. Symlink ad altro: segnalato, non toccato.
  - Se `CLAUDE.md` contiene già il blocco, spostandolo non lo si duplica.
  - `claude` non tra gli harness: si scrive solo `AGENTS.md`, nessun symlink.
- **Passo 1 e "Init progetto".** Il passo 1 tiene nella nuova finestra un pulsante "Init progetto"
  che apre la finestra esistente; il passo 2 lo sostituisce con l'area progetto. Nessun buco tra i
  due merge.
- **Code Mode.** Acceso scrive `"1"` in `env` di `~/.claude/settings.json`; spento rimuove la
  chiave (altre chiavi preservate). Lo stato si legge solo da quel file; se la variabile è
  impostata altrove (shell) non è rilevabile e la finestra lo ricorda. `claude` non trovato:
  interruttore disabilitato. Versione sotto 2.1.323: solo avviso, non blocca.
- **Statusline.** Se `claude` viene deselezionato resta installata; la riga scompare dalla finestra
  senza rimozione automatica.

## Passi di consegna

1. **Finestra e globali.** Voce "AI setup…" nelle Impostazioni, finestra con strumenti globali e
   harness (spostati da Impostazioni). Azione `ai-uninstall <tool> <harness>… [--yes]` con piano.
   Barra: via la riga caveman e la riga AI setup.
2. **Progetto.** Selezione repo, stato per strumento con avvisi e correzione, `AGENTS.md` di base
   con regole tokensave, symlink `CLAUDE.md -> AGENTS.md` per Claude Code, secondo la regola sopra.
   Si estende `project-status` e `project-apply`.
3. **Ottimizzazioni.** Statusline condizionata a Claude Code; azione `code-mode <on|off> [--yes]`
   e interruttore con avvisi sui requisiti e link alle docs.

## Lasciato al costruttore

- Aspetto e disposizione della finestra, dimensioni, ordine dei blocchi.
- Come mostrare il piano di disinstallazione (riuso del dialogo di conferma esistente).
- Nome esatto dei campi JSON delle azioni nuove, purché rispettino lo schema in `schemas/`.
- Test: pochi e mirati, come da prassi del progetto.
