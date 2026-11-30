-- GymOS schema baseline, part 3 of 3: table privileges for the API roles (53 tables).
-- RECONSTRUCTION generated from the live project on 2026-11-30 (see README.md).
-- anon has NO table privilege anywhere: public access goes only through the two anon-callable functions
-- (enquiry_gym, submit_enquiry). service_role keeps the Supabase default (all privileges) and is not listed.
-- Two columns carry column-level privileges on top of this (pg_attribute.attacl, profiles): not reproduced
-- here, drift_check.sql fingerprints them.
-- Apply after 01_tables.sql. Policies (02) and grants (03) are independent of each other.

grant select on public.ai_actions to authenticated;
grant select on public.ai_settings to authenticated;
grant select on public.audit_log to authenticated;
grant select on public.class_bookings to authenticated;
grant select on public.coach_messages to authenticated;
grant select on public.coach_settings to authenticated;
grant select on public.daily_summaries to authenticated;
grant select on public.emi_installments to authenticated;
grant select on public.emi_plans to authenticated;
grant delete, insert, select, update on public.expenses to authenticated;
grant delete, insert, select, update on public.gym_classes to authenticated;
grant delete, insert, select, update on public.gym_equipment to authenticated;
grant select on public.gym_profile to authenticated;
grant delete, insert, select, update on public.gym_tasks to authenticated;
grant select on public.gyms to authenticated;
grant delete, insert, select, update on public.invoices to authenticated;
grant delete, insert, select, update on public.leads to authenticated;
grant insert, select, update on public.member_fit to authenticated;
grant select on public.member_freezes to authenticated;
grant delete, insert, select on public.member_meals to authenticated;
grant delete, insert, select, update on public.member_plans to authenticated;
grant delete, insert, select, update on public.member_progress to authenticated;
grant delete, insert, select on public.member_sleep to authenticated;
grant delete, insert, select on public.member_water to authenticated;
grant delete, insert, select on public.member_workouts to authenticated;
grant delete, insert, select, update on public.members to authenticated;
grant delete, insert, select, update on public.offers to authenticated;
grant select on public.online_orders to authenticated;
grant select on public.online_pay to authenticated;
grant select on public.operator_actions to authenticated;
grant select on public.operator_settings to authenticated;
grant select on public.payment_ledger to authenticated;
grant insert, select on public.payments to authenticated;
grant delete, insert, select, update on public.plans to authenticated;
grant select on public.product_costs to authenticated;
grant delete, insert, select, update on public.products to authenticated;
grant select on public.profiles to authenticated;
grant select on public.push_outbox to authenticated;
grant select on public.push_subs to authenticated;
grant select on public.referral_rewards to authenticated;
grant delete, insert, select on public.salary_payments to authenticated;
grant select on public.sale_costs to authenticated;
grant select on public.sales to authenticated;
grant select on public.staff_attendance to authenticated;
grant delete, insert, select, update on public.staff_members to authenticated;
grant delete, insert, select, update on public.trainer_commission to authenticated;
grant delete, insert, select, update on public.visits to authenticated;
grant select on public.wa_log to authenticated;
grant insert, select, update on public.wa_settings to authenticated;
