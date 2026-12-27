# Motori di inferenza locali: design

Approvato il 26/12/2026.

## Intento
Installare e rimuovere da AI setup un motore di inferenza locale (Strata o oMLX), capire a cosa serve ciascuno e vedere nel pannello quando gira, con il link alla dashboard.

## Comportamento
- **AI setup**: una riga per motore con badge, vantaggi, stato e pulsanti. Piano, conferma, poi terminale.
- **Installazione**: oMLX con `brew` (formula `jundot/omlx/omlx`), Strata con l'`install.sh` ufficiale via `curl`.
- **Rimozione in due azioni separate**: "Rimuovi motore" lascia i modelli; "Rimuovi modelli" cancella solo le cartelle predefinite, a motore spento, in modo definitivo.
- **Pannello**: riga per ogni motore installato, con Avvia/Ferma (richiesta del 27/12/2026: come colima e kiri). Dashboard: Strata `/api-monitor` (o la pagina principale se è spento), oMLX `/admin/dashboard`.

## Scelte
- Lo stato sta in `engines-status`, fuori da `check all`: quello gira di rado e "in avvio" sarebbe vecchio. Si rilegge ogni 5 secondi solo con pannello o AI setup aperti.
- Le cartelle di modelli scelte dall'utente, i link e la cache di Hugging Face non si toccano: possono servire ad altri programmi.
- L'icona nella barra dei menu resta fissa.

## Non-obiettivi
Gestione dei singoli modelli.
