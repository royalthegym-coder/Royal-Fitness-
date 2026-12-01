-- Guard: refuse any CREATE/ALTER POLICY that leaves a literal-true policy in schema public.
-- Applied to the live project on 2026-12-01 (migration name: guard_against_open_policies).
-- Why: on 2026-11-29 a dashboard session added "FOR ALL TO public USING (true)" to every table and removed tenant
-- isolation (see 20261130_drop_open_tenant_policies.sql). Permissive policies are OR-ed, so one open policy beats all others.
-- Checked on live: open select, open all and "alter to true" are refused; a scoped policy is allowed; nothing persisted.
-- To switch it off on purpose: drop event trigger gymos_block_open_policy;
create or replace function private.block_open_policies()
returns event_trigger
language plpgsql
security definer
set search_path = ''
as $$
declare bad text;
begin
  select string_agg(tablename || '.' || policyname, ', ' order by tablename, policyname)
    into bad
    from pg_catalog.pg_policies
   where schemaname = 'public' and (qual = 'true' or with_check = 'true');
  if bad is not null then
    raise exception 'GymOS guard: always-true policy (%) would switch off tenant isolation. Use private.is_admin_of(gym_id) / private.is_staff_of(gym_id) / private.owns_member(member_id). To bypass on purpose: drop event trigger gymos_block_open_policy;', bad
      using errcode = '42501';
  end if;
end $$;

revoke all on function private.block_open_policies() from public;

create event trigger gymos_block_open_policy
  on ddl_command_end
  when tag in ('CREATE POLICY', 'ALTER POLICY')
  execute function private.block_open_policies();
