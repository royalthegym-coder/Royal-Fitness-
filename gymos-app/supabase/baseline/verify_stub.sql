-- Minimal Supabase stand-ins so the baseline can be restored on a plain Postgres 15/16/17 for verification.
-- Function BODIES are placeholders (the real ones are not part of the baseline); only signatures matter here.
do $$ begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then create role anon nologin; end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then create role authenticated nologin; end if;
  if not exists (select 1 from pg_roles where rolname = 'service_role') then create role service_role nologin; end if;
end $$;
create schema if not exists auth;
create table if not exists auth.users (id uuid primary key);
create or replace function auth.uid() returns uuid language sql stable as $$ select null::uuid $$;
create schema if not exists private;
create or replace function private.social_videos_ok(v jsonb) returns boolean language sql immutable as $$ select true $$;
create or replace function private.is_super() returns boolean language sql stable as $$ select false $$;
create or replace function private.is_admin_of(g uuid) returns boolean language sql stable as $$ select false $$;
create or replace function private.is_staff_of(g uuid) returns boolean language sql stable as $$ select false $$;
create or replace function private.owns_member(m uuid) returns boolean language sql stable as $$ select false $$;
create or replace function private.my_gym() returns uuid language sql stable as $$ select null::uuid $$;
create or replace function private.gym_is_open(g uuid) returns boolean language sql stable as $$ select false $$;
