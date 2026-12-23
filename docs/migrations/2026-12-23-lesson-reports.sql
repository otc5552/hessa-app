-- Reports: a student about a teacher, or a teacher about a student.
-- One table for both, different kinds. Nothing here punishes anyone; a report
-- is a record plus, when it is about a teacher, one alert to the owner.
-- File first, then applied statement by statement.

create table public.lesson_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  reporter_role text not null check (reporter_role in ('student', 'teacher')),
  subject_id uuid not null references public.profiles(id) on delete cascade,
  subject_role text not null check (subject_role in ('student', 'teacher')),
  group_id uuid references public.lesson_groups(id) on delete set null,
  session_id uuid references public.lesson_sessions(id) on delete set null,
  kind text not null check (kind in (
    'no_show', 'late', 'left_early', 'behavior', 'content_quality',
    'safety', 'payment', 'other'
  )),
  details text not null check (length(btrim(details)) >= 10),
  status text not null default 'open' check (status in ('open', 'reviewed', 'closed')),
  owner_note text,
  reviewed_by uuid references public.profiles(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  constraint lesson_reports_two_parties check (reporter_id <> subject_id),
  constraint lesson_reports_opposite_roles check (reporter_role <> subject_role)
);

create index lesson_reports_open_idx
  on public.lesson_reports (created_at desc) where status = 'open';
create index lesson_reports_subject_idx
  on public.lesson_reports (subject_id, created_at desc);
create index lesson_reports_reporter_idx
  on public.lesson_reports (reporter_id, created_at desc);

alter table public.lesson_reports enable row level security;

-- The reporter sees their own reports; the owner sees all of them.
create policy lesson_reports_select on public.lesson_reports
  for select to authenticated
  using (reporter_id = auth.uid() or subject_id = auth.uid() or app.is_admin());

-- Writes go through submit_lesson_report, never straight into the table, so
-- the reporter cannot label themselves the wrong role or notify themselves.
create policy lesson_reports_update_admin on public.lesson_reports
  for update to authenticated
  using (app.is_admin()) with check (app.is_admin());

-- One call writes the report and, when it is about a teacher, one notification
-- row per active admin. A report about a student writes no notification: it
-- lands in the owner's list and waits for him to open it.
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
      insert into public.notifications (user_id, kind, title, body, data)
      values (
        v_admin.id,
        'lesson_report',
        'بلاغ جديد عن معلم',
        v_reporter_name || ' بعت بلاغ عن معلم: ' || p_kind,
        jsonb_build_object('report_id', v_id, 'subject_id', p_subject_id, 'kind', p_kind)
      );
    end loop;
  end if;

  return v_id;
end $f$;

revoke all on function public.submit_lesson_report(uuid, text, text, uuid, uuid) from public;
grant execute on function public.submit_lesson_report(uuid, text, text, uuid, uuid) to authenticated;

-- The owner closes a report with a note. No automatic action on anyone.
create or replace function public.review_lesson_report(
  p_report_id uuid,
  p_status text,
  p_note text default null
) returns void
language plpgsql security definer set search_path = 'public', 'pg_temp'
as $f$
begin
  if not app.is_admin() then perform app.raise_app_error('not_allowed'); end if;
  if p_status not in ('open', 'reviewed', 'closed') then perform app.raise_app_error('bad_status'); end if;
  update public.lesson_reports
     set status = p_status,
         owner_note = coalesce(p_note, owner_note),
         reviewed_by = auth.uid(),
         reviewed_at = now()
   where id = p_report_id;
  if not found then perform app.raise_app_error('report_not_found'); end if;
end $f$;

revoke all on function public.review_lesson_report(uuid, text, text) from public;
grant execute on function public.review_lesson_report(uuid, text, text) to authenticated;
