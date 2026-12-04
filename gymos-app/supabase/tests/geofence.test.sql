\set ON_ERROR_STOP on
-- Geo check-in tests. Gym circle: 26.1400, 75.4000 (Jhunjhunu area), radius 150 m unless a test says otherwise.
-- 0.001 degrees of latitude is about 111 m, so 0.0005 is about 55 m (inside) and 0.0030 is about 333 m (outside).
create table public.t_ids (k text primary key, v uuid not null default gen_random_uuid());
create function public.t_id(k text) returns uuid language sql stable as $$ select v from public.t_ids where t_ids.k = $1 $$;
create function public.t_ok(b boolean, msg text) returns void language plpgsql as $$ begin if b is not true then raise exception 'TEST FAIL: %', msg; end if; end $$;
create function public.t_err(q text, expect text) returns void language plpgsql as $$
declare m text; begin
  begin execute q; exception when others then m := sqlerrm; end;
  if m is null then raise exception 'TEST FAIL: expected error "%" but none from %', expect, q; end if;
  if m not ilike '%' || expect || '%' then raise exception 'TEST FAIL: error "%" does not match "%" for %', m, expect, q; end if;
end $$;
create function public.t_as(u uuid) returns void language plpgsql as $$ begin perform set_config('request.jwt.claims', json_build_object('sub', u)::text, false); end $$;
create function public.t_reason(j jsonb) returns text language sql immutable as $$ select j ->> 'reason' $$;
grant select on public.t_ids to public;
grant execute on function public.t_id(text), public.t_ok(boolean, text), public.t_err(text, text), public.t_as(uuid), public.t_reason(jsonb) to public;

insert into public.t_ids (k) select unnest(array['g1','g2','a1','a2','t1','u_m1','u_m2','u_m3','u_m4','u_m5','m1','m2','m3','m4','m5']);
insert into public.gyms (id, name) select public.t_id(k), 'Gym ' || k from unnest(array['g1','g2']) k;
insert into public.profiles (id, gym_id, role) values
  (public.t_id('a1'), public.t_id('g1'), 'gym_admin'), (public.t_id('a2'), public.t_id('g2'), 'gym_admin'), (public.t_id('t1'), public.t_id('g1'), 'trainer'),
  (public.t_id('u_m1'), public.t_id('g1'), 'member'), (public.t_id('u_m2'), public.t_id('g1'), 'member'), (public.t_id('u_m3'), public.t_id('g1'), 'member'),
  (public.t_id('u_m4'), public.t_id('g1'), 'member'), (public.t_id('u_m5'), public.t_id('g2'), 'member');
insert into public.members (id, gym_id, profile_id, name, phone, end_date, status) values
  (public.t_id('m1'), public.t_id('g1'), public.t_id('u_m1'), 'Active One',  '9876543210', current_date + 30, 'Active'),
  (public.t_id('m2'), public.t_id('g1'), public.t_id('u_m2'), 'Expired Two', '9876543211', current_date - 2,  'Active'),
  (public.t_id('m3'), public.t_id('g1'), public.t_id('u_m3'), 'Frozen Three','9876543212', current_date + 30, 'Frozen'),
  (public.t_id('m4'), public.t_id('g1'), public.t_id('u_m4'), 'Active Four', '9876543213', current_date + 30, 'Active'),
  (public.t_id('m5'), public.t_id('g2'), public.t_id('u_m5'), 'Other Gym',   '9876543214', current_date + 30, 'Active');

-- ---------- owner side ----------
select public.t_as(public.t_id('a1'));
select public.t_err($$ select public.gym_set_geofence(26.14, 75.40, 20, true) $$, 'radius must be');
select public.t_err($$ select public.gym_set_geofence(26.14, 75.40, 5000, true) $$, 'radius must be');
select public.t_err($$ select public.gym_set_geofence(null, null, 150, true) $$, 'set the gym location first');
select public.t_err($$ select public.gym_set_geofence(95, 75.40, 150, true) $$, 'latitude');
select public.t_err($$ select public.gym_set_geofence(26.14, 200, 150, true) $$, 'longitude');
select public.t_as(public.t_id('t1'));
select public.t_err($$ select public.gym_set_geofence(26.14, 75.40, 150, true) $$, 'not allowed');   -- a trainer cannot move the circle
select public.t_as(public.t_id('u_m1'));
select public.t_err($$ select public.gym_set_geofence(26.14, 75.40, 150, true) $$, 'not allowed');   -- nor can a member
select public.t_as(public.t_id('a1'));
select public.gym_set_geofence(26.14, 75.40, 150, true);
select public.t_ok((select geo_checkin and geo_lat = 26.14 and geo_radius_m = 150 from public.gyms where id = public.t_id('g1')), 'circle saved');
select public.t_ok((select count(*) = 1 from public.audit_log where action = 'gym_geofence' and gym_id = public.t_id('g1')), 'audit row written');
select public.t_ok((select not geo_checkin from public.gyms where id = public.t_id('g2')), 'other gym untouched');

-- ---------- distance maths ----------
select public.t_ok(private.geo_distance_m(26.14, 75.40, 26.14, 75.40) = 0, 'zero distance');
select public.t_ok(abs(private.geo_distance_m(26.14, 75.40, 26.141, 75.40) - 111.2) < 1, 'one millidegree of latitude is about 111 m');
select public.t_ok(abs(private.geo_distance_m(0, 0, 0, 180) - 20015087) < 100, 'half the equator');

-- ---------- member side ----------
select public.t_as(public.t_id('u_m1'));
select public.t_ok(public.t_reason(public.member_geo_checkin(26.1400, 75.4000, 20)) is null and (public.member_geo_checkin(26.1400, 75.4000, 20) ->> 'ok')::boolean, 'inside, first check-in works');
select public.t_ok((select count(*) = 1 and bool_and(via = 'geo') and bool_and(gym_id = public.t_id('g1')) from public.visits where member_id = public.t_id('m1')), 'one geo visit with the right gym');
select public.t_ok((public.member_geo_checkin(26.1400, 75.4000, 20) ->> 'already')::boolean, 'a second tap says already inside');
select public.t_ok((select count(*) = 1 from public.visits where member_id = public.t_id('m1')), 'a second tap adds no visit');

-- far away, weak signal, bad input
select public.t_as(public.t_id('u_m4'));
select public.t_ok(public.t_reason(public.member_geo_checkin(26.1430, 75.4000, 20)) = 'too_far', 'about 333 m away is refused');
select public.t_ok((public.member_geo_checkin(26.1430, 75.4000, 20) ->> 'distance_m')::int between 300 and 360, 'the refusal reports the distance');
select public.t_ok(public.t_reason(public.member_geo_checkin(26.1400, 75.4000, 500)) = 'weak_signal', 'accuracy of 500 m is refused');
select public.t_ok(public.t_reason(public.member_geo_checkin(26.1400, 75.4000, null)) = 'weak_signal', 'no accuracy is refused');
select public.t_ok(public.t_reason(public.member_geo_checkin(null, 75.4000, 10)) = 'bad_location', 'null latitude is refused');
select public.t_ok(public.t_reason(public.member_geo_checkin(120, 75.4000, 10)) = 'bad_location', 'latitude 120 is refused');
select public.t_ok((select count(*) = 0 from public.visits where member_id = public.t_id('m4')), 'no refusal created a visit');
-- the edge of the circle: about 148 m inside, about 160 m outside (0.00133 / 0.00144 degrees of latitude)
select public.t_ok((public.member_geo_checkin(26.14133, 75.4000, 10) ->> 'ok')::boolean, 'about 148 m is inside a 150 m circle');
delete from public.visits where member_id = public.t_id('m4');
select public.t_ok(public.t_reason(public.member_geo_checkin(26.14144, 75.4000, 10)) = 'too_far', 'about 160 m is outside a 150 m circle');

-- plan state
select public.t_as(public.t_id('u_m2'));
select public.t_ok(public.t_reason(public.member_geo_checkin(26.14, 75.40, 10)) = 'inactive', 'an expired plan cannot check in');
select public.t_as(public.t_id('u_m3'));
select public.t_ok(public.t_reason(public.member_geo_checkin(26.14, 75.40, 10)) = 'inactive', 'a frozen member cannot check in');

-- who may call it
select public.t_as(public.t_id('t1'));
select public.t_err($$ select public.member_geo_checkin(26.14, 75.40, 10) $$, 'not allowed');   -- a trainer has no member row
select public.t_as(public.t_id('a1'));
select public.t_err($$ select public.member_geo_checkin(26.14, 75.40, 10) $$, 'not allowed');
select public.t_as(public.t_id('u_m5'));
select public.t_ok(public.t_reason(public.member_geo_checkin(26.14, 75.40, 10)) = 'off', 'a gym with the feature off refuses');
select public.t_ok((select count(*) = 0 from public.visits where member_id = public.t_id('m5')), 'and records nothing');
select set_config('request.jwt.claims', '', false);
select public.t_err($$ select public.member_geo_checkin(26.14, 75.40, 10) $$, 'not allowed');   -- no login at all

-- fair use: four self check-ins a day, and a visit left open for more than 4 hours does not block a new one
select public.t_as(public.t_id('u_m4'));
delete from public.visits where member_id = public.t_id('m4');
insert into public.visits (gym_id, member_id, via, in_at, out_at) select public.t_id('g1'), public.t_id('m4'), 'geo', now() - (n || ' hours')::interval, now() - (n || ' hours')::interval + interval '30 minutes' from generate_series(1, 4) n;
select public.t_ok(public.t_reason(public.member_geo_checkin(26.14, 75.40, 10)) = 'too_many', 'the fifth check-in of the day is refused');
delete from public.visits where member_id = public.t_id('m4');
insert into public.visits (gym_id, member_id, via, in_at) values (public.t_id('g1'), public.t_id('m4'), 'geo', now() - interval '6 hours');   -- forgot to check out
select public.t_ok(not (public.member_geo_checkin(26.14, 75.40, 10) ->> 'already')::boolean, 'a visit open for 6 hours does not block a new check-in');

-- switching it off
select public.t_as(public.t_id('a1'));
select public.gym_set_geofence(26.14, 75.40, 150, false);
select public.t_as(public.t_id('u_m1'));
select public.t_ok(public.t_reason(public.member_geo_checkin(26.14, 75.40, 10)) = 'off', 'switched off means off');

-- table rules
select public.t_err($$ update public.gyms set geo_radius_m = 5 where id = public.t_id('g1') $$, 'gyms_geo_check');
select public.t_err($$ update public.gyms set geo_checkin = true, geo_lat = null where id = public.t_id('g2') $$, 'gyms_geo_check');
select public.t_err($$ insert into public.visits (gym_id, member_id, via) values (public.t_id('g1'), public.t_id('m1'), 'magic') $$, 'visits_via_check');

select 'GEOFENCE TESTS PASSED' as result;
