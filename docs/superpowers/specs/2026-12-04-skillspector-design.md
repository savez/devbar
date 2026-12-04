# SkillSpector in devbar: design

## Intento
Prima di installare una skill per agenti AI, l'utente la scansiona con [NVIDIA SkillSpector](https://github.com/NVIDIA/SkillSpector) direttamente da devbar. Domanda a cui risponde: "questa skill è sicura da installare?".

## Obiettivi
- Tasto in devbar che apre una finestra di scansione.
- Input: cartella, file skill (`SKILL.md` o zip) oppure URL di repo git.
- Scelta del formato del report: JSON, Markdown, SARIF.
- Se `skillspector` manca, installazione dalla stessa finestra, con il flusso piano/conferma già in uso.
- Esito sintetico in finestra: punteggio di rischio 0-100 e numero di finding.

## Non-obiettivi
- Niente Docker, né Colima né Kiri (scartati dall'utente).
- Niente analisi LLM: sempre `--no-llm`, nessuna gestione di provider o API key.
- Niente elenco dettagliato dei finding in finestra (possibile estensione futura, "opzione C").
- Niente scansione ricorsiva di collezioni di skill.

## Anti-obiettivi
- Installare qualcosa senza conferma esplicita.
- Eseguire o installare la skill scansionata: devbar la sola legge, la scansione è l'unica azione.
- Dipendere dallo schema completo del report di SkillSpector: devbar legge solo punteggio e conteggio.

## Vincoli
- Architettura esistente: guscio Swift sopra la CLI bash (`bin/devbar`, `lib/actions/*.sh`), output JSON validati da `schemas/*.json`, test bats; logica Swift in `DevbarCore`, vista in `Devbar`.
- SkillSpector richiede Python 3.12 o 3.13 (`yara-python` senza wheel per 3.14+).
- Licenza del progetto GPLv3; SkillSpector è Apache 2.0 e viene solo invocato, non incluso.

## Approcci considerati
- A. Solo Terminal con `skillspector scan`: minimo, ma senza UI né scelta formato.
- **B. Finestra nativa a modulo (scelto).** Segue il pattern Kiri/Colima.
- C. Come B più lista dei finding: UI migliore, ma accoppia devbar allo schema del report; rimandato.

## Design (scelte dell'utente)
- Una sola scansione: `skillspector scan <input> --no-llm --format json --output <tmp>.json --report <formato>=<file>`. I report extra non rilanciano l'analisi. Se il formato scelto è JSON, basta `--output`.
- Devbar legge dal JSON punteggio e conteggio finding; il file del formato scelto è il report consegnato, con "Mostra nel Finder".
- Installazione: `uv tool install --python 3.13 git+https://github.com/NVIDIA/skillspector.git`; se manca `uv`, prima `brew install uv`. Passa dal flusso piano/conferma (`PlanConfirmation`).

## Scelte mie (da verificare)
- Report salvati in `~/Library/Application Support/devbar/skillspector/`, nome `<input>-<data>.<estensione>`.
- L'URL git va passato a SkillSpector così com'è (clona lui); devbar valida solo che sia `http(s)://` o `git@`.
- Il binario si cerca nel PATH e in `~/.local/bin` (dove `uv tool` installa), come già fa `kiri_bin`.
- Versione minima 2.13.9: `scan --report FORMATO=PERCORSO` esiste solo da lì (la 2.12.0 fallisce con "No such option '--report'"). L'installazione è fissata al tag `v2.13.9` (`git+https://github.com/NVIDIA/skillspector.git@v2.13.9`, con `--force` se è già presente una versione più vecchia), mai a HEAD. `skillspector-status` riporta `version` e `outdated`; se vecchia, la finestra invita ad aggiornare con lo stesso flusso piano/conferma.
- Nuove parti: `lib/actions/skillspector.sh` (il rilevamento passa da `run skillspector-status`, non da `lib/checks`), schema JSON, `Features/SkillSpector` in `DevbarCore` e finestra in `Devbar`, test bats e Swift sui fixture (pochi, mirati).
- Input non valido (percorso inesistente, URL malformato): errore chiaro, nessuna esecuzione.
- Dettagli di layout della finestra: al builder, seguendo AI Setup.

## Al builder
Nomi esatti di azioni e chiavi JSON, forma dell'errore, layout, posizione del tasto nel pannello.
