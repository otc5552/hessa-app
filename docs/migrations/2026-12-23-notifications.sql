-- Notifications the app was missing.
--
-- The table already carries messages, a full group, a new review, and the
-- teacher's topup decisions. What was missing: a booked seat, a new lesson in
-- a group the student is in, and the outcome of a report. The first statement
-- also repairs submit_lesson_report, which wrote to a `user_id` column the
-- table does not have (it is `profile_id`), so a report about a teacher would
-- have failed at the notification step.
--
-- Everything here goes through app.notify, which sets profile_id, data and a
-- dedupe_key so a retry cannot double-notify.

create or replace function public.submit_lesson_report(
  p_subject_id uuid,
  p_kind text,
  p_details text,
  p_group_id uuid default null,
  p_session_id uuid default null
) returns uuid
language plpgsql security definer set search_path = 'public', 'pg_temp'
as $f$
declare
  v_me uuid := auth.uid();
  v_my_role text;
  v_subject_role text;
  v_id uuid;
  v_reporter_name text;
  v_admin record;
begin
  if v_me is null then perform app.raise_app_error('not_signed_in'); end if;
  if v_me = p_subject_id then perform app.raise_app_error('cannot_report_self'); end if;

  select role::text, coalesce(full_name, '')
    into v_my_role, v_reporter_name
    from public.profiles where id = v_me;
  select role::text into v_subject_role from public.profiles where id = p_subject_id;
  if v_subject_role is null then perform app.raise_app_error('subject_not_found'); end if;
  if v_my_role not in ('student', 'teacher') then perform app.raise_app_error('not_allowed'); end if;
  if v_my_role = v_subject_role then perform app.raise_app_error('same_role'); end if;

  insert into public.lesson_reports (
    reporter_id, reporter_role, subject_id, subject_role, group_id, session_id, kind, details
  ) values (
    v_me, v_my_role, p_subject_id, v_subject_role, p_group_id, p_session_id, p_kind, btrim(p_details)
  ) returning id into v_id;

  if v_subject_role = 'teacher' then
    for v_admin in
      select id from public.profiles where role = 'admin' and status = 'active'
    loop
      perform app.notify(
        v_admin.id,
        'lesson_report',
        'بلاغ جديد عن معلم',
        v_reporter_name || ' بعت بلاغ عن معلم: ' || p_kind,
        jsonb_build_object('report_id', v_id, 'subject_id', p_subject_id, 'kind', p_kind),
        'lesson_report:' || v_id::text || ':' || v_admin.id::text
      );
    end loop;
  end if;

  return v_id;
end $f$;

revoke all on function public.submit_lesson_report(uuid, text, text, uuid, uuid) from public;
grant execute on function public.submit_lesson_report(uuid, text, text, uuid, uuid) to authenticated;

-- The owner's decision reaches the person who filed the report.
create or replace function public.review_lesson_report(
  p_report_id uuid,
  p_status text,
  p_note text default null
) returns void
language plpgsql security definer set search_path = 'public', 'pg_temp'
as $f$
declare
  v_report public.lesson_reports;
begin
  if not app.is_admin() then perform app.raise_app_error('not_allowed'); end if;
  if p_status not in ('open', 'reviewed', 'closed') then perform app.raise_app_error('bad_status'); end if;

  select * into v_report from public.lesson_reports where id = p_report_id for update;
  if not found then perform app.raise_app_error('report_not_found'); end if;

  update public.lesson_reports
     set status = p_status,
         owner_note = coalesce(p_note, owner_note),
         reviewed_by = auth.uid(),
         reviewed_at = now()
   where id = p_report_id;

  if v_report.status is distinct from p_status and p_status in ('reviewed', 'closed') then
    perform app.notify(
      v_report.reporter_id,
      'report_' || p_status,
      case when p_status = 'closed' then 'اتقفل بلاغك' else 'بلاغك اتراجع' end,
      coalesce('ملاحظة الإدارة: ' || p_note, 'الإدارة راجعت البلاغ اللي بعتّه.'),
      jsonb_build_object('report_id', p_report_id, 'status', p_status),
      'report_outcome:' || p_report_id::text || ':' || p_status
    );
  end if;
end $f$;

revoke all on function public.review_lesson_report(uuid, text, text) from public;
grant execute on function public.review_lesson_report(uuid, text, text) to authenticated;

-- A booked seat tells the student it is theirs and the teacher someone joined.
create or replace function public.notify_booking_created()
returns trigger
language plpgsql security definer set search_path = 'public', 'pg_temp'
as $f$
declare
  v_title text;
  v_teacher uuid;
begin
  select title, teacher_id into v_title, v_teacher
    from public.lesson_groups where id = new.group_id;

  perform app.notify(
    new.student_id,
    'seat_booked',
    'تم تأكيد حجزك',
    'مقعدك محجوز في مجموعة: ' || coalesce(v_title, ''),
    jsonb_build_object('group_id', new.group_id, 'booking_id', new.id),
    'seat_booked:' || new.id::text
  );

  if v_teacher is not null then
    perform app.notify(
      v_teacher,
      'new_booking',
      'طالب جديد في مجموعتك',
      'انضم طالب لمجموعة: ' || coalesce(v_title, ''),
      jsonb_build_object('group_id', new.group_id, 'booking_id', new.id),
      'new_booking:' || new.id::text
    );
  end if;

  return new;
end $f$;

drop trigger if exists trg_group_bookings_notify_booking on public.group_bookings;
create trigger trg_group_bookings_notify_booking
  after insert on public.group_bookings
  for each row execute function public.notify_booking_created();

-- A new lesson in a group reaches everyone holding a seat in it.
create or replace function public.notify_new_session()
returns trigger
language plpgsql security definer set search_path = 'public', 'pg_temp'
as $f$
declare
  v_title text;
  v_student record;
  v_when text;
begin
  select title into v_title from public.lesson_groups where id = new.group_id;
  v_when := to_char(new.scheduled_start at time zone 'Africa/Cairo', 'DD/MM HH24:MI');

  for v_student in
    select student_id from public.group_bookings
     where group_id = new.group_id and seat_status <> 'cancelled'
  loop
    perform app.notify(
      v_student.student_id,
      'lesson_scheduled',
      'حصة جديدة في مجموعتك',
      'اتحددت حصة في ' || coalesce(v_title, '') || ' يوم ' || v_when,
      jsonb_build_object('group_id', new.group_id, 'session_id', new.id),
      'lesson_scheduled:' || new.id::text || ':' || v_student.student_id::text
    );
  end loop;

  return new;
end $f$;

drop trigger if exists trg_lesson_sessions_notify on public.lesson_sessions;
create trigger trg_lesson_sessions_notify
  after insert on public.lesson_sessions
  for each row execute function public.notify_new_session();
