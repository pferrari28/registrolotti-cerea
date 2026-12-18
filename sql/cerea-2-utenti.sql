-- =====================================================================
-- Registro lotti CEREA · Passo 2: utenti (17/12/2026)
--
-- (RIMANDATO: per ora a Cerea c'è solo Paolo) PRIMA: Supabase → Authentication → Users → «Add user» → «Create new user»
-- (Auto Confirm User acceso, password provvisoria) per ciascuno di:
--   cerea.stagionatura@lotti.local
--   cerea.spedizioni@lotti.local
--   cerea.qualita@lotti.local
-- Paolo (admin@lotti.local) è lo stesso account di Pegognaga: già presente.
-- Al primo accesso ogni utente sceglie la sua password definitiva.
--
-- POI: SQL Editor → incolla questo script → Run (rieseguibile).
-- =====================================================================
insert into cerea.lotti_utenti (email, nome, ruolo, magazzino, deve_cambiare_pwd) values
  ('cerea.stagionatura@lotti.local', 'STAGIONATURA', 'operatore', 'STAGIONATURA', true),
  ('cerea.spedizioni@lotti.local',   'SPEDIZIONI',   'operatore', 'SPEDIZIONI',   true),
  ('cerea.qualita@lotti.local',      'Qualità',      'qualita',   null,           true)
on conflict (email) do update set nome = excluded.nome, ruolo = excluded.ruolo, magazzino = excluded.magazzino;
