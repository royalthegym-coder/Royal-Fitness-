-- Geo-fenced self check-in (2 Dec 2026).
-- A member opens the app at the gym, taps "I am at the gym", and the database decides whether the phone is inside the
-- gym's circle. The phone only reports its position; the distance is computed here, so a modified app cannot say "yes".
-- Honest limit: a phone can still fake its GPS (mock-location apps). This stops casual remote check-ins, not a determined
-- cheat. The owner can see the distance of every geo check-in (visits.geo_m) and switch the feature off at any time.
--
--   gyms.geo_lat / geo_lng / geo_radius_m / geo_checkin   the circle and the on/off switch (off by default)
--   visits.via / visits.geo_m                             how a visit was recorded and how far away the phone was
--   gym_set_geofence(...)                                 owner sets the circle
--   member_geo_checkin(lat, lng, accuracy)                member self check-in, returns {ok, reason, ...} and never raises
--                                                         for an ordinary refusal (too far, weak GPS, plan ended, ...)

alter table public.gyms
  add column if not exists geo_lat double precision,
  add column if not exists geo_lng double precision,
  add column if not exists geo_radius_m integer not null default 150,
  add column if not exists geo_checkin boolean not null default false;

do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'gyms_geo_check' and conrelid = 'public.gyms'::regclass) then
    alter table public.gyms add constraint gyms_geo_check check (
      (geo_lat is null or geo_lat between -90 and 90)
      and (geo_lng is null or geo_lng between -180 and 180)
      and geo_radius_m between 30 and 1000
      and (not geo_checkin or (geo_lat is not null and geo_lng is not null)));
  end if;
end $$;

alter table public.visits
  add column if not exists via text not null default 'staff',
  add column if not exists geo_m integer;

do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'visits_via_check' and conrelid = 'public.visits'::regclass) then
    alter table public.visits add constraint visits_via_check check (via in ('staff', 'qr', 'geo'));
  end if;
end $$;

-- great-circle distance in metres (haversine)
create or replace function private.geo_distance_m(lat1 double precision, lng1 double precision, lat2 double precision, lng2 double precision)
returns double precision
language sql
immutable
parallel safe
set search_path = ''
as $$
  select 2 * 6371000 * asin(least(1, sqrt(
    power(sin(radians(lat2 - lat1) / 2), 2)
    + cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lng2 - lng1) / 2), 2))))
$$;

create or replace function public.gym_set_geofence(p_lat double precision, p_lng double precision, p_radius integer, p_enabled boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare g uuid := private.my_gym();
begin
  if (select auth.uid()) is null or g is null or not private.is_admin_of(g) then raise exception 'not allowed' using errcode = '42501'; end if;
  if not private.gym_is_open(g) then raise exception 'gym is locked' using errcode = '42501'; end if;
  if p_radius is null or p_radius < 30 or p_radius > 1000 then raise exception 'radius must be 30 to 1000 metres'; end if;
  if coalesce(p_enabled, false) and (p_lat is null or p_lng is null) then raise exception 'set the gym location first'; end if;
  if p_lat is not null and p_lat not between -90 and 90 then raise exception 'latitude must be between -90 and 90'; end if;
  if p_lng is not null and p_lng not between -180 and 180 then raise exception 'longitude must be between -180 and 180'; end if;
  update public.gyms set geo_lat = p_lat, geo_lng = p_lng, geo_radius_m = p_radius, geo_checkin = coalesce(p_enabled, false) where id = g;
  insert into public.audit_log (actor, gym_id, action, detail)
  values ((select auth.uid()), g, 'gym_geofence', jsonb_build_object('enabled', coalesce(p_enabled, false), 'radius_m', p_radius, 'located', p_lat is not null));
end
$$;

create or replace function public.member_geo_checkin(p_lat double precision, p_lng double precision, p_accuracy double precision)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  u uuid := (select auth.uid());
  g uuid := private.my_gym();
  today date := (now() at time zone 'Asia/Kolkata')::date;
  gy record; m record; v record; d double precision; n integer;
begin
  if u is null or g is null then raise exception 'not allowed' using errcode = '42501'; end if;
  select * into m from public.members where profile_id = u and gym_id = g limit 1;
  if not found then raise exception 'not allowed' using errcode = '42501'; end if;   -- staff and unlinked logins have no member row

  select * into gy from public.gyms where id = g;
  if not private.gym_is_open(g) then return jsonb_build_object('ok', false, 'reason', 'gym_locked'); end if;
  if not gy.geo_checkin or gy.geo_lat is null or gy.geo_lng is null then return jsonb_build_object('ok', false, 'reason', 'off'); end if;
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    return jsonb_build_object('ok', false, 'reason', 'bad_location');
  end if;
  if m.status <> 'Active' or (m.end_date is not null and m.end_date < today) then return jsonb_build_object('ok', false, 'reason', 'inactive'); end if;
  if p_accuracy is null or p_accuracy < 0 or p_accuracy > 120 then return jsonb_build_object('ok', false, 'reason', 'weak_signal'); end if;

  d := private.geo_distance_m(p_lat, p_lng, gy.geo_lat, gy.geo_lng);
  if d > gy.geo_radius_m then
    return jsonb_build_object('ok', false, 'reason', 'too_far', 'distance_m', (round(d / 10) * 10)::integer, 'radius_m', gy.geo_radius_m);
  end if;

  -- already inside: an open visit from the last 4 hours counts, so a double tap or a second phone does nothing twice
  select * into v from public.visits where member_id = m.id and out_at is null and in_at > now() - interval '4 hours' order by in_at desc limit 1;
  if found then return jsonb_build_object('ok', true, 'already', true, 'in_at', v.in_at); end if;

  -- fair use: 4 self check-ins per day
  select count(*) into n from public.visits where member_id = m.id and via = 'geo' and (in_at at time zone 'Asia/Kolkata')::date = today;
  if n >= 4 then return jsonb_build_object('ok', false, 'reason', 'too_many'); end if;

  insert into public.visits (gym_id, member_id, via, geo_m) values (g, m.id, 'geo', round(d)::integer) returning * into v;
  return jsonb_build_object('ok', true, 'already', false, 'in_at', v.in_at, 'distance_m', round(d)::integer);
end
$$;

revoke all on function public.gym_set_geofence(double precision, double precision, integer, boolean) from public, anon;
revoke all on function public.member_geo_checkin(double precision, double precision, double precision) from public, anon;
grant execute on function public.gym_set_geofence(double precision, double precision, integer, boolean) to authenticated;
grant execute on function public.member_geo_checkin(double precision, double precision, double precision) to authenticated;
