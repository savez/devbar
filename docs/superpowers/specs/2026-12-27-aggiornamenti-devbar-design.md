# Aggiornamenti di devbar

Approvato il 27/12/2026.

**Perché**: sapere subito che c'è una nuova versione e, volendo, non doverla installare a mano.

**Cosa fa**
- `check devbar` (in `check all`, ogni ora) legge l'ultima release da GitHub. Se lo zip non c'è ancora non la propone.
- `autoUpdate` spento (default): una notifica per versione, con Aggiorna e Changelog. Acceso: installa e notifica a cose fatte, dopo la fine delle azioni in corso.
- Testi delle notifiche in stile nerd. Riga nel pannello come riserva se le notifiche sono negate.
- `self-update`: SHA-256 pubblicato da GitHub, versione dello zip, poi `install.sh` in un gruppo di processi a sé. Se fallisce torna la versione di prima; una versione fallita non si ritenta da sola.

**Approcci**: script proprio (scelto: riusa `install.sh`); Sparkle (scartato: dipendenza, chiavi e appcast da gestire).

**Limite noto**: lo SHA-256 viene dallo stesso account GitHub dello zip, quindi non protegge da un account compromesso. Servirebbe una firma con chiave tenuta fuori da GitHub.

**Non obiettivi**: canali beta, ritorno a versioni precedenti, aggiornamento delle build locali.
