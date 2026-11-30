-- GymOS schema baseline, part 2 of 3: row level security policies (110).
-- RECONSTRUCTION generated from the live project on 2026-11-30 (see README.md).
-- Needs 01_tables.sql first AND the private helper functions (is_super, is_admin_of, is_staff_of, owns_member,
-- my_gym, gym_is_open). Their bodies are NOT in this baseline: take them from supabase/migrations or a dump.
-- Deliberately absent: any "using (true)" policy. A permissive always-true policy is OR-ed with every other
-- policy and removes tenant isolation (see migrations/20261130_drop_open_tenant_policies.sql).
-- ai_usage, deletion_requests, push_config and social_profiles have RLS on and NO policy on purpose:
-- they are reachable only through security definer functions.

set search_path = public, auth;

create policy ai_actions_read on public.ai_actions as permissive for select to authenticated using ((private.is_super() OR private.is_admin_of(gym_id)));
create policy ai_settings_read on public.ai_settings as permissive for select to authenticated using ((private.is_super() OR private.is_admin_of(gym_id)));
create policy audit_read on public.audit_log as permissive for select to authenticated using ((private.is_super() OR ((gym_id IS NOT NULL) AND private.is_admin_of(gym_id))));
create policy class_bookings_read on public.class_bookings as permissive for select to authenticated using ((private.is_staff_of(gym_id) OR private.owns_member(member_id)));
create policy coach_messages_read on public.coach_messages as permissive for select to authenticated using ((profile_id = ( SELECT auth.uid() AS uid)));
create policy coach_settings_read on public.coach_settings as permissive for select to authenticated using ((private.is_super() OR private.is_admin_of(gym_id)));
create policy daily_summaries_read on public.daily_summaries as permissive for select to authenticated using (private.is_admin_of(gym_id));
create policy emi_installments_read on public.emi_installments as permissive for select to authenticated using ((private.is_admin_of(gym_id) OR private.owns_member(member_id)));
create policy emi_plans_read on public.emi_plans as permissive for select to authenticated using ((private.is_admin_of(gym_id) OR private.owns_member(member_id)));
create policy expenses_delete on public.expenses as permissive for delete to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy expenses_insert on public.expenses as permissive for insert to authenticated with check ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy expenses_read on public.expenses as permissive for select to authenticated using (private.is_admin_of(gym_id));
create policy expenses_update on public.expenses as permissive for update to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id))) with check ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy gym_classes_delete on public.gym_classes as permissive for delete to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy gym_classes_insert on public.gym_classes as permissive for insert to authenticated with check ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id)));
create policy gym_classes_read on public.gym_classes as permissive for select to authenticated using ((private.is_staff_of(gym_id) OR (private.my_gym() = gym_id)));
create policy gym_classes_update on public.gym_classes as permissive for update to authenticated using ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id))) with check ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id)));
create policy gym_equipment_delete on public.gym_equipment as permissive for delete to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy gym_equipment_insert on public.gym_equipment as permissive for insert to authenticated with check ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id)));
create policy gym_equipment_read on public.gym_equipment as permissive for select to authenticated using (private.is_staff_of(gym_id));
create policy gym_equipment_update on public.gym_equipment as permissive for update to authenticated using ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id))) with check ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id)));
create policy gym_profile_read on public.gym_profile as permissive for select to authenticated using (private.is_admin_of(gym_id));
create policy gym_tasks_delete on public.gym_tasks as permissive for delete to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy gym_tasks_insert on public.gym_tasks as permissive for insert to authenticated with check ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id) AND ((assigned_to IS NULL) OR (EXISTS ( SELECT 1
   FROM profiles p
  WHERE ((p.id = gym_tasks.assigned_to) AND (p.gym_id = gym_tasks.gym_id) AND (p.role = ANY (ARRAY['trainer'::text, 'gym_admin'::text]))))))));
create policy gym_tasks_read on public.gym_tasks as permissive for select to authenticated using (private.is_staff_of(gym_id));
create policy gym_tasks_update on public.gym_tasks as permissive for update to authenticated using ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id))) with check ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id) AND ((assigned_to IS NULL) OR (EXISTS ( SELECT 1
   FROM profiles p
  WHERE ((p.id = gym_tasks.assigned_to) AND (p.gym_id = gym_tasks.gym_id) AND (p.role = ANY (ARRAY['trainer'::text, 'gym_admin'::text]))))))));
create policy gyms_read on public.gyms as permissive for select to authenticated using ((private.is_super() OR (id = private.my_gym())));
create policy invoices_delete on public.invoices as permissive for delete to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy invoices_insert on public.invoices as permissive for insert to authenticated with check ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy invoices_read on public.invoices as permissive for select to authenticated using ((private.is_admin_of(gym_id) OR private.owns_member(member_id)));
create policy invoices_update on public.invoices as permissive for update to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id))) with check ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy leads_delete on public.leads as permissive for delete to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy leads_insert on public.leads as permissive for insert to authenticated with check ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id)));
create policy leads_read on public.leads as permissive for select to authenticated using (private.is_staff_of(gym_id));
create policy leads_update on public.leads as permissive for update to authenticated using ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id))) with check ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id)));
create policy member_fit_insert on public.member_fit as permissive for insert to authenticated with check ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id) AND (EXISTS ( SELECT 1
   FROM members m
  WHERE ((m.id = member_fit.member_id) AND (m.gym_id = member_fit.gym_id))))));
create policy member_fit_read on public.member_fit as permissive for select to authenticated using ((private.is_staff_of(gym_id) OR private.owns_member(member_id)));
create policy member_fit_update on public.member_fit as permissive for update to authenticated using ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id))) with check ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id)));
create policy member_freezes_read on public.member_freezes as permissive for select to public using ((private.is_staff_of(gym_id) OR private.owns_member(member_id)));
create policy member_meals_delete on public.member_meals as permissive for delete to authenticated using ((private.gym_is_open(gym_id) AND private.owns_member(member_id)));
create policy member_meals_insert on public.member_meals as permissive for insert to authenticated with check ((private.gym_is_open(gym_id) AND private.owns_member(member_id) AND (EXISTS ( SELECT 1
   FROM members m
  WHERE ((m.id = member_meals.member_id) AND (m.gym_id = member_meals.gym_id))))));
create policy member_meals_read on public.member_meals as permissive for select to authenticated using ((private.is_staff_of(gym_id) OR private.owns_member(member_id)));
create policy member_plans_delete on public.member_plans as permissive for delete to authenticated using ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id) AND (status <> 'published'::text)));
create policy member_plans_insert on public.member_plans as permissive for insert to authenticated with check ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id) AND (status = 'draft'::text) AND (EXISTS ( SELECT 1
   FROM members m
  WHERE ((m.id = member_plans.member_id) AND (m.gym_id = member_plans.gym_id))))));
create policy member_plans_read on public.member_plans as permissive for select to authenticated using ((private.is_staff_of(gym_id) OR ((status = 'published'::text) AND private.owns_member(member_id))));
create policy member_plans_update on public.member_plans as permissive for update to authenticated using ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id))) with check ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id)));
create policy member_progress_delete on public.member_progress as permissive for delete to authenticated using ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id)));
create policy member_progress_insert on public.member_progress as permissive for insert to authenticated with check ((private.gym_is_open(gym_id) AND (EXISTS ( SELECT 1
   FROM members m
  WHERE ((m.id = member_progress.member_id) AND (m.gym_id = member_progress.gym_id)))) AND ((private.is_staff_of(gym_id) AND (by_member = false)) OR (private.owns_member(member_id) AND (by_member = true)))));
create policy member_progress_read on public.member_progress as permissive for select to authenticated using ((private.is_staff_of(gym_id) OR private.owns_member(member_id)));
create policy member_progress_update on public.member_progress as permissive for update to authenticated using ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id))) with check ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id)));
create policy member_sleep_delete on public.member_sleep as permissive for delete to authenticated using ((private.gym_is_open(gym_id) AND private.owns_member(member_id)));
create policy member_sleep_insert on public.member_sleep as permissive for insert to authenticated with check ((private.gym_is_open(gym_id) AND private.owns_member(member_id) AND (EXISTS ( SELECT 1
   FROM members m
  WHERE ((m.id = member_sleep.member_id) AND (m.gym_id = member_sleep.gym_id))))));
create policy member_sleep_read on public.member_sleep as permissive for select to authenticated using ((private.is_staff_of(gym_id) OR private.owns_member(member_id)));
create policy member_water_delete on public.member_water as permissive for delete to authenticated using ((private.gym_is_open(gym_id) AND private.owns_member(member_id)));
create policy member_water_insert on public.member_water as permissive for insert to authenticated with check ((private.gym_is_open(gym_id) AND private.owns_member(member_id) AND (EXISTS ( SELECT 1
   FROM members m
  WHERE ((m.id = member_water.member_id) AND (m.gym_id = member_water.gym_id))))));
create policy member_water_read on public.member_water as permissive for select to authenticated using ((private.is_staff_of(gym_id) OR private.owns_member(member_id)));
create policy member_workouts_delete on public.member_workouts as permissive for delete to authenticated using ((private.gym_is_open(gym_id) AND private.owns_member(member_id)));
create policy member_workouts_insert on public.member_workouts as permissive for insert to authenticated with check ((private.gym_is_open(gym_id) AND private.owns_member(member_id) AND (EXISTS ( SELECT 1
   FROM members m
  WHERE ((m.id = member_workouts.member_id) AND (m.gym_id = member_workouts.gym_id))))));
create policy member_workouts_read on public.member_workouts as permissive for select to authenticated using ((private.is_staff_of(gym_id) OR private.owns_member(member_id)));
create policy members_delete on public.members as permissive for delete to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy members_insert on public.members as permissive for insert to authenticated with check ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id)));
create policy members_read on public.members as permissive for select to authenticated using ((private.is_staff_of(gym_id) OR (profile_id = ( SELECT auth.uid() AS uid))));
create policy members_update on public.members as permissive for update to authenticated using ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id))) with check ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id)));
create policy offers_delete on public.offers as permissive for delete to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy offers_insert on public.offers as permissive for insert to authenticated with check ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy offers_read on public.offers as permissive for select to authenticated using ((private.is_staff_of(gym_id) OR (gym_id = ( SELECT private.my_gym() AS my_gym))));
create policy offers_update on public.offers as permissive for update to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id))) with check ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy online_orders_read on public.online_orders as permissive for select to public using ((private.is_admin_of(gym_id) OR private.owns_member(member_id)));
create policy online_pay_read on public.online_pay as permissive for select to public using ((private.is_super() OR private.is_admin_of(gym_id)));
create policy operator_actions_read on public.operator_actions as permissive for select to authenticated using ((private.is_super() OR private.is_admin_of(gym_id)));
create policy operator_settings_read on public.operator_settings as permissive for select to authenticated using ((private.is_super() OR private.is_admin_of(gym_id)));
create policy ledger_read on public.payment_ledger as permissive for select to authenticated using (private.is_admin_of(gym_id));
create policy payments_insert on public.payments as permissive for insert to authenticated with check ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy payments_read on public.payments as permissive for select to authenticated using ((private.is_admin_of(gym_id) OR private.owns_member(member_id)));
create policy plans_delete on public.plans as permissive for delete to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy plans_insert on public.plans as permissive for insert to authenticated with check ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy plans_read on public.plans as permissive for select to authenticated using ((gym_id = private.my_gym()));
create policy plans_update on public.plans as permissive for update to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id))) with check ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy product_costs_read on public.product_costs as permissive for select to authenticated using (private.is_admin_of(gym_id));
create policy products_delete on public.products as permissive for delete to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy products_insert on public.products as permissive for insert to authenticated with check ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy products_read on public.products as permissive for select to authenticated using (private.is_staff_of(gym_id));
create policy products_update on public.products as permissive for update to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id))) with check ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy profiles_read on public.profiles as permissive for select to authenticated using (((id = ( SELECT auth.uid() AS uid)) OR private.is_super() OR ((gym_id IS NOT NULL) AND private.is_admin_of(gym_id))));
create policy profiles_update_self on public.profiles as permissive for update to authenticated using ((id = ( SELECT auth.uid() AS uid))) with check ((id = ( SELECT auth.uid() AS uid)));
create policy push_outbox_read on public.push_outbox as permissive for select to public using (private.is_admin_of(gym_id));
create policy push_subs_own on public.push_subs as permissive for select to public using ((profile_id = ( SELECT auth.uid() AS uid)));
create policy referral_rewards_read on public.referral_rewards as permissive for select to authenticated using ((private.is_staff_of(gym_id) OR private.owns_member(referrer_id)));
create policy salpay_delete on public.salary_payments as permissive for delete to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy salpay_insert on public.salary_payments as permissive for insert to authenticated with check ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id) AND (EXISTS ( SELECT 1
   FROM staff_members s
  WHERE ((s.id = salary_payments.staff_id) AND (s.gym_id = salary_payments.gym_id))))));
create policy salpay_read on public.salary_payments as permissive for select to authenticated using (private.is_admin_of(gym_id));
create policy sale_costs_read on public.sale_costs as permissive for select to authenticated using (private.is_admin_of(gym_id));
create policy sales_read on public.sales as permissive for select to authenticated using (private.is_staff_of(gym_id));
create policy staff_attendance_read on public.staff_attendance as permissive for select to authenticated using (private.is_admin_of(gym_id));
create policy staff_delete on public.staff_members as permissive for delete to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy staff_insert on public.staff_members as permissive for insert to authenticated with check ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy staff_read on public.staff_members as permissive for select to authenticated using (private.is_admin_of(gym_id));
create policy staff_update on public.staff_members as permissive for update to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id))) with check ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy trainer_commission_delete on public.trainer_commission as permissive for delete to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy trainer_commission_insert on public.trainer_commission as permissive for insert to authenticated with check ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id) AND (EXISTS ( SELECT 1
   FROM profiles p
  WHERE ((p.id = trainer_commission.trainer_id) AND (p.gym_id = trainer_commission.gym_id) AND (p.role = ANY (ARRAY['trainer'::text, 'gym_admin'::text])))))));
create policy trainer_commission_read on public.trainer_commission as permissive for select to authenticated using (private.is_admin_of(gym_id));
create policy trainer_commission_update on public.trainer_commission as permissive for update to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id))) with check ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id) AND (EXISTS ( SELECT 1
   FROM profiles p
  WHERE ((p.id = trainer_commission.trainer_id) AND (p.gym_id = trainer_commission.gym_id) AND (p.role = ANY (ARRAY['trainer'::text, 'gym_admin'::text])))))));
create policy visits_delete on public.visits as permissive for delete to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy visits_insert on public.visits as permissive for insert to authenticated with check ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id)));
create policy visits_read on public.visits as permissive for select to authenticated using ((private.is_staff_of(gym_id) OR private.owns_member(member_id)));
create policy visits_update on public.visits as permissive for update to authenticated using ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id))) with check ((private.is_staff_of(gym_id) AND private.gym_is_open(gym_id)));
create policy wa_log_read on public.wa_log as permissive for select to authenticated using (private.is_admin_of(gym_id));
create policy wa_settings_insert on public.wa_settings as permissive for insert to authenticated with check ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
create policy wa_settings_read on public.wa_settings as permissive for select to authenticated using (private.is_admin_of(gym_id));
create policy wa_settings_update on public.wa_settings as permissive for update to authenticated using ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id))) with check ((private.is_admin_of(gym_id) AND private.gym_is_open(gym_id)));
