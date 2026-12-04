# Schema baseline (reconstruction, 2026-11-30)

The repo holds 16 migration files; the live project has 65 applied migrations. About 49 of them were applied straight to
the database and never committed (tenancy core, payment ledger, WhatsApp, POS, payroll, class booking, Razorpay, push,
backend hardening and others). So the migration folder alone cannot rebuild the database. This folder is a
**reconstruction of the live structure**, written from the catalog, to close most of that gap and to make drift visible.

## What is covered, and how it was checked

| File | Content | Verified how |
|---|---|---|
| `01_tables.sql` | 53 tables with columns, defaults, identity, 53 primary keys, 20 unique, 195 check constraints, 99 foreign keys, 91 indexes, RLS enabled | restored on an empty Postgres 16 and fingerprinted against live |
| `02_policies.sql` | 110 row level security policies | same |
| `03_grants.sql` | table privileges for `anon` and `authenticated` | same |
| `drift_check.sql` | 13 checks of the live schema, `OK` / `DRIFT` per row | run on live (all OK before the guard migration was added; expected values then updated from live) |
| `verify_stub.sql`, `verify_restore.sh` | minimal Supabase stand-ins and the restore test | - |

Result of the restore test: columns, indexes, policies, RLS and grants fingerprints are identical to live. The constraints
fingerprint differs on Postgres 16 by one text-only parenthesis in `ai_actions_message_chk` (Postgres 17 prints a nested
AND with extra brackets; the logic is the same). Live is Postgres 17.6.

## What is NOT covered (read this before relying on it)

- **Functions (137) and triggers (25) are not in these files.** Their definitions are 160 KB. They are covered only by a
  fingerprint (name, signature, security definer, search_path, md5 of the body, execute grants). Restoring needs them
  from the migrations or from a dump. `02_policies.sql` calls six `private.*` helpers (`is_super`, `is_admin_of`,
  `is_staff_of`, `owns_member`, `my_gym`, `gym_is_open`) and `01_tables.sql` needs `private.social_videos_ok(jsonb)`.
- **Cron jobs (8)**: only names and schedules are fingerprinted. Command text is deliberately never read or stored, it
  can embed credentials.
- **Data, auth users, storage buckets, edge function source** are not here. Edge function `ai-proxy` (created
  2026-11-23, verify_jwt on) exists live with no source in this repo, and the platform refused to return its source
  (checked 2026-12-01, tool error on two reads). `wa-dispatch` source IS in the repo (`supabase/functions/wa-dispatch`),
  but live is v4 and the repo copy was taken from v2: the live source could not be read back to compare.
- Column level grants on two `profiles` columns are fingerprinted, not reproduced.
- It is a reconstruction. For a real disaster-recovery copy use the official dump:
  `supabase db dump --linked -f schema.sql` (needs the Supabase CLI and the database password, run on your own machine).

## Restore on a scratch database

```
PGHOST=... PGUSER=postgres bash supabase/baseline/verify_restore.sh
```
creates database `baseline_check`, loads the stand-ins, then 01, 02, 03, and prints the object counts
(53 tables, 110 policies, 99 foreign keys, 164 indexes, 53 with RLS).

## Drift check

Paste `drift_check.sql` into the Supabase SQL editor. Every row must say `OK`. After a deliberate migration, run it,
review, and update the expected values in the same commit.

### When a row says DRIFT

1. `always_true_policies` above 0 is an emergency: any signed-in user can read and write every gym's rows on the
   affected tables. Drop those policies first, ask questions after.
2. Open Logs > Postgres in the dashboard and search for the table or policy name. Statements run from the dashboard SQL
   editor show `source: dashboard` and a session id.
3. Dump the drifted category (`pg_policies`, `pg_constraint`, ...) and diff against the file above, then either write a
   migration that restores the intended state or update the baseline if the change was meant.

## Guard against a repeat

`migrations/20261201_guard_against_open_policies.sql` adds an event trigger (`gymos_block_open_policy`) that refuses any
`CREATE POLICY` / `ALTER POLICY` which would leave a literal `true` policy in schema `public`. Tested on live: an open
`select`, an open `for all` and `alter policy ... using (true)` are refused with an explanation; a scoped policy
(`private.is_staff_of(gym_id)`) is accepted. It does not stop `GRANT`, `DROP POLICY`, or a policy that is open in a
subtler way (for example `using (auth.uid() is not null)`): `drift_check.sql` and review still matter. Switch it off on
purpose with `drop event trigger gymos_block_open_policy;`.

## Incident that motivated the policy tripwire

On 2026-11-29 about 23:28 IST a dashboard session created five tables (`tenants`, `staff`, `attendance`,
`gym_packages`, `notifications`) and, in a loop over every table in `public`, added `tenant_isolation_policy`
(`FOR ALL TO public USING (true) WITH CHECK (true)`). Permissive policies are OR-ed together, so this removed tenant
isolation: a plain member could read 73 members and 84 payments belonging to everyone. `anon` was never exposed (no
table grants). Fixed by `migrations/20261130_drop_open_tenant_policies.sql`; after the fix a member sees 1 row, a gym
admin sees their own gym. The five new tables are empty, have no API grants, and were left in place (they are not part of
GymOS and are excluded from the fingerprints). Remove them with `drop table` if they are not wanted.
