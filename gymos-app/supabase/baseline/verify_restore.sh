#!/usr/bin/env bash
# Restores the baseline on an empty scratch database and prints object counts.
# Usage: PGHOST=... PGPORT=... PGUSER=postgres bash supabase/baseline/verify_restore.sh
# Never point this at the live project: it creates and drops a database called baseline_check.
set -euo pipefail
cd "$(dirname "$0")"
DB=baseline_check
dropdb --if-exists "$DB"
createdb "$DB"
for f in verify_stub.sql 01_tables.sql 02_policies.sql 03_grants.sql; do
  echo "== $f"
  psql -d "$DB" -v ON_ERROR_STOP=1 -q -f "$f"
done
psql -d "$DB" -At -F ' ' <<'SQL'
select 'tables',   count(*) from pg_tables where schemaname = 'public';
select 'policies', count(*) from pg_policies where schemaname = 'public';
select 'fks',      count(*) from pg_constraint where contype = 'f' and connamespace = 'public'::regnamespace;
select 'indexes',  count(*) from pg_indexes where schemaname = 'public';
select 'rls_on',   count(*) from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r' and relrowsecurity;
SQL
echo "expected: tables 53, policies 110, fks 99, indexes 164, rls_on 53"
dropdb "$DB"
