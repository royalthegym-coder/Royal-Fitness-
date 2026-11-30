-- Remove the always-true "tenant_isolation_policy" (FOR ALL TO public USING (true) WITH CHECK (true)).
-- Applied to the live project on 2026-11-30 (migration name: drop_open_tenant_policies).
-- Permissive policies are OR-ed, so these defeated every tenant-scoped policy for any role holding table grants:
-- before this migration a signed-in member could read 73 members and 84 payments of all gyms, after it 1 row (own).
-- Narrow match: only policies with exactly this name AND a literal-true predicate are dropped. Idempotent.
do $$
declare r record;
begin
  for r in
    select schemaname, tablename, policyname
    from pg_policies
    where schemaname = 'public'
      and policyname = 'tenant_isolation_policy'
      and roles = '{public}'
      and qual = 'true'
      and with_check = 'true'
  loop
    execute format('drop policy %I on %I.%I', r.policyname, r.schemaname, r.tablename);
  end loop;
end $$;
