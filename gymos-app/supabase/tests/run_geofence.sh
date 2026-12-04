#!/usr/bin/env bash
# Runs the geo check-in SQL tests on a throw-away local Postgres (no Supabase needed).
#   PGHOST=/tmp/pgtest PGPORT=5544 PGUSER=postgres bash supabase/tests/run_geofence.sh
# It creates and drops a database called "tg". stub.sql fakes the Supabase roles, auth.uid() and the private helpers;
# stub_ai.sql supplies members and visits (this script adds the two columns the geo function needs on visits).
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
P="psql -v ON_ERROR_STOP=1 -q"
$P -d postgres -c "drop database if exists tg" -c "create database tg" >/dev/null
$P -d tg -f "$HERE/stub.sql" >/dev/null
$P -d tg -f "$HERE/stub_ai.sql" >/dev/null
$P -d tg -c "alter table public.visits add column gym_id uuid, add column out_at timestamptz" >/dev/null
$P -d tg -f "$HERE/../migrations/20261202_geofence.sql" >/dev/null
$P -d tg -f "$HERE/geofence.test.sql"
$P -d postgres -c "drop database tg" >/dev/null
