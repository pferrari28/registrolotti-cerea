# Registro lotti · Cerea (base)

Copia del Registro lotti di Pegognaga per lo stabilimento di Cerea, con dati completamente separati
(schema `cerea` nel database). Selettore Stagionatura / Spedizioni / Qualità / Paolo come a Pegognaga.

1. `sql/cerea-1-crea-schema.sql` crea lo schema (poi: Settings → Data API → Exposed schemas → aggiungere `cerea`).
2. Creare gli account `cerea.*@lotti.local` in Authentication, poi `sql/cerea-2-utenti.sql`.
3. Le regole specifiche di Cerea saranno definite insieme a un collega dell'altra sede.
