-- GymOS schema baseline, part 1 of 3: tables, constraints, indexes, row level security.
-- RECONSTRUCTION generated from the live project on 2026-11-30 (see README.md for what it does and does not cover).
-- Needs a Supabase-style base: schema auth (auth.users, auth.uid()) and schema private with the helper
-- function private.social_videos_ok(jsonb) already present. Run with: set search_path = public, auth;
-- 53 tables. No data. Functions and triggers are NOT in this file (fingerprint only, see drift_check.sql).

set search_path = public, auth;

create sequence if not exists public.push_outbox_id_seq as bigint start 1 increment 1 minvalue 1 maxvalue 9223372036854775807 cache 1;

-- ---------------------------------------------------------------- tables (columns, primary keys, unique, check)
create table public.ai_actions (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  kind text not null,
  status text default 'proposed'::text not null,
  member_id uuid,
  lead_id uuid,
  title text not null,
  body text default ''::text not null,
  reason text default ''::text not null,
  priority text default 'Medium'::text not null,
  due_on date,
  dedupe_key text not null,
  created_by uuid,
  created_at timestamp with time zone default now() not null,
  decided_by uuid,
  decided_at timestamp with time zone,
  final_body text,
  constraint ai_actions_pkey PRIMARY KEY (id),
  constraint ai_actions_body_check CHECK ((char_length(body) <= 1000)),
  constraint ai_actions_dedupe_key_check CHECK (((char_length(dedupe_key) >= 1) AND (char_length(dedupe_key) <= 80))),
  constraint ai_actions_final_body_check CHECK (((final_body IS NULL) OR (char_length(final_body) <= 1000))),
  constraint ai_actions_kind_check CHECK ((kind = ANY (ARRAY['message'::text, 'task'::text]))),
  constraint ai_actions_message_chk CHECK (((kind <> 'message'::text) OR (((char_length(btrim(body)) >= 1) AND (char_length(btrim(body)) <= 1000)) AND ((member_id IS NULL) <> (lead_id IS NULL))))),
  constraint ai_actions_priority_check CHECK ((priority = ANY (ARRAY['Low'::text, 'Medium'::text, 'High'::text]))),
  constraint ai_actions_reason_check CHECK ((char_length(reason) <= 300)),
  constraint ai_actions_status_check CHECK ((status = ANY (ARRAY['proposed'::text, 'approved'::text, 'rejected'::text, 'expired'::text]))),
  constraint ai_actions_task_chk CHECK (((kind <> 'task'::text) OR ((char_length(body) <= 500) AND ((member_id IS NULL) OR (lead_id IS NULL))))),
  constraint ai_actions_title_check CHECK (((char_length(btrim(title)) >= 1) AND (char_length(btrim(title)) <= 120)))
);
create table public.ai_settings (
  gym_id uuid not null,
  enabled boolean default false not null,
  allowed boolean default false not null,
  daily_limit integer default 40 not null,
  updated_at timestamp with time zone default now() not null,
  constraint ai_settings_pkey PRIMARY KEY (gym_id),
  constraint ai_settings_daily_limit_check CHECK (((daily_limit >= 1) AND (daily_limit <= 500)))
);
create table public.ai_usage (
  gym_id uuid not null,
  day date not null,
  n integer default 0 not null,
  constraint ai_usage_pkey PRIMARY KEY (gym_id, day),
  constraint ai_usage_n_check CHECK ((n >= 0))
);
create table public.audit_log (
  id bigint generated always as identity not null,
  at timestamp with time zone default now() not null,
  actor uuid,
  gym_id uuid,
  action text not null,
  detail jsonb default '{}'::jsonb not null,
  constraint audit_log_pkey PRIMARY KEY (id)
);
create table public.class_bookings (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  class_id uuid not null,
  member_id uuid not null,
  created_at timestamp with time zone default now() not null,
  cancelled_at timestamp with time zone,
  constraint class_bookings_pkey PRIMARY KEY (id),
  constraint class_bookings_class_id_member_id_key UNIQUE (class_id, member_id)
);
create table public.coach_messages (
  id bigint generated always as identity not null,
  gym_id uuid not null,
  profile_id uuid not null,
  role text not null,
  kind text default 'ai'::text not null,
  content text not null,
  created_at timestamp with time zone default now() not null,
  constraint coach_messages_pkey PRIMARY KEY (id),
  constraint coach_messages_content_check CHECK (((char_length(content) >= 1) AND (char_length(content) <= 2000))),
  constraint coach_messages_kind_check CHECK ((kind = ANY (ARRAY['ai'::text, 'safety'::text]))),
  constraint coach_messages_role_check CHECK ((role = ANY (ARRAY['user'::text, 'assistant'::text])))
);
create table public.coach_settings (
  gym_id uuid not null,
  enabled boolean default false not null,
  daily_limit integer default 10 not null,
  updated_at timestamp with time zone default now() not null,
  constraint coach_settings_pkey PRIMARY KEY (gym_id),
  constraint coach_settings_daily_limit_check CHECK (((daily_limit >= 1) AND (daily_limit <= 50)))
);
create table public.daily_summaries (
  gym_id uuid not null,
  day date not null,
  facts jsonb not null,
  text_hi text not null,
  source text default 'rules'::text not null,
  created_at timestamp with time zone default now() not null,
  constraint daily_summaries_pkey PRIMARY KEY (gym_id, day),
  constraint daily_summaries_source_check CHECK ((source = ANY (ARRAY['rules'::text, 'ai'::text]))),
  constraint daily_summaries_text_hi_check CHECK ((char_length(text_hi) <= 1200))
);
create table public.deletion_requests (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  member_id uuid not null,
  requested_by uuid,
  status text default 'pending'::text not null,
  requested_at timestamp with time zone default now() not null,
  handled_at timestamp with time zone,
  handled_by uuid,
  note text,
  constraint deletion_requests_pkey PRIMARY KEY (id),
  constraint deletion_handled_consistent CHECK (((status = 'pending'::text) = (handled_at IS NULL))),
  constraint deletion_requests_note_check CHECK (((note IS NULL) OR (char_length(note) <= 300))),
  constraint deletion_requests_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'done'::text, 'rejected'::text])))
);
create table public.emi_installments (
  id uuid default gen_random_uuid() not null,
  plan_id uuid not null,
  gym_id uuid not null,
  member_id uuid not null,
  seq integer not null,
  due_on date not null,
  amount numeric(12,2) not null,
  constraint emi_installments_pkey PRIMARY KEY (id),
  constraint emi_installments_plan_id_seq_key UNIQUE (plan_id, seq),
  constraint emi_installments_amount_check CHECK ((amount > (0)::numeric)),
  constraint emi_installments_seq_check CHECK ((seq >= 1))
);
create table public.emi_plans (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  invoice_id uuid not null,
  member_id uuid not null,
  total numeric(12,2) not null,
  paid_at_start numeric(12,2) default 0 not null,
  installment_count integer not null,
  start_on date not null,
  status text default 'active'::text not null,
  created_by uuid,
  created_at timestamp with time zone default now() not null,
  constraint emi_plans_pkey PRIMARY KEY (id),
  constraint emi_plans_installment_count_check CHECK (((installment_count >= 2) AND (installment_count <= 12))),
  constraint emi_plans_paid_at_start_check CHECK ((paid_at_start >= (0)::numeric)),
  constraint emi_plans_status_check CHECK ((status = ANY (ARRAY['active'::text, 'cancelled'::text]))),
  constraint emi_plans_total_check CHECK ((total > (0)::numeric))
);
create table public.expenses (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  item text not null,
  category text not null,
  amount numeric(12,2) not null,
  spent_on date default ((now() AT TIME ZONE 'Asia/Kolkata'::text))::date not null,
  note text,
  created_by uuid default auth.uid(),
  created_at timestamp with time zone default now() not null,
  constraint expenses_pkey PRIMARY KEY (id),
  constraint expenses_amount_check CHECK (((amount > (0)::numeric) AND (amount < (100000000)::numeric))),
  constraint expenses_category_check CHECK ((category = ANY (ARRAY['Rent'::text, 'Electricity'::text, 'Salary'::text, 'Equipment'::text, 'Maintenance'::text, 'Supplements'::text, 'Marketing'::text, 'Cleaning'::text, 'Other'::text]))),
  constraint expenses_item_check CHECK (((char_length(btrim(item)) >= 1) AND (char_length(btrim(item)) <= 120))),
  constraint expenses_note_check CHECK (((note IS NULL) OR (char_length(note) <= 300)))
);
create table public.gym_classes (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  title text not null,
  coach text,
  starts_at timestamp with time zone not null,
  duration_min integer default 60 not null,
  capacity integer not null,
  note text,
  cancelled_at timestamp with time zone,
  created_by uuid default auth.uid(),
  created_at timestamp with time zone default now() not null,
  constraint gym_classes_pkey PRIMARY KEY (id),
  constraint gym_classes_capacity_check CHECK (((capacity >= 1) AND (capacity <= 500))),
  constraint gym_classes_coach_check CHECK ((char_length(coach) <= 80)),
  constraint gym_classes_duration_min_check CHECK (((duration_min >= 10) AND (duration_min <= 300))),
  constraint gym_classes_note_check CHECK ((char_length(note) <= 300)),
  constraint gym_classes_title_check CHECK (((char_length(btrim(title)) >= 1) AND (char_length(btrim(title)) <= 80)))
);
create table public.gym_equipment (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  name text not null,
  status text default 'Working'::text not null,
  service_every_days integer,
  last_service_on date,
  vendor text,
  note text,
  created_at timestamp with time zone default now() not null,
  constraint gym_equipment_pkey PRIMARY KEY (id),
  constraint gym_equipment_last_service_on_check CHECK (((last_service_on IS NULL) OR (last_service_on <= ((now() AT TIME ZONE 'Asia/Kolkata'::text))::date))),
  constraint gym_equipment_name_check CHECK (((length(btrim(name)) >= 1) AND (length(btrim(name)) <= 80))),
  constraint gym_equipment_note_check CHECK (((note IS NULL) OR (length(note) <= 500))),
  constraint gym_equipment_service_every_days_check CHECK (((service_every_days IS NULL) OR ((service_every_days >= 1) AND (service_every_days <= 730)))),
  constraint gym_equipment_status_check CHECK ((status = ANY (ARRAY['Working'::text, 'Needs repair'::text, 'Out of order'::text]))),
  constraint gym_equipment_vendor_check CHECK (((vendor IS NULL) OR (length(vendor) <= 120)))
);
create table public.gym_profile (
  gym_id uuid not null,
  owner_email text,
  logo text,
  signature text,
  updated_at timestamp with time zone default now() not null,
  updated_by uuid,
  constraint gym_profile_pkey PRIMARY KEY (gym_id),
  constraint gym_profile_logo_check CHECK (((logo IS NULL) OR ((length(logo) <= 200000) AND (logo ~ '^data:image/(png|jpeg|webp);base64,[A-Za-z0-9+/]+={0,2}$'::text)))),
  constraint gym_profile_owner_email_check CHECK (((owner_email IS NULL) OR ((length(owner_email) <= 120) AND (owner_email ~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$'::text)))),
  constraint gym_profile_signature_check CHECK (((signature IS NULL) OR ((length(signature) <= 150000) AND (signature ~ '^data:image/(png|jpeg|webp);base64,[A-Za-z0-9+/]+={0,2}$'::text))))
);
create table public.gym_tasks (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  title text not null,
  note text,
  priority text default 'Medium'::text not null,
  due_on date,
  assigned_to uuid,
  done_at timestamp with time zone,
  created_by uuid default auth.uid(),
  created_at timestamp with time zone default now() not null,
  constraint gym_tasks_pkey PRIMARY KEY (id),
  constraint gym_tasks_note_check CHECK ((char_length(note) <= 500)),
  constraint gym_tasks_priority_check CHECK ((priority = ANY (ARRAY['Low'::text, 'Medium'::text, 'High'::text]))),
  constraint gym_tasks_title_check CHECK (((char_length(btrim(title)) >= 1) AND (char_length(btrim(title)) <= 120)))
);
create table public.gyms (
  id uuid default gen_random_uuid() not null,
  name text not null,
  owner_name text,
  phone text,
  city text,
  upi_id text,
  plan text default 'trial'::text not null,
  status text default 'active'::text not null,
  subscription_ends_on date,
  lock_override text default 'none'::text not null,
  created_at timestamp with time zone default now() not null,
  timings text,
  review_url text,
  referral_reward_days integer default 0 not null,
  rz_account_id text,
  maps_url text,
  geo_lat double precision,
  geo_lng double precision,
  geo_radius_m integer default 150 not null,
  geo_checkin boolean default false not null,
  constraint gyms_pkey PRIMARY KEY (id),
  constraint gyms_geo_check CHECK ((((geo_lat IS NULL) OR ((geo_lat >= ('-90'::integer)::double precision) AND (geo_lat <= (90)::double precision))) AND ((geo_lng IS NULL) OR ((geo_lng >= ('-180'::integer)::double precision) AND (geo_lng <= (180)::double precision))) AND ((geo_radius_m >= 30) AND (geo_radius_m <= 1000)) AND ((NOT geo_checkin) OR ((geo_lat IS NOT NULL) AND (geo_lng IS NOT NULL))))),
  constraint gyms_lock_override_check CHECK ((lock_override = ANY (ARRAY['none'::text, 'force_lock'::text, 'force_unlock'::text]))),
  constraint gyms_maps_url_check CHECK (((maps_url IS NULL) OR ((length(maps_url) <= 500) AND (maps_url ~ '^https://(www\.google\.com/maps|google\.com/maps|maps\.google\.com|maps\.app\.goo\.gl|goo\.gl/maps|g\.page)([/?][^[:space:]]*)?$'::text)))),
  constraint gyms_name_check CHECK (((char_length(name) >= 2) AND (char_length(name) <= 120))),
  constraint gyms_plan_check CHECK ((plan = ANY (ARRAY['trial'::text, 'starter'::text, 'pro'::text]))),
  constraint gyms_referral_reward_days_check CHECK (((referral_reward_days >= 0) AND (referral_reward_days <= 365))),
  constraint gyms_review_url_check CHECK (((review_url IS NULL) OR ((length(review_url) <= 300) AND (review_url ~ '^https://(search\.google\.com|www\.google\.com|google\.com|g\.page|maps\.app\.goo\.gl|goo\.gl)/[^[:space:]]+$'::text)))),
  constraint gyms_rz_account_id_check CHECK (((rz_account_id IS NULL) OR (rz_account_id ~ '^acc_[A-Za-z0-9]{6,40}$'::text))),
  constraint gyms_status_check CHECK ((status = ANY (ARRAY['active'::text, 'suspended'::text]))),
  constraint gyms_timings_len CHECK (((timings IS NULL) OR (char_length(timings) <= 200))),
  constraint gyms_upi_id_check CHECK (((upi_id IS NULL) OR (upi_id ~ '^[A-Za-z0-9._-]{2,}@[A-Za-z]{2,}$'::text)))
);
create table public.invoices (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  no text,
  member_id uuid not null,
  date date default ((now() AT TIME ZONE 'Asia/Kolkata'::text))::date not null,
  due date,
  items jsonb default '[]'::jsonb not null,
  subtotal numeric(12,2) not null,
  discount numeric(12,2) default 0 not null,
  gst_pct numeric(5,2) default 18 not null,
  gst_amt numeric(12,2) default 0 not null,
  total numeric(12,2) not null,
  cancelled boolean default false not null,
  constraint invoices_pkey PRIMARY KEY (id),
  constraint invoices_gym_id_no_key UNIQUE (gym_id, no),
  constraint invoices_id_gym_id_key UNIQUE (id, gym_id),
  constraint invoices_discount_check CHECK ((discount >= (0)::numeric)),
  constraint invoices_gst_amt_check CHECK ((gst_amt >= (0)::numeric)),
  constraint invoices_no_present CHECK (((no IS NOT NULL) AND (btrim(no) <> ''::text))),
  constraint invoices_subtotal_check CHECK ((subtotal >= (0)::numeric)),
  constraint invoices_total_check CHECK ((total >= (0)::numeric))
);
create table public.leads (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  name text not null,
  phone text,
  source text default 'Walk-in'::text not null,
  stage text default 'New'::text not null,
  interest text,
  note text,
  follow_up_on date,
  converted_member_id uuid,
  created_by uuid default auth.uid(),
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  constraint leads_pkey PRIMARY KEY (id),
  constraint leads_interest_check CHECK (((interest IS NULL) OR (char_length(interest) <= 200))),
  constraint leads_name_check CHECK (((char_length(btrim(name)) >= 1) AND (char_length(btrim(name)) <= 120))),
  constraint leads_note_check CHECK (((note IS NULL) OR (char_length(note) <= 500))),
  constraint leads_phone_check CHECK (((phone IS NULL) OR (char_length(phone) <= 20))),
  constraint leads_source_check CHECK ((source = ANY (ARRAY['Walk-in'::text, 'Instagram'::text, 'Facebook'::text, 'Referral'::text, 'Website'::text, 'Other'::text]))),
  constraint leads_stage_check CHECK ((stage = ANY (ARRAY['New'::text, 'Contacted'::text, 'Trial'::text, 'Converted'::text, 'Lost'::text])))
);
create table public.member_fit (
  member_id uuid not null,
  gym_id uuid not null,
  age integer,
  height_cm numeric,
  weight_kg numeric,
  target_weight_kg numeric,
  goal text default 'fat_loss'::text not null,
  diet_pref text default 'veg'::text not null,
  activity text default 'moderate'::text not null,
  experience text default 'beginner'::text not null,
  days_per_week integer default 4 not null,
  session_min integer default 60 not null,
  equipment text default 'gym'::text not null,
  injuries text,
  conditions text,
  allergies text,
  updated_at timestamp with time zone default now() not null,
  constraint member_fit_pkey PRIMARY KEY (member_id),
  constraint member_fit_activity_check CHECK ((activity = ANY (ARRAY['low'::text, 'moderate'::text, 'high'::text]))),
  constraint member_fit_age_check CHECK (((age >= 10) AND (age <= 90))),
  constraint member_fit_allergies_check CHECK ((char_length(allergies) <= 300)),
  constraint member_fit_conditions_check CHECK ((char_length(conditions) <= 400)),
  constraint member_fit_days_per_week_check CHECK (((days_per_week >= 2) AND (days_per_week <= 6))),
  constraint member_fit_diet_pref_check CHECK ((diet_pref = ANY (ARRAY['veg'::text, 'egg'::text, 'nonveg'::text, 'vegan'::text]))),
  constraint member_fit_equipment_check CHECK ((equipment = ANY (ARRAY['gym'::text, 'home'::text]))),
  constraint member_fit_experience_check CHECK ((experience = ANY (ARRAY['beginner'::text, 'intermediate'::text, 'advanced'::text]))),
  constraint member_fit_goal_check CHECK ((goal = ANY (ARRAY['fat_loss'::text, 'muscle_gain'::text, 'maintain'::text, 'strength'::text, 'endurance'::text]))),
  constraint member_fit_height_cm_check CHECK (((height_cm >= (100)::numeric) AND (height_cm <= (230)::numeric))),
  constraint member_fit_injuries_check CHECK ((char_length(injuries) <= 400)),
  constraint member_fit_session_min_check CHECK (((session_min >= 30) AND (session_min <= 120))),
  constraint member_fit_target_weight_kg_check CHECK (((target_weight_kg >= (25)::numeric) AND (target_weight_kg <= (250)::numeric))),
  constraint member_fit_weight_kg_check CHECK (((weight_kg >= (25)::numeric) AND (weight_kg <= (250)::numeric)))
);
create table public.member_freezes (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  member_id uuid not null,
  started_on date default ((now() AT TIME ZONE 'Asia/Kolkata'::text))::date not null,
  ended_on date,
  days_added integer,
  reason text,
  created_by uuid default auth.uid(),
  created_at timestamp with time zone default now() not null,
  constraint member_freezes_pkey PRIMARY KEY (id),
  constraint member_freezes_check CHECK (((ended_on IS NULL) OR (ended_on >= started_on))),
  constraint member_freezes_days_added_check CHECK (((days_added IS NULL) OR (days_added >= 0))),
  constraint member_freezes_reason_check CHECK (((reason IS NULL) OR (length(reason) <= 200)))
);
create table public.member_meals (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  member_id uuid not null,
  eaten_on date default ((now() AT TIME ZONE 'Asia/Kolkata'::text))::date not null,
  meal text not null,
  food text not null,
  kcal integer not null,
  protein_g numeric(6,1) default 0 not null,
  carbs_g numeric(6,1) default 0 not null,
  fat_g numeric(6,1) default 0 not null,
  created_at timestamp with time zone default now() not null,
  constraint member_meals_pkey PRIMARY KEY (id),
  constraint member_meals_carbs_g_check CHECK (((carbs_g >= (0)::numeric) AND (carbs_g <= (1000)::numeric))),
  constraint member_meals_eaten_on_check CHECK ((eaten_on <= (((now() AT TIME ZONE 'Asia/Kolkata'::text))::date + 1))),
  constraint member_meals_fat_g_check CHECK (((fat_g >= (0)::numeric) AND (fat_g <= (500)::numeric))),
  constraint member_meals_food_check CHECK (((char_length(btrim(food)) >= 1) AND (char_length(btrim(food)) <= 80))),
  constraint member_meals_kcal_check CHECK (((kcal >= 0) AND (kcal <= 5000))),
  constraint member_meals_meal_check CHECK ((meal = ANY (ARRAY['Breakfast'::text, 'Lunch'::text, 'Snack'::text, 'Dinner'::text]))),
  constraint member_meals_protein_g_check CHECK (((protein_g >= (0)::numeric) AND (protein_g <= (500)::numeric)))
);
create table public.member_plans (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  member_id uuid not null,
  kind text not null,
  status text default 'draft'::text not null,
  title text not null,
  summary jsonb default '{}'::jsonb not null,
  content jsonb default '{}'::jsonb not null,
  source text default 'builtin'::text not null,
  needs_review boolean default false not null,
  created_by uuid,
  created_at timestamp with time zone default now() not null,
  published_at timestamp with time zone,
  constraint member_plans_pkey PRIMARY KEY (id),
  constraint member_plans_kind_check CHECK ((kind = ANY (ARRAY['diet'::text, 'workout'::text]))),
  constraint member_plans_source_check CHECK ((source = ANY (ARRAY['builtin'::text, 'ai'::text]))),
  constraint member_plans_status_check CHECK ((status = ANY (ARRAY['draft'::text, 'published'::text, 'archived'::text])))
);
create table public.member_progress (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  member_id uuid not null,
  measured_on date default CURRENT_DATE not null,
  weight_kg numeric(5,1),
  body_fat_pct numeric(4,1),
  chest_cm numeric(5,1),
  waist_cm numeric(5,1),
  hips_cm numeric(5,1),
  arm_cm numeric(5,1),
  thigh_cm numeric(5,1),
  note text,
  by_member boolean default false not null,
  created_by uuid default auth.uid(),
  created_at timestamp with time zone default now() not null,
  constraint member_progress_pkey PRIMARY KEY (id),
  constraint member_progress_arm_cm_check CHECK (((arm_cm >= (10)::numeric) AND (arm_cm <= (250)::numeric))),
  constraint member_progress_body_fat_pct_check CHECK (((body_fat_pct >= (2)::numeric) AND (body_fat_pct <= (70)::numeric))),
  constraint member_progress_chest_cm_check CHECK (((chest_cm >= (10)::numeric) AND (chest_cm <= (250)::numeric))),
  constraint member_progress_has_value CHECK ((num_nonnulls(weight_kg, body_fat_pct, chest_cm, waist_cm, hips_cm, arm_cm, thigh_cm) >= 1)),
  constraint member_progress_hips_cm_check CHECK (((hips_cm >= (10)::numeric) AND (hips_cm <= (250)::numeric))),
  constraint member_progress_not_future CHECK ((measured_on <= (CURRENT_DATE + 1))),
  constraint member_progress_note_check CHECK ((char_length(note) <= 300)),
  constraint member_progress_thigh_cm_check CHECK (((thigh_cm >= (10)::numeric) AND (thigh_cm <= (250)::numeric))),
  constraint member_progress_waist_cm_check CHECK (((waist_cm >= (10)::numeric) AND (waist_cm <= (250)::numeric))),
  constraint member_progress_weight_kg_check CHECK (((weight_kg >= (20)::numeric) AND (weight_kg <= (400)::numeric)))
);
create table public.member_sleep (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  member_id uuid not null,
  slept_on date not null,
  hours numeric(3,1) not null,
  quality integer,
  created_at timestamp with time zone default now() not null,
  constraint member_sleep_pkey PRIMARY KEY (id),
  constraint member_sleep_member_id_slept_on_key UNIQUE (member_id, slept_on),
  constraint member_sleep_hours_check CHECK (((hours >= 0.5) AND (hours <= (16)::numeric))),
  constraint member_sleep_quality_check CHECK (((quality IS NULL) OR ((quality >= 1) AND (quality <= 5)))),
  constraint member_sleep_slept_on_check CHECK ((slept_on <= (((now() AT TIME ZONE 'Asia/Kolkata'::text))::date + 1)))
);
create table public.member_water (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  member_id uuid not null,
  drunk_on date default ((now() AT TIME ZONE 'Asia/Kolkata'::text))::date not null,
  amount_ml integer not null,
  created_at timestamp with time zone default now() not null,
  constraint member_water_pkey PRIMARY KEY (id),
  constraint member_water_amount_ml_check CHECK (((amount_ml >= 50) AND (amount_ml <= 2000))),
  constraint member_water_drunk_on_check CHECK ((drunk_on <= (((now() AT TIME ZONE 'Asia/Kolkata'::text))::date + 1)))
);
create table public.member_workouts (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  member_id uuid not null,
  done_on date default ((now() AT TIME ZONE 'Asia/Kolkata'::text))::date not null,
  exercise text not null,
  sets integer not null,
  reps integer not null,
  weight_kg numeric(6,2) default 0 not null,
  note text,
  created_at timestamp with time zone default now() not null,
  constraint member_workouts_pkey PRIMARY KEY (id),
  constraint member_workouts_done_on_check CHECK ((done_on <= (((now() AT TIME ZONE 'Asia/Kolkata'::text))::date + 1))),
  constraint member_workouts_exercise_check CHECK (((char_length(btrim(exercise)) >= 1) AND (char_length(btrim(exercise)) <= 80))),
  constraint member_workouts_note_check CHECK (((note IS NULL) OR (char_length(note) <= 200))),
  constraint member_workouts_reps_check CHECK (((reps >= 1) AND (reps <= 200))),
  constraint member_workouts_sets_check CHECK (((sets >= 1) AND (sets <= 30))),
  constraint member_workouts_weight_kg_check CHECK (((weight_kg >= (0)::numeric) AND (weight_kg <= (1000)::numeric)))
);
create table public.members (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  profile_id uuid,
  name text not null,
  phone text,
  gender text,
  goal text,
  plan_id uuid,
  start_date date,
  end_date date,
  status text default 'Active'::text not null,
  joined_on date default ((now() AT TIME ZONE 'Asia/Kolkata'::text))::date not null,
  notes text,
  reminded_on date,
  photo_path text,
  wa_opt_out boolean default false not null,
  trainer_id uuid,
  trainer_name text,
  dob date,
  referred_by uuid,
  leaderboard_opt_in boolean default false not null,
  constraint members_pkey PRIMARY KEY (id),
  constraint members_id_gym_id_key UNIQUE (id, gym_id),
  constraint members_dob_check CHECK (((dob >= '1900-01-01'::date) AND (dob <= '2100-01-01'::date))),
  constraint members_name_check CHECK (((char_length(name) >= 1) AND (char_length(name) <= 120))),
  constraint members_status_check CHECK ((status = ANY (ARRAY['Active'::text, 'Frozen'::text, 'Cancelled'::text])))
);
create table public.offers (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  name text not null,
  kind text not null,
  value numeric not null,
  plan_id uuid,
  starts_on date,
  ends_on date,
  active boolean default true not null,
  note text,
  created_at timestamp with time zone default now() not null,
  constraint offers_pkey PRIMARY KEY (id),
  constraint offers_check CHECK (((kind <> 'percent'::text) OR (value <= (100)::numeric))),
  constraint offers_check1 CHECK (((ends_on IS NULL) OR (starts_on IS NULL) OR (ends_on >= starts_on))),
  constraint offers_kind_check CHECK ((kind = ANY (ARRAY['percent'::text, 'flat'::text]))),
  constraint offers_name_check CHECK (((length(btrim(name)) >= 2) AND (length(btrim(name)) <= 80))),
  constraint offers_value_check CHECK ((value > (0)::numeric))
);
create table public.online_orders (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  invoice_id uuid not null,
  member_id uuid not null,
  amount numeric(12,2) not null,
  status text default 'created'::text not null,
  rz_link_id text,
  rz_payment_id text,
  short_url text,
  payment_id uuid,
  note text,
  created_by uuid default auth.uid(),
  created_at timestamp with time zone default now() not null,
  paid_at timestamp with time zone,
  transfer_status text,
  transfer_id text,
  transfer_amount numeric(12,2),
  transfer_error text,
  transfer_at timestamp with time zone,
  constraint online_orders_pkey PRIMARY KEY (id),
  constraint online_orders_rz_link_id_key UNIQUE (rz_link_id),
  constraint online_orders_rz_payment_id_key UNIQUE (rz_payment_id),
  constraint online_orders_amount_check CHECK ((amount >= (1)::numeric)),
  constraint online_orders_status_check CHECK ((status = ANY (ARRAY['created'::text, 'paid'::text, 'review'::text, 'closed'::text]))),
  constraint online_orders_transfer_status_check CHECK (((transfer_status IS NULL) OR (transfer_status = ANY (ARRAY['routing'::text, 'created'::text, 'pending'::text, 'processed'::text, 'failed'::text, 'reversed'::text, 'partially_reversed'::text]))))
);
create table public.online_pay (
  gym_id uuid not null,
  enabled boolean default false not null,
  updated_at timestamp with time zone default now() not null,
  constraint online_pay_pkey PRIMARY KEY (gym_id)
);
create table public.operator_actions (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  kind text not null,
  subject_id uuid not null,
  member_id uuid,
  detail jsonb default '{}'::jsonb not null,
  status text default 'proposed'::text not null,
  created_at timestamp with time zone default now() not null,
  decided_by uuid,
  decided_at timestamp with time zone,
  constraint operator_actions_pkey PRIMARY KEY (id),
  constraint operator_actions_kind_check CHECK ((kind = ANY (ARRAY['lead_followup'::text, 'expiry_nudge'::text, 'dues_nudge'::text]))),
  constraint operator_actions_status_check CHECK ((status = ANY (ARRAY['proposed'::text, 'done'::text, 'skipped'::text, 'expired'::text])))
);
create table public.operator_settings (
  gym_id uuid not null,
  enabled boolean default false not null,
  lead_followups boolean default true not null,
  expiry_nudges boolean default true not null,
  dues_nudges boolean default true not null,
  lead_stale_days integer default 3 not null,
  updated_at timestamp with time zone default now() not null,
  constraint operator_settings_pkey PRIMARY KEY (gym_id),
  constraint operator_settings_lead_stale_days_check CHECK (((lead_stale_days >= 1) AND (lead_stale_days <= 14)))
);
create table public.payment_ledger (
  id bigint generated always as identity not null,
  gym_id uuid not null,
  seq integer not null,
  payment_id uuid not null,
  no text not null,
  member_id uuid not null,
  amount numeric(12,2) not null,
  method text not null,
  paid_on date not null,
  prev_mac text not null,
  mac text not null,
  at timestamp with time zone default now() not null,
  constraint payment_ledger_pkey PRIMARY KEY (id),
  constraint payment_ledger_gym_id_seq_key UNIQUE (gym_id, seq),
  constraint payment_ledger_payment_id_key UNIQUE (payment_id),
  constraint payment_ledger_mac_check CHECK ((mac ~ '^[0-9a-f]{64}$'::text)),
  constraint payment_ledger_seq_check CHECK ((seq > 0))
);
create table public.payments (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  no text,
  invoice_id uuid not null,
  member_id uuid not null,
  amount numeric(12,2) not null,
  method text not null,
  paid_on date default ((now() AT TIME ZONE 'Asia/Kolkata'::text))::date not null,
  ref text,
  created_by uuid default auth.uid(),
  created_at timestamp with time zone default now() not null,
  constraint payments_pkey PRIMARY KEY (id),
  constraint payments_gym_id_no_key UNIQUE (gym_id, no),
  constraint payments_id_gym_id_key UNIQUE (id, gym_id),
  constraint payments_amount_check CHECK ((amount > (0)::numeric)),
  constraint payments_method_check CHECK ((method = ANY (ARRAY['UPI'::text, 'Cash'::text, 'Card'::text, 'Bank'::text]))),
  constraint payments_no_present CHECK (((no IS NOT NULL) AND (btrim(no) <> ''::text)))
);
create table public.plans (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  name text not null,
  months integer not null,
  price numeric(12,2) not null,
  gst_pct numeric(5,2) default 18 not null,
  status text default 'Active'::text not null,
  constraint plans_pkey PRIMARY KEY (id),
  constraint plans_id_gym_id_key UNIQUE (id, gym_id),
  constraint plans_gst_pct_check CHECK (((gst_pct >= (0)::numeric) AND (gst_pct <= (40)::numeric))),
  constraint plans_months_check CHECK (((months >= 1) AND (months <= 60))),
  constraint plans_name_check CHECK (((char_length(name) >= 1) AND (char_length(name) <= 80))),
  constraint plans_price_check CHECK ((price >= (0)::numeric)),
  constraint plans_status_check CHECK ((status = ANY (ARRAY['Active'::text, 'Archived'::text])))
);
create table public.product_costs (
  product_id uuid not null,
  gym_id uuid not null,
  cost numeric(12,2) default 0 not null,
  constraint product_costs_pkey PRIMARY KEY (product_id),
  constraint product_costs_cost_check CHECK (((cost >= (0)::numeric) AND (cost < (10000000)::numeric)))
);
create table public.products (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  name text not null,
  category text default 'Other'::text not null,
  price numeric(12,2) not null,
  cost numeric(12,2) default 0 not null,
  stock integer default 0 not null,
  low_at integer default 3 not null,
  active boolean default true not null,
  created_at timestamp with time zone default now() not null,
  constraint products_pkey PRIMARY KEY (id),
  constraint products_gym_id_name_key UNIQUE (gym_id, name),
  constraint products_category_check CHECK ((category = ANY (ARRAY['Supplements'::text, 'Drinks'::text, 'Snacks'::text, 'Apparel'::text, 'Accessories'::text, 'Other'::text]))),
  constraint products_cost_check CHECK (((cost >= (0)::numeric) AND (cost < (10000000)::numeric))),
  constraint products_cost_unused CHECK ((cost = (0)::numeric)),
  constraint products_low_at_check CHECK (((low_at >= 0) AND (low_at < 100000))),
  constraint products_name_check CHECK (((char_length(btrim(name)) >= 1) AND (char_length(btrim(name)) <= 120))),
  constraint products_price_check CHECK (((price > (0)::numeric) AND (price < (10000000)::numeric))),
  constraint products_stock_check CHECK (((stock >= 0) AND (stock < 1000000)))
);
create table public.profiles (
  id uuid not null,
  gym_id uuid,
  role text default 'member'::text not null,
  full_name text,
  phone text,
  created_at timestamp with time zone default now() not null,
  email text,
  constraint profiles_pkey PRIMARY KEY (id),
  constraint profiles_role_check CHECK ((role = ANY (ARRAY['super_admin'::text, 'gym_admin'::text, 'trainer'::text, 'member'::text]))),
  constraint super_admin_has_no_gym CHECK (((role <> 'super_admin'::text) OR (gym_id IS NULL)))
);
create table public.push_config (
  id integer not null,
  public_key text not null,
  private_key text not null,
  created_at timestamp with time zone default now() not null,
  constraint push_config_pkey PRIMARY KEY (id),
  constraint push_config_id_check CHECK ((id = 1))
);
create table public.push_outbox (
  id bigint default nextval('push_outbox_id_seq'::regclass) not null,
  gym_id uuid not null,
  profile_id uuid not null,
  kind text not null,
  dedupe_key text not null,
  title text not null,
  body text not null,
  url text default '/'::text not null,
  status text default 'queued'::text not null,
  attempts integer default 0 not null,
  claimed_at timestamp with time zone,
  error text,
  created_at timestamp with time zone default now() not null,
  sent_at timestamp with time zone,
  constraint push_outbox_pkey PRIMARY KEY (id),
  constraint push_outbox_gym_id_dedupe_key_key UNIQUE (gym_id, dedupe_key),
  constraint push_outbox_kind_check CHECK ((kind = ANY (ARRAY['receipt'::text, 'expiry'::text, 'announce'::text, 'test'::text, 'emi'::text]))),
  constraint push_outbox_status_check CHECK ((status = ANY (ARRAY['queued'::text, 'sent'::text, 'failed'::text, 'skipped'::text])))
);
create table public.push_subs (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  profile_id uuid not null,
  endpoint text not null,
  p256dh text not null,
  auth text not null,
  created_at timestamp with time zone default now() not null,
  last_ok_at timestamp with time zone,
  fails integer default 0 not null,
  constraint push_subs_pkey PRIMARY KEY (id),
  constraint push_subs_endpoint_key UNIQUE (endpoint),
  constraint push_subs_auth_check CHECK (((length(auth) >= 8) AND (length(auth) <= 100))),
  constraint push_subs_endpoint_check CHECK (((endpoint ~~ 'https://%'::text) AND (length(endpoint) <= 800))),
  constraint push_subs_p256dh_check CHECK (((length(p256dh) >= 20) AND (length(p256dh) <= 200)))
);
create table public.referral_rewards (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  referred_id uuid not null,
  referrer_id uuid not null,
  days integer not null,
  granted_on date default ((now() AT TIME ZONE 'Asia/Kolkata'::text))::date not null,
  created_by uuid,
  created_at timestamp with time zone default now() not null,
  constraint referral_rewards_pkey PRIMARY KEY (id),
  constraint referral_rewards_referred_id_key UNIQUE (referred_id),
  constraint referral_rewards_days_check CHECK (((days >= 1) AND (days <= 365)))
);
create table public.salary_payments (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  staff_id uuid not null,
  month text not null,
  kind text default 'salary'::text not null,
  amount numeric(12,2) not null,
  method text default 'Cash'::text not null,
  paid_on date default ((now() AT TIME ZONE 'Asia/Kolkata'::text))::date not null,
  note text,
  created_by uuid default auth.uid(),
  created_at timestamp with time zone default now() not null,
  constraint salary_payments_pkey PRIMARY KEY (id),
  constraint salary_payments_amount_check CHECK (((amount > (0)::numeric) AND (amount < (10000000)::numeric))),
  constraint salary_payments_kind_check CHECK ((kind = ANY (ARRAY['salary'::text, 'advance'::text, 'bonus'::text]))),
  constraint salary_payments_method_check CHECK ((method = ANY (ARRAY['UPI'::text, 'Cash'::text, 'Card'::text, 'Bank'::text]))),
  constraint salary_payments_month_check CHECK ((month ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'::text)),
  constraint salary_payments_note_check CHECK (((note IS NULL) OR (char_length(note) <= 300)))
);
create table public.sale_costs (
  sale_id uuid not null,
  gym_id uuid not null,
  unit_cost numeric(12,2) default 0 not null,
  constraint sale_costs_pkey PRIMARY KEY (sale_id),
  constraint sale_costs_unit_cost_check CHECK (((unit_cost >= (0)::numeric) AND (unit_cost < (10000000)::numeric)))
);
create table public.sales (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  product_id uuid,
  product_name text not null,
  qty integer not null,
  unit_price numeric(12,2) not null,
  unit_cost numeric(12,2) default 0 not null,
  total numeric(14,2) not null,
  method text not null,
  member_id uuid,
  sold_on date default ((now() AT TIME ZONE 'Asia/Kolkata'::text))::date not null,
  sold_by uuid default auth.uid(),
  voided_at timestamp with time zone,
  created_at timestamp with time zone default now() not null,
  constraint sales_pkey PRIMARY KEY (id),
  constraint sales_method_check CHECK ((method = ANY (ARRAY['UPI'::text, 'Cash'::text, 'Card'::text, 'Bank'::text]))),
  constraint sales_qty_check CHECK (((qty > 0) AND (qty <= 1000))),
  constraint sales_total_check CHECK ((total > (0)::numeric)),
  constraint sales_unit_cost_check CHECK ((unit_cost >= (0)::numeric)),
  constraint sales_unit_cost_unused CHECK ((unit_cost = (0)::numeric)),
  constraint sales_unit_price_check CHECK ((unit_price > (0)::numeric))
);
create table public.social_profiles (
  id uuid default gen_random_uuid() not null,
  gym_id uuid,
  whatsapp text,
  instagram text,
  facebook text,
  youtube text,
  videos jsonb default '[]'::jsonb not null,
  updated_at timestamp with time zone default now() not null,
  updated_by uuid,
  constraint social_profiles_pkey PRIMARY KEY (id),
  constraint social_facebook_chk CHECK (((facebook IS NULL) OR (facebook ~ '^https://(www\.facebook\.com/(profile\.php\?id=[0-9]{5,20}|[A-Za-z0-9._%-]{1,100}(/[A-Za-z0-9._%-]{1,100}){0,2})|fb\.me/[A-Za-z0-9._-]{1,60})$'::text))),
  constraint social_instagram_chk CHECK (((instagram IS NULL) OR (instagram ~ '^https://www\.instagram\.com/[a-z0-9._]{1,30}/$'::text))),
  constraint social_videos_chk CHECK (private.social_videos_ok(videos)),
  constraint social_whatsapp_chk CHECK (((whatsapp IS NULL) OR (whatsapp ~ '^https://(wa\.me/([0-9]{10,15}|message/[A-Za-z0-9]{10,20})|chat\.whatsapp\.com/[A-Za-z0-9]{10,40}|whatsapp\.com/channel/[A-Za-z0-9]{10,40})$'::text))),
  constraint social_youtube_chk CHECK (((youtube IS NULL) OR (youtube ~ '^https://www\.youtube\.com/(@[A-Za-z0-9._-]{3,30}|channel/UC[A-Za-z0-9_-]{22}|c/[A-Za-z0-9._%-]{1,60}|user/[A-Za-z0-9._%-]{1,60})$'::text)))
);
create table public.staff_attendance (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  staff_id uuid not null,
  day date not null,
  status text not null,
  marked_by uuid default auth.uid(),
  updated_at timestamp with time zone default now() not null,
  constraint staff_attendance_pkey PRIMARY KEY (id),
  constraint staff_attendance_staff_id_day_key UNIQUE (staff_id, day),
  constraint staff_attendance_status_check CHECK ((status = ANY (ARRAY['present'::text, 'half'::text, 'leave'::text, 'absent'::text])))
);
create table public.staff_members (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  name text not null,
  job text default 'Trainer'::text not null,
  phone text,
  monthly_salary numeric(12,2) default 0 not null,
  joined_on date default ((now() AT TIME ZONE 'Asia/Kolkata'::text))::date not null,
  active boolean default true not null,
  note text,
  created_at timestamp with time zone default now() not null,
  shift text default 'full'::text not null,
  weekly_off smallint,
  constraint staff_members_pkey PRIMARY KEY (id),
  constraint staff_members_job_check CHECK ((job = ANY (ARRAY['Trainer'::text, 'Manager'::text, 'Receptionist'::text, 'Cleaner'::text, 'Other'::text]))),
  constraint staff_members_monthly_salary_check CHECK (((monthly_salary >= (0)::numeric) AND (monthly_salary < (10000000)::numeric))),
  constraint staff_members_name_check CHECK (((char_length(btrim(name)) >= 1) AND (char_length(btrim(name)) <= 120))),
  constraint staff_members_note_check CHECK (((note IS NULL) OR (char_length(note) <= 300))),
  constraint staff_members_phone_check CHECK (((phone IS NULL) OR (char_length(phone) <= 20))),
  constraint staff_members_shift_check CHECK ((shift = ANY (ARRAY['full'::text, 'morning'::text, 'evening'::text]))),
  constraint staff_members_weekly_off_check CHECK (((weekly_off >= 0) AND (weekly_off <= 6)))
);
create table public.trainer_commission (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  trainer_id uuid not null,
  pct numeric(5,2) not null,
  updated_at timestamp with time zone default now() not null,
  constraint trainer_commission_pkey PRIMARY KEY (id),
  constraint trainer_commission_gym_id_trainer_id_key UNIQUE (gym_id, trainer_id),
  constraint trainer_commission_pct_check CHECK (((pct >= (0)::numeric) AND (pct <= (100)::numeric)))
);
create table public.visits (
  id uuid default gen_random_uuid() not null,
  gym_id uuid not null,
  member_id uuid not null,
  in_at timestamp with time zone default now() not null,
  out_at timestamp with time zone,
  via text default 'staff'::text not null,
  geo_m integer,
  constraint visits_pkey PRIMARY KEY (id),
  constraint visits_check CHECK (((out_at IS NULL) OR (out_at >= in_at))),
  constraint visits_via_check CHECK ((via = ANY (ARRAY['staff'::text, 'qr'::text, 'geo'::text])))
);
create table public.wa_log (
  id bigint generated always as identity not null,
  gym_id uuid not null,
  member_id uuid,
  kind text not null,
  dedupe_key text not null,
  to_phone text not null,
  params jsonb default '[]'::jsonb not null,
  status text default 'queued'::text not null,
  attempts integer default 0 not null,
  claimed_at timestamp with time zone,
  error text,
  wa_message_id text,
  created_at timestamp with time zone default now() not null,
  sent_at timestamp with time zone,
  constraint wa_log_pkey PRIMARY KEY (id),
  constraint wa_log_gym_id_dedupe_key_key UNIQUE (gym_id, dedupe_key),
  constraint wa_log_kind_check CHECK ((kind = ANY (ARRAY['receipt'::text, 'expiry'::text, 'dues'::text, 'test'::text]))),
  constraint wa_log_status_check CHECK ((status = ANY (ARRAY['queued'::text, 'sent'::text, 'failed'::text, 'skipped'::text])))
);
create table public.wa_settings (
  gym_id uuid not null,
  auto_receipt boolean default false not null,
  auto_expiry boolean default false not null,
  expiry_days integer default 2 not null,
  auto_dues boolean default false not null,
  dues_every_days integer default 7 not null,
  tpl_receipt text default 'fee_receipt'::text not null,
  tpl_expiry text default 'membership_expiry'::text not null,
  tpl_dues text default 'fee_due'::text not null,
  tpl_lang text default 'hi'::text not null,
  updated_at timestamp with time zone default now() not null,
  constraint wa_settings_pkey PRIMARY KEY (gym_id),
  constraint wa_settings_dues_every_days_check CHECK (((dues_every_days >= 1) AND (dues_every_days <= 30))),
  constraint wa_settings_expiry_days_check CHECK (((expiry_days >= 1) AND (expiry_days <= 14))),
  constraint wa_settings_tpl_dues_check CHECK ((tpl_dues ~ '^[a-z0-9_]{1,80}$'::text)),
  constraint wa_settings_tpl_expiry_check CHECK ((tpl_expiry ~ '^[a-z0-9_]{1,80}$'::text)),
  constraint wa_settings_tpl_lang_check CHECK ((tpl_lang ~ '^[a-z]{2}(_[A-Z]{2})?$'::text)),
  constraint wa_settings_tpl_receipt_check CHECK ((tpl_receipt ~ '^[a-z0-9_]{1,80}$'::text))
);

alter sequence public.push_outbox_id_seq owned by public.push_outbox.id;

-- ---------------------------------------------------------------- foreign keys (99)
alter table only public.ai_actions add constraint ai_actions_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.ai_actions add constraint ai_actions_lead_id_fkey FOREIGN KEY (lead_id) REFERENCES leads(id) ON DELETE CASCADE;
alter table only public.ai_actions add constraint ai_actions_member_id_fkey FOREIGN KEY (member_id) REFERENCES members(id) ON DELETE CASCADE;
alter table only public.ai_settings add constraint ai_settings_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.ai_usage add constraint ai_usage_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.class_bookings add constraint class_bookings_class_id_fkey FOREIGN KEY (class_id) REFERENCES gym_classes(id) ON DELETE RESTRICT;
alter table only public.class_bookings add constraint class_bookings_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.class_bookings add constraint class_bookings_member_id_fkey FOREIGN KEY (member_id) REFERENCES members(id) ON DELETE CASCADE;
alter table only public.coach_messages add constraint coach_messages_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.coach_messages add constraint coach_messages_profile_id_fkey FOREIGN KEY (profile_id) REFERENCES profiles(id) ON DELETE CASCADE;
alter table only public.coach_settings add constraint coach_settings_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.daily_summaries add constraint daily_summaries_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.deletion_requests add constraint deletion_requests_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.deletion_requests add constraint deletion_requests_handled_by_fkey FOREIGN KEY (handled_by) REFERENCES profiles(id) ON DELETE SET NULL;
alter table only public.deletion_requests add constraint deletion_requests_member_id_fkey FOREIGN KEY (member_id) REFERENCES members(id) ON DELETE CASCADE;
alter table only public.deletion_requests add constraint deletion_requests_requested_by_fkey FOREIGN KEY (requested_by) REFERENCES profiles(id) ON DELETE SET NULL;
alter table only public.emi_installments add constraint emi_installments_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.emi_installments add constraint emi_installments_member_id_fkey FOREIGN KEY (member_id) REFERENCES members(id) ON DELETE CASCADE;
alter table only public.emi_installments add constraint emi_installments_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES emi_plans(id) ON DELETE CASCADE;
alter table only public.emi_plans add constraint emi_plans_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.emi_plans add constraint emi_plans_invoice_id_fkey FOREIGN KEY (invoice_id) REFERENCES invoices(id) ON DELETE CASCADE;
alter table only public.emi_plans add constraint emi_plans_member_id_fkey FOREIGN KEY (member_id) REFERENCES members(id) ON DELETE CASCADE;
alter table only public.expenses add constraint expenses_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table only public.expenses add constraint expenses_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.gym_classes add constraint gym_classes_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.gym_equipment add constraint gym_equipment_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.gym_profile add constraint gym_profile_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.gym_tasks add constraint gym_tasks_assigned_to_fkey FOREIGN KEY (assigned_to) REFERENCES profiles(id) ON DELETE SET NULL;
alter table only public.gym_tasks add constraint gym_tasks_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.invoices add constraint invoices_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE RESTRICT;
alter table only public.invoices add constraint invoices_member_id_gym_id_fkey FOREIGN KEY (member_id, gym_id) REFERENCES members(id, gym_id);
alter table only public.leads add constraint leads_converted_member_id_fkey FOREIGN KEY (converted_member_id) REFERENCES members(id) ON DELETE SET NULL;
alter table only public.leads add constraint leads_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table only public.leads add constraint leads_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.member_fit add constraint member_fit_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.member_fit add constraint member_fit_member_id_fkey FOREIGN KEY (member_id) REFERENCES members(id) ON DELETE CASCADE;
alter table only public.member_freezes add constraint member_freezes_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.member_freezes add constraint member_freezes_member_id_fkey FOREIGN KEY (member_id) REFERENCES members(id) ON DELETE CASCADE;
alter table only public.member_meals add constraint member_meals_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.member_meals add constraint member_meals_member_id_fkey FOREIGN KEY (member_id) REFERENCES members(id) ON DELETE CASCADE;
alter table only public.member_plans add constraint member_plans_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.member_plans add constraint member_plans_member_id_fkey FOREIGN KEY (member_id) REFERENCES members(id) ON DELETE CASCADE;
alter table only public.member_progress add constraint member_progress_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.member_progress add constraint member_progress_member_id_fkey FOREIGN KEY (member_id) REFERENCES members(id) ON DELETE CASCADE;
alter table only public.member_sleep add constraint member_sleep_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.member_sleep add constraint member_sleep_member_id_fkey FOREIGN KEY (member_id) REFERENCES members(id) ON DELETE CASCADE;
alter table only public.member_water add constraint member_water_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.member_water add constraint member_water_member_id_fkey FOREIGN KEY (member_id) REFERENCES members(id) ON DELETE CASCADE;
alter table only public.member_workouts add constraint member_workouts_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.member_workouts add constraint member_workouts_member_id_fkey FOREIGN KEY (member_id) REFERENCES members(id) ON DELETE CASCADE;
alter table only public.members add constraint members_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE RESTRICT;
alter table only public.members add constraint members_plan_id_gym_id_fkey FOREIGN KEY (plan_id, gym_id) REFERENCES plans(id, gym_id);
alter table only public.members add constraint members_profile_id_fkey FOREIGN KEY (profile_id) REFERENCES profiles(id) ON DELETE SET NULL;
alter table only public.members add constraint members_referred_by_fkey FOREIGN KEY (referred_by) REFERENCES members(id) ON DELETE SET NULL;
alter table only public.members add constraint members_trainer_id_fkey FOREIGN KEY (trainer_id) REFERENCES profiles(id) ON DELETE SET NULL;
alter table only public.offers add constraint offers_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.offers add constraint offers_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES plans(id);
alter table only public.online_orders add constraint online_orders_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE RESTRICT;
alter table only public.online_orders add constraint online_orders_invoice_id_gym_id_fkey FOREIGN KEY (invoice_id, gym_id) REFERENCES invoices(id, gym_id);
alter table only public.online_orders add constraint online_orders_member_id_gym_id_fkey FOREIGN KEY (member_id, gym_id) REFERENCES members(id, gym_id);
alter table only public.online_pay add constraint online_pay_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.operator_actions add constraint operator_actions_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.operator_actions add constraint operator_actions_member_id_fkey FOREIGN KEY (member_id) REFERENCES members(id) ON DELETE CASCADE;
alter table only public.operator_settings add constraint operator_settings_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.payment_ledger add constraint payment_ledger_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE RESTRICT;
alter table only public.payment_ledger add constraint payment_ledger_payment_id_gym_id_fkey FOREIGN KEY (payment_id, gym_id) REFERENCES payments(id, gym_id);
alter table only public.payments add constraint payments_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE RESTRICT;
alter table only public.payments add constraint payments_invoice_id_gym_id_fkey FOREIGN KEY (invoice_id, gym_id) REFERENCES invoices(id, gym_id);
alter table only public.payments add constraint payments_member_id_gym_id_fkey FOREIGN KEY (member_id, gym_id) REFERENCES members(id, gym_id);
alter table only public.plans add constraint plans_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE RESTRICT;
alter table only public.product_costs add constraint product_costs_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.product_costs add constraint product_costs_product_id_fkey FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE;
alter table only public.products add constraint products_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.profiles add constraint profiles_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE RESTRICT;
alter table only public.profiles add constraint profiles_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;
alter table only public.push_outbox add constraint push_outbox_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.push_outbox add constraint push_outbox_profile_id_fkey FOREIGN KEY (profile_id) REFERENCES profiles(id) ON DELETE CASCADE;
alter table only public.push_subs add constraint push_subs_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.push_subs add constraint push_subs_profile_id_fkey FOREIGN KEY (profile_id) REFERENCES profiles(id) ON DELETE CASCADE;
alter table only public.referral_rewards add constraint referral_rewards_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.referral_rewards add constraint referral_rewards_referred_id_fkey FOREIGN KEY (referred_id) REFERENCES members(id) ON DELETE CASCADE;
alter table only public.referral_rewards add constraint referral_rewards_referrer_id_fkey FOREIGN KEY (referrer_id) REFERENCES members(id) ON DELETE CASCADE;
alter table only public.salary_payments add constraint salary_payments_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.salary_payments add constraint salary_payments_staff_id_fkey FOREIGN KEY (staff_id) REFERENCES staff_members(id) ON DELETE RESTRICT;
alter table only public.sale_costs add constraint sale_costs_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.sale_costs add constraint sale_costs_sale_id_fkey FOREIGN KEY (sale_id) REFERENCES sales(id) ON DELETE CASCADE;
alter table only public.sales add constraint sales_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.sales add constraint sales_member_id_fkey FOREIGN KEY (member_id) REFERENCES members(id) ON DELETE SET NULL;
alter table only public.sales add constraint sales_product_id_fkey FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE SET NULL;
alter table only public.social_profiles add constraint social_profiles_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.staff_attendance add constraint staff_attendance_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.staff_attendance add constraint staff_attendance_staff_id_fkey FOREIGN KEY (staff_id) REFERENCES staff_members(id) ON DELETE CASCADE;
alter table only public.staff_members add constraint staff_members_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.trainer_commission add constraint trainer_commission_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.trainer_commission add constraint trainer_commission_trainer_id_fkey FOREIGN KEY (trainer_id) REFERENCES profiles(id) ON DELETE CASCADE;
alter table only public.visits add constraint visits_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE RESTRICT;
alter table only public.visits add constraint visits_member_id_gym_id_fkey FOREIGN KEY (member_id, gym_id) REFERENCES members(id, gym_id);
alter table only public.wa_log add constraint wa_log_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;
alter table only public.wa_settings add constraint wa_settings_gym_id_fkey FOREIGN KEY (gym_id) REFERENCES gyms(id) ON DELETE CASCADE;

-- ---------------------------------------------------------------- indexes that are not backing a constraint (91)
CREATE INDEX ai_actions_gym_idx ON public.ai_actions USING btree (gym_id, status, created_at DESC);
CREATE INDEX ai_actions_lead_idx ON public.ai_actions USING btree (lead_id) WHERE (lead_id IS NOT NULL);
CREATE INDEX ai_actions_member_idx ON public.ai_actions USING btree (member_id) WHERE (member_id IS NOT NULL);
CREATE UNIQUE INDEX ai_actions_open_uq ON public.ai_actions USING btree (gym_id, dedupe_key) WHERE (status = 'proposed'::text);
CREATE INDEX audit_gym_idx ON public.audit_log USING btree (gym_id, at DESC);
CREATE INDEX class_bookings_gym_id_idx ON public.class_bookings USING btree (gym_id);
CREATE INDEX class_bookings_member_idx ON public.class_bookings USING btree (member_id);
CREATE INDEX coach_messages_gym_idx ON public.coach_messages USING btree (gym_id, created_at);
CREATE INDEX coach_messages_profile_idx ON public.coach_messages USING btree (profile_id, id DESC);
CREATE UNIQUE INDEX deletion_one_pending ON public.deletion_requests USING btree (member_id) WHERE (status = 'pending'::text);
CREATE INDEX deletion_requests_gym_status_idx ON public.deletion_requests USING btree (gym_id, status);
CREATE INDEX deletion_requests_handled_by_idx ON public.deletion_requests USING btree (handled_by);
CREATE INDEX deletion_requests_requested_by_idx ON public.deletion_requests USING btree (requested_by);
CREATE INDEX emi_installments_gym_id_idx ON public.emi_installments USING btree (gym_id);
CREATE INDEX emi_installments_member_id_idx ON public.emi_installments USING btree (member_id);
CREATE INDEX emi_plans_gym_id_idx ON public.emi_plans USING btree (gym_id);
CREATE INDEX emi_plans_member_idx ON public.emi_plans USING btree (member_id, status);
CREATE UNIQUE INDEX emi_plans_one_active ON public.emi_plans USING btree (invoice_id) WHERE (status = 'active'::text);
CREATE INDEX expenses_created_by_idx ON public.expenses USING btree (created_by);
CREATE INDEX expenses_gym_date_idx ON public.expenses USING btree (gym_id, spent_on DESC);
CREATE INDEX gym_classes_gym_start_idx ON public.gym_classes USING btree (gym_id, starts_at);
CREATE INDEX gym_equipment_gym_idx ON public.gym_equipment USING btree (gym_id, name);
CREATE INDEX gym_tasks_assigned_to_idx ON public.gym_tasks USING btree (assigned_to);
CREATE INDEX gym_tasks_gym_idx ON public.gym_tasks USING btree (gym_id, done_at, due_on);
CREATE INDEX invoices_member_gym_idx ON public.invoices USING btree (member_id, gym_id);
CREATE INDEX invoices_member_idx ON public.invoices USING btree (gym_id, member_id);
CREATE INDEX leads_created_by_idx ON public.leads USING btree (created_by);
CREATE INDEX leads_gym_phone_idx ON public.leads USING btree (gym_id, phone);
CREATE INDEX leads_gym_stage_idx ON public.leads USING btree (gym_id, stage, follow_up_on);
CREATE INDEX leads_member_idx ON public.leads USING btree (converted_member_id) WHERE (converted_member_id IS NOT NULL);
CREATE INDEX member_fit_gym_idx ON public.member_fit USING btree (gym_id);
CREATE INDEX member_freezes_gym_id_idx ON public.member_freezes USING btree (gym_id);
CREATE INDEX member_freezes_member_idx ON public.member_freezes USING btree (member_id, started_on DESC);
CREATE UNIQUE INDEX member_freezes_one_open ON public.member_freezes USING btree (member_id) WHERE (ended_on IS NULL);
CREATE INDEX member_meals_gym_id_idx ON public.member_meals USING btree (gym_id);
CREATE INDEX member_meals_member_idx ON public.member_meals USING btree (member_id, eaten_on DESC);
CREATE INDEX member_plans_gym_idx ON public.member_plans USING btree (gym_id);
CREATE INDEX member_plans_member_idx ON public.member_plans USING btree (member_id, kind, created_at DESC);
CREATE INDEX member_progress_gym_idx ON public.member_progress USING btree (gym_id);
CREATE INDEX member_progress_member_idx ON public.member_progress USING btree (member_id, measured_on DESC);
CREATE INDEX member_sleep_gym_id_idx ON public.member_sleep USING btree (gym_id);
CREATE INDEX member_sleep_member_idx ON public.member_sleep USING btree (member_id, slept_on DESC);
CREATE INDEX member_water_gym_id_idx ON public.member_water USING btree (gym_id);
CREATE INDEX member_water_member_idx ON public.member_water USING btree (member_id, drunk_on DESC);
CREATE INDEX member_workouts_gym_id_idx ON public.member_workouts USING btree (gym_id);
CREATE INDEX member_workouts_member_idx ON public.member_workouts USING btree (member_id, done_on DESC);
CREATE INDEX members_gym_idx ON public.members USING btree (gym_id);
CREATE INDEX members_plan_idx ON public.members USING btree (plan_id, gym_id);
CREATE INDEX members_profile_idx ON public.members USING btree (profile_id);
CREATE INDEX members_referred_by_idx ON public.members USING btree (referred_by) WHERE (referred_by IS NOT NULL);
CREATE INDEX members_trainer_idx ON public.members USING btree (trainer_id) WHERE (trainer_id IS NOT NULL);
CREATE INDEX offers_gym_idx ON public.offers USING btree (gym_id);
CREATE INDEX offers_plan_idx ON public.offers USING btree (plan_id);
CREATE INDEX online_orders_gym_idx ON public.online_orders USING btree (gym_id, created_at DESC);
CREATE INDEX online_orders_invoice_id_gym_id_idx ON public.online_orders USING btree (invoice_id, gym_id);
CREATE INDEX online_orders_invoice_idx ON public.online_orders USING btree (invoice_id, status);
CREATE INDEX online_orders_member_id_gym_id_idx ON public.online_orders USING btree (member_id, gym_id);
CREATE INDEX operator_actions_gym_idx ON public.operator_actions USING btree (gym_id, status, created_at DESC);
CREATE INDEX operator_actions_member_idx ON public.operator_actions USING btree (member_id) WHERE (member_id IS NOT NULL);
CREATE UNIQUE INDEX operator_actions_open_uq ON public.operator_actions USING btree (gym_id, kind, subject_id) WHERE (status = 'proposed'::text);
CREATE INDEX ledger_payment_gym_idx ON public.payment_ledger USING btree (payment_id, gym_id);
CREATE INDEX payments_invoice_gym_idx ON public.payments USING btree (invoice_id, gym_id);
CREATE INDEX payments_invoice_idx ON public.payments USING btree (gym_id, invoice_id);
CREATE INDEX payments_member_gym_idx ON public.payments USING btree (member_id, gym_id);
CREATE INDEX payments_member_idx ON public.payments USING btree (gym_id, member_id);
CREATE INDEX plans_gym_idx ON public.plans USING btree (gym_id);
CREATE INDEX product_costs_gym_idx ON public.product_costs USING btree (gym_id);
CREATE INDEX products_gym_idx ON public.products USING btree (gym_id);
CREATE INDEX profiles_gym_idx ON public.profiles USING btree (gym_id);
CREATE INDEX push_outbox_gym_idx ON public.push_outbox USING btree (gym_id, created_at DESC);
CREATE INDEX push_outbox_profile_id_idx ON public.push_outbox USING btree (profile_id);
CREATE INDEX push_outbox_queue_idx ON public.push_outbox USING btree (status, attempts) WHERE (status = 'queued'::text);
CREATE INDEX push_subs_gym_idx ON public.push_subs USING btree (gym_id);
CREATE INDEX push_subs_profile_idx ON public.push_subs USING btree (profile_id);
CREATE INDEX referral_rewards_gym_id_idx ON public.referral_rewards USING btree (gym_id);
CREATE INDEX referral_rewards_referrer_idx ON public.referral_rewards USING btree (referrer_id);
CREATE INDEX salary_payments_gym_idx ON public.salary_payments USING btree (gym_id, month);
CREATE INDEX salary_payments_staff_idx ON public.salary_payments USING btree (staff_id);
CREATE INDEX sale_costs_gym_idx ON public.sale_costs USING btree (gym_id);
CREATE INDEX sales_gym_date_idx ON public.sales USING btree (gym_id, sold_on DESC);
CREATE INDEX sales_member_idx ON public.sales USING btree (member_id);
CREATE INDEX sales_product_idx ON public.sales USING btree (product_id);
CREATE UNIQUE INDEX social_profiles_gym_uq ON public.social_profiles USING btree (gym_id) WHERE (gym_id IS NOT NULL);
CREATE UNIQUE INDEX social_profiles_platform_uq ON public.social_profiles USING btree ((true)) WHERE (gym_id IS NULL);
CREATE INDEX staff_attendance_gym_day ON public.staff_attendance USING btree (gym_id, day DESC);
CREATE INDEX staff_members_gym_idx ON public.staff_members USING btree (gym_id);
CREATE INDEX trainer_commission_trainer_id_idx ON public.trainer_commission USING btree (trainer_id);
CREATE INDEX visits_member_gym_idx ON public.visits USING btree (member_id, gym_id);
CREATE INDEX visits_member_idx ON public.visits USING btree (gym_id, member_id, in_at DESC);
CREATE INDEX wa_log_gym_created_idx ON public.wa_log USING btree (gym_id, created_at DESC);
CREATE INDEX wa_log_queue_idx ON public.wa_log USING btree (status, attempts) WHERE (status = 'queued'::text);

-- ---------------------------------------------------------------- row level security (enabled on every table, none forced)
do $$
declare r record;
begin
  for r in select tablename from pg_tables where schemaname = 'public' loop
    execute format('alter table public.%I enable row level security', r.tablename);
  end loop;
end $$;
