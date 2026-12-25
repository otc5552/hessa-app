-- Lock the fixture RPCs down to the service role.
--
-- Until this file, ui_seed_fixtures, ui_teardown_fixtures and ui_seed_owner
-- were callable by any signed-in account whose own email ended in @hessa.test,
-- and public signup hands out such an account with no email confirmation. So
-- anyone could sign up, say, someone@hessa.test, call ui_seed_owner with their
-- own address and be made an admin on the live project - and ui_seed_owner
-- grants role 'admin' on that one check alone.
--
-- The app never calls these: only the screenshot workflow does, and from now
-- on it calls them with the service role key. Execute is therefore granted to
-- service_role only, and each function accepts the service role's own JWT
-- (which carries no email) instead of a @hessa.test address.
--
-- Applied to the live project on 2026-12-25; the bodies are the ones from
-- 2026-12-24-ui-fixtures.sql with the caller check replaced.

-- Fixtures for the screenshot run, created and destroyed inside the same
-- workflow run.
--
-- The rule on this platform is no fake or seeded accounts, so nothing here may
-- outlive the job that made it. The workflow signs up two accounts on the
-- hessa.test domain through the public signup API, calls ui_seed_fixtures() as
-- the teacher, drives the app, then calls ui_teardown_fixtures() from a step
-- that runs even when the job failed. The teardown removes the rows AND the
-- auth users, so the next run starts from nothing.
--
-- Both functions are security definer and refuse anyone whose own address is
-- not on the hessa.test domain, so an ordinary account cannot call them.

create or replace function public.ui_seed_fixtures(
  p_student_email text,
  p_teacher_email text
) returns jsonb
language plpgsql security definer set search_path = 'public', 'pg_temp'
as $f$
declare
  v_caller text := (auth.jwt() ->> 'email');
  v_student uuid;
  v_teacher uuid;
  v_spec uuid;
  v_stage uuid := '0cd89731-c546-4574-ad6b-b4e655d97b34';
  v_grade uuid := 'b67af882-8ffe-4d30-883b-a90dfff6be2a';
  v_subject_math uuid := 'd70adef3-8270-4219-a6c1-429fa553d2f7';
  v_subject_ar uuid := 'fd3b1884-0f18-4875-94c4-1cb9f3ee20ff';
  v_group_pay uuid;
  v_group_lesson uuid;
  v_session uuid;
begin
  -- Only the service role may call this: the workflow holds the key, the app
  -- never does. A signed-in @hessa.test account is not enough any more,
  -- because anyone can create one through the public signup API.
  if coalesce(auth.jwt() ->> 'role', '') <> 'service_role' then
    perform app.raise_app_error('not_allowed');
  end if;

  select id into v_student from auth.users where email = p_student_email;
  select id into v_teacher from auth.users where email = p_teacher_email;
  if v_student is null or v_teacher is null then
    perform app.raise_app_error('fixture_users_missing');
  end if;

  select id into v_spec from public.specialties order by name_ar limit 1;

  insert into public.profiles (id, role, full_name, status) values
    (v_student, 'student', 'طالب تجربة', 'active'),
    (v_teacher, 'teacher', 'أ. محمد التجريبي', 'active')
  on conflict (id) do update set role = excluded.role, status = excluded.status, full_name = excluded.full_name;

  insert into public.profile_contacts (profile_id, phone, email) values
    (v_student, '01000000001', p_student_email),
    (v_teacher, '01000000002', p_teacher_email)
  on conflict do nothing;

  -- The signup trigger creates a student_profiles row with a default stage, so
  -- the conflict branch has to carry the stage and grade too: without them the
  -- fixture student kept the default stage and its home header disagreed with
  -- the groups underneath it.
  insert into public.student_profiles (user_id, stage_id, grade_id, onboarding_completed)
  values (v_student, v_stage, v_grade, true)
  on conflict (user_id) do update set
    stage_id = excluded.stage_id,
    grade_id = excluded.grade_id,
    onboarding_completed = true;

  insert into public.teacher_profiles (user_id, status, specialty_id, years_experience, bio, is_accepting_students)
  values (v_teacher, 'approved', v_spec, 6, 'مدرس رياضيات للمرحلة الابتدائية.', true)
  on conflict (user_id) do update set status = 'approved';

  -- An open group with nothing booked: this is the one whose pay button the
  -- screenshot needs.
  insert into public.lesson_groups (teacher_id, subject_id, stage_id, grade_id, title, description,
    starts_at, ends_at, duration_minutes, student_price_egp, max_students, booked_seats, status)
  values (v_teacher, v_subject_math, v_stage, v_grade, 'مراجعة رياضيات — الصف الأول',
    'مراجعة شاملة على منهج الترم الأول.', now() + interval '2 days', now() + interval '2 days 1 hour',
    60, 120, 6, 0, 'published')
  returning id into v_group_pay;

  -- A second group the student already holds a seat in, with a lesson session
  -- so the lesson screen and the whiteboard can be opened.
  insert into public.lesson_groups (teacher_id, subject_id, stage_id, grade_id, title, description,
    starts_at, ends_at, duration_minutes, student_price_egp, max_students, booked_seats, status)
  values (v_teacher, v_subject_ar, v_stage, v_grade, 'تأسيس عربي — مجموعة مغلقة',
    'مجموعة تلات طلاب.', now() + interval '1 day', now() + interval '1 day 1 hour',
    60, 150, 6, 0, 'filling')
  returning id into v_group_lesson;

  insert into public.group_bookings (booking_number, group_id, student_id, seat_status, price_egp, currency, confirmed_at)
  values ('UI-' || floor(random() * 900000 + 100000)::text, v_group_lesson, v_student, 'confirmed', 150, 'EGP', now());

  -- The group's single chat room, made the same way a real booking makes it,
  -- so the walk can photograph it and prove the teacher and the student are in
  -- the same room.
  perform app.ensure_group_conversation(v_group_lesson);

  insert into public.lesson_sessions (group_id, provider, room_name, status, scheduled_start, scheduled_end, recording_enabled)
  values (v_group_lesson, 'webrtc', 'room-' || substr(v_group_lesson::text, 1, 8), 'scheduled',
          now() + interval '1 day', now() + interval '1 day 1 hour', false)
  returning id into v_session;

  -- One transfer waiting for the owner's review, so the owner console's
  -- التحويلات tab lists a row instead of the empty state.
  insert into public.student_transfers (student_id, group_id, amount_egp, sender_number, sender_name, transfer_date, status)
  values (v_student, v_group_pay,
          (select coalesce(student_price_egp, 100) from public.educational_stages where id = v_stage),
          '01000000001', 'طالب تجربة', current_date, 'submitted');

  -- One report in the owner's queue.
  insert into public.lesson_reports (reporter_id, reporter_role, subject_id, subject_role, group_id, kind, details)
  values (v_student, 'student', v_teacher, 'teacher', v_group_lesson, 'late',
          'المعلم اتأخر عن الحصة ٢٠ دقيقة والطلاب استنوا.');

  return jsonb_build_object(
    'student', v_student,
    'teacher', v_teacher,
    'group_pay', v_group_pay,
    'group_lesson', v_group_lesson,
    'session', v_session
  );
end $f$;

revoke all on function public.ui_seed_fixtures(text, text) from public, anon, authenticated;
grant execute on function public.ui_seed_fixtures(text, text) to service_role;

create or replace function public.ui_teardown_fixtures()
returns void
language plpgsql security definer set search_path = 'public', 'pg_temp'
as $f$
declare
  v_caller text := (auth.jwt() ->> 'email');
  v_ids uuid[];
begin
  -- Only the service role may call this: the workflow holds the key, the app
  -- never does. A signed-in @hessa.test account is not enough any more,
  -- because anyone can create one through the public signup API.
  if coalesce(auth.jwt() ->> 'role', '') <> 'service_role' then
    perform app.raise_app_error('not_allowed');
  end if;

  select coalesce(array_agg(id), array[]::uuid[]) into v_ids
    from auth.users where email like '%@hessa.test';

  -- The audit trail keeps its own reference to the account, so it has to go
  -- first or the profile delete is refused with 23503.
  delete from public.financial_audit_logs where actor_id = any(v_ids) or entity_id = any(v_ids);
  delete from public.messages where sender_id = any(v_ids);
  delete from public.conversation_members where profile_id = any(v_ids);
  delete from public.conversations
   where group_id in (select id from public.lesson_groups where teacher_id = any(v_ids));
  delete from public.lesson_reports where reporter_id = any(v_ids) or subject_id = any(v_ids);
  delete from public.student_transfers where student_id = any(v_ids);
  delete from public.lesson_sessions
   where group_id in (select id from public.lesson_groups where teacher_id = any(v_ids));
  delete from public.group_bookings
   where student_id = any(v_ids)
      or group_id in (select id from public.lesson_groups where teacher_id = any(v_ids));
  delete from public.lesson_groups where teacher_id = any(v_ids);
  delete from public.teacher_profiles where user_id = any(v_ids);
  delete from public.student_profiles where user_id = any(v_ids);
  delete from public.profile_contacts where profile_id = any(v_ids);
  delete from public.profiles where id = any(v_ids);
  delete from auth.users where id = any(v_ids);
end $f$;

revoke all on function public.ui_teardown_fixtures() from public, anon, authenticated;
grant execute on function public.ui_teardown_fixtures() to service_role;

-- The owner's console needs an admin session to be photographed. This promotes
-- one fixture account, guarded the same way, and the teardown above deletes it
-- with the rest.
create or replace function public.ui_seed_owner(p_owner_email text)
returns uuid
language plpgsql security definer set search_path = 'public', 'pg_temp'
as $f$
declare
  v_caller text := (auth.jwt() ->> 'email');
  v_owner uuid;
begin
  -- Only the service role may call this: the workflow holds the key, the app
  -- never does. A signed-in @hessa.test account is not enough any more,
  -- because anyone can create one through the public signup API.
  if coalesce(auth.jwt() ->> 'role', '') <> 'service_role' then
    perform app.raise_app_error('not_allowed');
  end if;
  select id into v_owner from auth.users where email = p_owner_email;
  if v_owner is null then perform app.raise_app_error('fixture_users_missing'); end if;
  insert into public.profiles (id, role, full_name, status)
  values (v_owner, 'admin', 'مالك تجربة', 'active')
  on conflict (id) do update set role = 'admin', status = 'active';
  insert into public.profile_contacts (profile_id, phone, email)
  values (v_owner, '01000000003', p_owner_email)
  on conflict do nothing;
  return v_owner;
end $f$;

revoke all on function public.ui_seed_owner(text) from public, anon, authenticated;
grant execute on function public.ui_seed_owner(text) to service_role;
