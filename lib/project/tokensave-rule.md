## Gestione Contesto e TokenSave
- Per esplorare file e codice usa sempre gli strumenti MCP `tokensave` al posto del tool `Read` nativo, tranne quando devi modificare righe specifiche con `Edit`.
- Prima di leggere un file intero con `tokensave_read`, usa sempre `tokensave_outline` o `tokensave_search` per individuare i simboli rilevanti, poi leggi solo le parti necessarie con `tokensave_body`.
- Usa `tokensave_read` esclusivamente su file piccoli (< 150 righe) o passando sempre un intervallo di righe (`start_line` / `end_line`) mirato.
