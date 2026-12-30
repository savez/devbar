<p align="center">
  <img src="docs/assets/banner.svg" alt="devbar: il Mac di sviluppo sotto controllo, dalla barra dei menu" width="100%">
</p>

<p align="center">
  <strong>Italiano</strong> · <a href="README.en.md">English</a>
</p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-111111?logo=apple&logoColor=white">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white">
  <img alt="Licenza GPLv3" src="https://img.shields.io/badge/licenza-GPLv3-2f6f8f">
  <a href="https://buymeacoffee.com/goeokwihgz"><img alt="Offrimi una birra" src="https://img.shields.io/badge/Offrimi%20una%20birra-FFDD00?logo=buymeacoffee&logoColor=black"></a>
  <a href="https://github.com/sponsors/savez"><img alt="Sponsor" src="https://img.shields.io/badge/Sponsor-%E2%9D%A4-EA4AAA?logo=githubsponsors&logoColor=white"></a>
</p>

**devbar** è una menu bar per macOS che tiene d'occhio il Mac di sviluppo e ti dice quando
c'è qualcosa da sistemare. Un'icona nella barra cambia colore; un clic apre il pannello con
tutto quello che serve, senza aprire il terminale.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/panel-dark.png">
    <img src="docs/assets/panel-light.png" alt="Il pannello di devbar: Homebrew, vulnerabilità, colima, token risparmiati, e caveman" width="380">
  </picture>
</p>

## Perché

Su un Mac di sviluppo le cose si rovinano in silenzio: un pacchetto Homebrew con una
vulnerabilità, colima fermo, un `npm audit` che nessuno lancia, gli strumenti AI da
riconfigurare su ogni harness. devbar le mette in un posto solo, con un numero e un colore, e
per ognuna ti dà il pulsante per sistemarla.

## Cosa fa

| Area | Cosa vedi e cosa puoi fare |
|---|---|
| **Homebrew** | Quanti pacchetti sono da aggiornare; aggiorna tutto o un pacchetto solo. Apre [Cork](https://corkmac.app) se ce l'hai. |
| **Vulnerabilità** | `brew vulns`, `npm audit` e `composer audit` sui repo che scegli tu, una volta al giorno. |
| **Advisory recenti** | Le advisory critiche e alte degli ultimi giorni dal feed di [smzstudio.it/advisories](https://smzstudio.it/advisories/), con ricerca per pacchetto o CVE nei Dettagli. Gli alert CSIRT Italia stanno in una riga a parte e non entrano nel numero. |
| **Container** | colima e Kiri: container per progetto, CPU, RAM, porte e log; avvia e ferma. |
| **Token risparmiati** | RTK, tokensave e l'uso di Claude Code in un colpo d'occhio. |
| **Strumenti AI** | In Impostazioni → AI setup: interruttori globali che installano o disinstallano (con piano di conferma) RTK, caveman, tokensave e la statusline sugli harness che scegli; con Claude Code attivi anche la statusline e Code Mode (ottimizzazione sperimentale, con link alla documentazione) (Claude Code, OpenCode, Copilot…). Nella stessa finestra scegli un progetto, vedi cosa non è a posto (RTK, caveman, tokensave, `AGENTS.md`) e lo correggi: scrive le regole tokensave in `AGENTS.md` e, per Claude Code, il symlink `CLAUDE.md -> AGENTS.md`, senza perdere il contenuto esistente. |
| **Motori di inferenza locali** | In AI setup installi [Strata](https://github.com/Niko1221/Strata) (`curl`) o [oMLX](https://github.com/jundot/omlx) (Homebrew) e rimuovi, separatamente, motore e modelli. Quelli installati compaiono nel pannello: li avvii, li fermi e, se attivi, apri la loro dashboard. Se esce una nuova versione di Strata lo segnala; oMLX è tra i pacchetti Homebrew. |
| **SkillSpector** | Il tasto "Scansiona skill" nel pannello apre una finestra: scegli una cartella, un file o un URL git e ottieni punteggio, severità e finding; il report (JSON, Markdown o SARIF) è in `~/Library/Application Support/devbar/skillspector/`. Sempre senza LLM. Se manca, propone di installarlo (con piano di conferma). |
| **Aggiornamenti di devbar** | Quando esce una release arriva una notifica con changelog e pulsante Aggiorna. In Impostazioni puoi far installare le nuove versioni da sole (spento di default). |
| **Statusline per Claude Code** | Con i minuti che restano alla prompt cache. |
| **Dettagli** | Tabelle ordinabili in una finestra, non liste che si espandono nel menu. |

<p align="center">
  <img src="docs/assets/details-light.png" alt="La finestra Dettagli con la tabella delle vulnerabilità" width="720">
</p>

## Installazione

Serve macOS 14 o successivo e [Homebrew](https://brew.sh) con `jq` (`brew install jq`).

Scarica `devbar-x.y.z.zip` dall'[ultima release](https://github.com/savez/devbar/releases/latest), poi:

```bash
cd "$(mktemp -d)" && unzip ~/Downloads/devbar-X.Y.Z.zip
./install.sh
```

L'icona compare nella barra dei menu e devbar parte da solo a ogni login. Con la GitHub CLI
scarichi e installi in un colpo:

```bash
cd "$(mktemp -d)" && gh release download --repo savez/devbar --pattern 'devbar-*.zip' && unzip -q devbar-*.zip && ./install.sh
```

**Aggiornare**: dal pulsante Aggiorna nella notifica o nel pannello, oppure stessi passi con lo zip della versione nuova. La configurazione in
`~/.config/devbar` non si tocca. **Disinstallare**: `./install.sh uninstall` (la configurazione resta).

L'app è firmata ad-hoc, senza Developer ID né notarizzazione: `install.sh` toglie la
quarantena di macOS dal bundle installato. Scarica lo zip solo dalle release di questo repo.
Se apri `devbar.app` a mano dallo zip, lancia prima `xattr -dr com.apple.quarantine devbar.app`.
Per installare da sorgente vedi [docs/SVILUPPO.md](docs/SVILUPPO.md).

## Primi passi

1. Apri il pannello dall'icona nella barra dei menu.
2. In **Impostazioni** scegli le cartelle dei tuoi repo: `npm audit` e `composer audit`
   girano solo lì dentro.
3. In **Impostazioni, Controlli automatici** scegli ogni quanto controllare le vulnerabilità (di
   default ogni giorno) e gli aggiornamenti Homebrew (di default ogni 6 ore).
4. Facoltativo: in **Strumenti AI** scegli gli harness che usi e installa quello che ti serve.

## Sicurezza prima di tutto

devbar scrive in file che non sono suoi, quindi lo fa con delle regole:

- **Niente senza conferma**: ogni azione che scrive o installa mostra il piano e chiede il via. Unica eccezione, se la accendi tu: l'aggiornamento automatico di devbar.
- **Tutto annullabile**: ogni modifica ai file di altri programmi è registrata con un backup. `devbar undo` la riporta com'era, senza sovrascrivere ciò che nel frattempo ha cambiato un altro programma.
- **Nessun server, nessuna telemetria**: i controlli sono comandi locali. Da solo devbar scarica il feed pubblico delle advisory da smzstudio.it e legge da GitHub le ultime release di devbar e Strata, senza inviare nessun dato (`brew`, `npm` e `composer` fanno le loro).

Per segnalare una vulnerabilità vedi [SECURITY.md](SECURITY.md).

## Da terminale

Il motore si usa anche senza l'app:

```bash
devbar check all          # tutti i controlli, in JSON
devbar check brew-vulns   # un controllo solo
devbar journal            # le modifiche fatte da devbar
devbar undo               # il piano per annullare l'ultima
```

Comandi, chiavi di configurazione e codici di uscita sono in [docs/RIFERIMENTO.md](docs/RIFERIMENTO.md).

## Problemi noti

**L'icona non si vede.** L'icona parte alla destra della barra, vicino alle icone di sistema.
Se l'hai spostata e non la trovi più, riporta la posizione di partenza e riavvia devbar:

```bash
defaults delete it.savez.devbar "NSStatusItem Preferred Position Item-0"
```

**Hidden Bar la nasconde.** Con Hidden Bar 1.13 devbar può sparire quando la barra si
chiude, anche se è impostata su "Visibile". Non c'è ancora una soluzione: se hai idee, scrivi
nelle [issue](https://github.com/savez/devbar/issues).

## Come funziona

Due parti: un **motore** in bash (`bin/devbar` + `lib/`) che stampa JSON, con tutta la
logica dei controlli, e un'**app** SwiftUI (`app/`) che lo lancia e disegna il risultato. Il
motore si prova da solo; l'app non ha logica di controllo.

## Contribuire

Issue e pull request sono benvenute: leggi [CONTRIBUTING.md](CONTRIBUTING.md). Ogni modifica
a `main` passa da una pull request rivista dal maintainer.

## Supporta il progetto

devbar è gratuito. Se ti è utile, puoi [offrirmi una birra](https://buymeacoffee.com/goeokwihgz) o [sponsorizzarmi su GitHub](https://github.com/sponsors/savez); la birra la trovi anche nelle impostazioni dell'app.

## Licenza e origine

GPLv3, vedi [LICENSE](LICENSE).

- La statusline (`statusline/devbar-claude-statusline`) e il setup di caveman e RTK (`lib/ai/`) sono portati da [Sparkdock](https://github.com/sparkfabrik/sparkdock) (SparkFabrik, GPLv3). I file portati hanno l'intestazione con l'origine; non c'è nessuna dipendenza da Sparkdock a runtime.
- La regola `lib/project/caveman-rule.md` (caveman-init) viene dal plugin [caveman](https://github.com/JuliusBrussee/caveman) (Apache-2.0).
