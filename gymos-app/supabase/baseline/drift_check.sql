-- GymOS drift check. Read-only. Paste into the Supabase SQL editor (or run with psql) on the live project.
-- Each row compares a fingerprint of the live schema with the value recorded when the baseline was verified.
--   status OK     = unchanged since the baseline
--   status DRIFT  = something changed outside the repo. Find out WHO and WHAT before anything else:
--                   the dashboard SQL editor writes to the postgres log (Logs > Postgres, search the table or policy name).
--   always_true_policies must be 0. A permissive "using (true)" policy turns tenant isolation off (it happened on
--   2026-11-29 23:28 IST from a dashboard session; fixed by migrations/20261130_drop_open_tenant_policies.sql).
-- Fingerprints are md5 over sorted text, so they say "changed", not "what changed". To see what, dump the category
-- (README.md, "When a row says DRIFT") and diff it against 01/02/03_*.sql.
-- After a DELIBERATE migration: run this, review, then replace the expected values below in the same commit.
-- Scope: the 53 GymOS tables. The five tables tenants, staff, attendance, gym_packages, notifications are not part of
-- GymOS (created from the dashboard on 2026-11-29, empty, no API grants) and are excluded on purpose.
-- Expected values recorded 2026-12-03 on Postgres 17.6 (after migration 20261202_geofence).
-- On Postgres older than 17 the constraints row differs by one text-only parenthesis (ai_actions_message_chk).

with t as (
  select c.oid, c.relname
  from pg_class c
  where c.relnamespace = 'public'::regnamespace and c.relkind = 'r'
    and c.relname not in ('tenants', 'staff', 'attendance', 'gym_packages', 'notifications')
),
actual as (
  select 'columns' k, count(*)::text n,
         md5(string_agg(t.relname||'.'||a.attname||':'||format_type(a.atttypid, a.atttypmod)||':'||a.attnotnull::text||':'||coalesce(pg_get_expr(d.adbin, d.adrelid), '')||':'||a.attidentity::text,
                        E'\n' order by t.relname collate "C", a.attnum)) h
  from t join pg_attribute a on a.attrelid = t.oid and a.attnum > 0 and not a.attisdropped
         left join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
  union all
  select 'constraints', count(*)::text,
         md5(string_agg(t.relname||'.'||co.conname||':'||pg_get_constraintdef(co.oid), E'\n' order by t.relname collate "C", co.conname collate "C"))
  from t join pg_constraint co on co.conrelid = t.oid
  union all
  select 'indexes', count(*)::text,
         md5(string_agg(i.indexdef, E'\n' order by i.tablename collate "C", i.indexname collate "C"))
  from pg_indexes i join t on t.relname = i.tablename where i.schemaname = 'public'
  union all
  select 'policies', count(*)::text,
         md5(string_agg(p.tablename||'.'||p.policyname||':'||p.cmd||':'||array_to_string(p.roles, ',')||':'||coalesce(p.qual, '')||':'||coalesce(p.with_check, ''),
                        E'\n' order by p.tablename collate "C", p.policyname collate "C"))
  from pg_policies p join t on t.relname = p.tablename where p.schemaname = 'public'
  union all
  select 'rls', count(*)::text,
         md5(string_agg(c.relname||':'||c.relrowsecurity::text||':'||c.relforcerowsecurity::text, E'\n' order by c.relname collate "C"))
  from pg_class c join t on t.oid = c.oid
  union all
  select 'grants', count(*)::text,
         md5(string_agg(g.table_name||':'||g.grantee||':'||g.privilege_type, E'\n' order by g.table_name collate "C", g.grantee, g.privilege_type))
  from information_schema.role_table_grants g join t on t.relname = g.table_name
  where g.table_schema = 'public' and g.grantee in ('anon', 'authenticated')
  union all
  select 'functions', count(*)::text,
         md5(string_agg(p.oid::regprocedure::text||':'||p.prosecdef::text||':'||coalesce(array_to_string(p.proconfig, ','), '')||':'||md5(p.prosrc),
                        E'\n' order by p.oid::regprocedure::text collate "C"))
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname in ('public', 'private') and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
  union all
  select 'function_acl', count(*)::text,
         md5(string_agg(p.oid::regprocedure::text||':'||coalesce(p.proacl::text, 'default'), E'\n' order by p.oid::regprocedure::text collate "C"))
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname in ('public', 'private') and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
  union all
  select 'triggers', count(*)::text,
         md5(string_agg(tg.tgrelid::regclass::text||':'||tg.tgname||':'||pg_get_triggerdef(tg.oid), E'\n' order by tg.tgrelid::regclass::text collate "C", tg.tgname collate "C"))
  from pg_trigger tg join pg_class c on c.oid = tg.tgrelid
  where not tg.tgisinternal and c.relnamespace = 'public'::regnamespace
    and c.relname not in ('tenants', 'staff', 'attendance', 'gym_packages', 'notifications')
  union all
  -- names and schedules only: the command text of a cron job can embed credentials and is never read here
  select 'cron_jobs', count(*)::text, md5(string_agg(jobname||':'||schedule, E'\n' order by jobname collate "C"))
  from cron.job
  union all
  select 'column_acl', count(*)::text,
         md5(string_agg(c.relname||'.'||a.attname||':'||a.attacl::text, E'\n' order by c.relname collate "C", a.attname collate "C"))
  from pg_attribute a join pg_class c on c.oid = a.attrelid
  where c.relnamespace = 'public'::regnamespace and a.attacl is not null
  union all
  select 'always_true_policies', count(*)::text, ''
  from pg_policies where schemaname = 'public' and (qual = 'true' or with_check = 'true')
  union all
  -- the guard from migrations/20261201_guard_against_open_policies.sql: must exist and be enabled ('O')
  select 'guard_event_trigger', count(*)::text, ''
  from pg_event_trigger where evtname = 'gymos_block_open_policy' and evtenabled = 'O'
),
expected(k, n, h) as (values
  ('columns',              '509', '541b5290ee30d49b2d0a00764fd9b7a6'),
  ('constraints',          '367', '62d831cb3f1f3dac73e03b275227fc36'),
  ('indexes',              '164', 'cc8520b9d85507d1ade6508ce2661400'),
  ('policies',             '110', 'abc0a5cd0bcaa08e1740b30c5218b147'),
  ('rls',                  '53',  'e4ac882920afc8644aa0c2f44e8c8222'),
  ('grants',               '109', 'bdb85ec8feba9e37421d82d1ca770b50'),
  ('functions',            '137', 'dfa5ab5c7ca02513055a037e8897aa15'),
  ('function_acl',         '137', '1d65cda17fa85a986e140244fb5c0b93'),
  ('triggers',             '25',  '38bdd06e46ed9f5e2e820b4ba03aca73'),
  ('cron_jobs',            '8',   'f27d555a32b8f009a66f665df3468ea9'),
  ('column_acl',           '2',   '6612c654c9abf03b77c760c5efe181dd'),
  ('always_true_policies', '0',   ''),
  ('guard_event_trigger',  '1',   '')
)
select e.k as category, e.n as expected_count, a.n as actual_count,
       case when a.n = e.n and a.h = e.h then 'OK' else 'DRIFT' end as status
from expected e left join actual a using (k)
order by (case when a.n = e.n and a.h = e.h then 1 else 0 end), e.k;
