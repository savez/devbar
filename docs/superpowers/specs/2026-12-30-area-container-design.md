# Area Container (colima e Kiri)

**Perché.** Le schermate colima e kiri erano quasi vuote e scomode; con Kiri 0.3.4 dicevano "Nessun container attivo" anche con container accesi.

**Obiettivo.** Una sola voce "Container" nei Dettagli: per ogni motore stato, CPU e RAM; sotto, i container raggruppati per progetto compose, anche spenti, con porte, Log e Avvia/Ferma. Nel pannello ogni motore mostra container accesi e RAM, e un clic sulla riga apre il dettaglio.

**Approcci valutati.** Area unica (scelta: niente schermate vuote); due schermate separate (quella del motore non usato resta vuota); aprire solo l'app (colima non ne ha una).

**Decisioni.**
- Kiri: sveglio si legge da `awake`, non dal testo di `state` (0.3.0 dice `awake`, 0.3.4 `running`).
- colima: docker punta sempre al socket del profilo, mai al contesto attivo (che può essere quello di Kiri).
- Consumi: somma dei container, sul totale della VM. Riletti ogni 3 s con l'area aperta, una volta all'apertura del pannello, rilanciando solo `check colima` e `check kiri`.
- Kiri senza container accesi: nessun comando docker (terrebbe sveglia la VM). Restano visibili quelli già letti; altrimenti si dice quanti sono spenti.
- Porte dei database: testo, non link. Colore solo per lo stato, barre solo per i consumi.

**Non obiettivi.** Immagini, volumi, reti (c'è Kiri); restyling delle altre schermate (dopo, con lo stesso stile).

**Verifica.** bats per i due check e le azioni, test Swift per il modello, istantanee per la grafica.
