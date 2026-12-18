-- =====================================================================
-- Registro lotti CEREA · Passo 1: crea lo schema "cerea" (17/12/2026)
--
-- Copia la struttura del registro lotti di Pegognaga (tabelle, funzioni,
-- trigger, vincoli, regole di sicurezza, permessi, aggiornamento in tempo
-- reale) in uno schema separato "cerea". I LOTTI NON SI COPIANO: il registro
-- di Cerea parte vuoto. Si copiano solo le impostazioni di partenza
-- (regole per prodotto, medie peso, impostazioni) e l'utente Paolo (admin),
-- da adattare poi con le regole di Cerea.
--
-- Non tocca nessuna tabella o funzione esistente (Pegognaga, DDT, ecc.).
-- Si può rieseguire senza problemi.
--
-- Supabase → SQL Editor → New query → incolla → Run.
-- Poi, UNA SOLA VOLTA: Project Settings → Data API → "Exposed schemas":
-- aggiungere "cerea" e salvare.
-- =====================================================================

do $cerea$
declare
  dry_run boolean := false;             -- true = prova: fa tutto e poi annulla
  tabelle text[] := array['impostazioni','lotti','ingressi','lotti_cancellati','lotti_storico',
                          'lotti_medie','lotti_regole','lotti_serie','lotti_utenti','lotti_verifiche','lotti_voci'];
  t text; r record; d text; n_f int := 0; n_t int := 0; n_p int := 0; n_g int := 0;
begin
  create schema if not exists cerea;
  grant usage on schema cerea to anon, authenticated, service_role;
  perform set_config('search_path', 'cerea, public', true);
  perform set_config('check_function_bodies', 'off', true);

  -- 1) tabelle (struttura, valori predefiniti, indici, chiavi)
  foreach t in array tabelle loop
    if to_regclass('cerea.' || t) is null then
      execute format('create table cerea.%I (like public.%I including all)', t, t);
    end if;
  end loop;

  -- sequenze proprie (così gli id di Cerea non si mischiano con Pegognaga)
  create sequence if not exists cerea.lotti_cancellati_id_seq;
  create sequence if not exists cerea.lotti_storico_id_seq;
  alter table cerea.lotti_cancellati alter column id set default nextval('cerea.lotti_cancellati_id_seq');
  alter table cerea.lotti_storico    alter column id set default nextval('cerea.lotti_storico_id_seq');
  alter sequence cerea.lotti_cancellati_id_seq owned by cerea.lotti_cancellati.id;
  alter sequence cerea.lotti_storico_id_seq    owned by cerea.lotti_storico.id;

  -- 2) vincoli di chiave esterna
  for r in select c.conname, k.relname tab, pg_get_constraintdef(c.oid) def
           from pg_constraint c join pg_class k on k.oid = c.conrelid join pg_namespace s on s.oid = k.relnamespace
           where s.nspname = 'public' and c.contype = 'f' and k.relname = any(tabelle) loop
    if not exists (select 1 from pg_constraint x where x.conname = r.conname and x.conrelid = ('cerea.' || r.tab)::regclass) then
      execute format('alter table cerea.%I add constraint %I %s', r.tab, r.conname, replace(r.def, 'public.', 'cerea.'));
    end if;
  end loop;

  -- 3) funzioni del registro (tutte tranne DDT, inventario/pegno e altri programmi)
  for r in select p.oid, p.proname from pg_proc p join pg_namespace s on s.oid = p.pronamespace
           where s.nspname = 'public' and p.prokind = 'f'
             and p.proname !~ '^(dp_|lav_|ddt_|metti_in_pegno|rilascia_pegno)' loop
    d := replace(pg_get_functiondef(r.oid), 'public.', 'cerea.');
    execute d;
    execute format('alter function cerea.%I(%s) set search_path = cerea, public',
                   r.proname, pg_get_function_identity_arguments(r.oid));
    execute format('revoke all on function cerea.%I(%s) from public', r.proname, pg_get_function_identity_arguments(r.oid));
    foreach t in array array['anon','authenticated','service_role'] loop
      if has_function_privilege(t, r.oid, 'execute') then
        execute format('grant execute on function cerea.%I(%s) to %I', r.proname, pg_get_function_identity_arguments(r.oid), t);
      end if;
    end loop;
    n_f := n_f + 1;
  end loop;

  -- 4) dati di partenza (NON i lotti): impostazioni, regole, medie peso, utente Paolo
  insert into cerea.impostazioni  select * from public.impostazioni  where not exists (select 1 from cerea.impostazioni);
  insert into cerea.lotti_regole  select * from public.lotti_regole  where not exists (select 1 from cerea.lotti_regole);
  insert into cerea.lotti_medie   select * from public.lotti_medie   where not exists (select 1 from cerea.lotti_medie);
  insert into cerea.lotti_utenti  select * from public.lotti_utenti  where lower(email) = 'admin@lotti.local'
    and not exists (select 1 from cerea.lotti_utenti where lower(email) = 'admin@lotti.local');

  -- 5) trigger
  for r in select tg.tgname, k.relname tab, pg_get_triggerdef(tg.oid) def
           from pg_trigger tg join pg_class k on k.oid = tg.tgrelid join pg_namespace s on s.oid = k.relnamespace
           where s.nspname = 'public' and k.relname = any(tabelle) and not tg.tgisinternal loop
    if not exists (select 1 from pg_trigger x where x.tgname = r.tgname and x.tgrelid = ('cerea.' || r.tab)::regclass) then
      execute replace(replace(r.def, ' ON public.', ' ON cerea.'), 'FUNCTION public.', 'FUNCTION cerea.');
      n_t := n_t + 1;
    end if;
  end loop;

  -- 6) sicurezza a livello di riga (come Pegognaga)
  for r in select k.relname tab, k.relrowsecurity rls, k.relforcerowsecurity frc
           from pg_class k join pg_namespace s on s.oid = k.relnamespace
           where s.nspname = 'public' and k.relname = any(tabelle) loop
    if r.rls then execute format('alter table cerea.%I enable row level security', r.tab); end if;
    if r.frc then execute format('alter table cerea.%I force row level security', r.tab); end if;
  end loop;
  for r in select * from pg_policies where schemaname = 'public' and tablename = any(tabelle) loop
    execute format('drop policy if exists %I on cerea.%I', r.policyname, r.tablename);
    execute format('create policy %I on cerea.%I as %s for %s to %s%s%s', r.policyname, r.tablename, r.permissive, r.cmd,
                   array_to_string(r.roles, ', '),
                   case when r.qual is not null then ' using (' || replace(r.qual, 'public.', 'cerea.') || ')' else '' end,
                   case when r.with_check is not null then ' with check (' || replace(r.with_check, 'public.', 'cerea.') || ')' else '' end);
    n_p := n_p + 1;
  end loop;

  -- 7) permessi sulle tabelle e sulle sequenze
  for r in select distinct table_name, grantee, privilege_type from information_schema.role_table_grants
           where table_schema = 'public' and table_name = any(tabelle) and grantee in ('anon','authenticated','service_role') loop
    execute format('grant %s on cerea.%I to %I', r.privilege_type, r.table_name, r.grantee);
    n_g := n_g + 1;
  end loop;
  grant usage, select on all sequences in schema cerea to authenticated, service_role;

  -- 8) aggiornamento in tempo reale (stesse tabelle di Pegognaga)
  for r in select tablename from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = any(tabelle) loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'cerea' and tablename = r.tablename) then
      execute format('alter publication supabase_realtime add table cerea.%I', r.tablename);
    end if;
  end loop;

  raise notice 'Schema cerea pronto: % funzioni, % trigger, % regole di sicurezza, % permessi', n_f, n_t, n_p, n_g;
  if dry_run then raise exception 'PROVA RIUSCITA (annullata): % funzioni, % trigger, % regole, % permessi', n_f, n_t, n_p, n_g; end if;
end
$cerea$;

notify pgrst, 'reload schema';
