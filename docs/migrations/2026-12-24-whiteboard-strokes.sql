-- The board belongs to the lesson, not to the two phones that happen to be
-- looking at it.
--
-- Until now every stroke lived only in the memory of whoever was connected, so
-- a student who joined ten minutes late saw an empty canvas, and a phone that
-- dropped and came back lost the drawing. Strokes are now rows against the
-- session: a joiner loads them before it subscribes, and a reconnect loads them
-- again. Broadcast still carries the live drawing, because a stroke has to
-- appear under the finger, but the database is the truth.
--
-- Who may do what:
--   * anyone in the lesson may read the whole board;
--   * anyone in the lesson may write strokes, but only their own;
--   * a participant may remove their own stroke (undo), and the teacher may
--     remove any stroke or wipe the board (clear). With twenty people watching,
--     an undo that removes somebody else's line is not a feature.

create table if not exists public.whiteboard_strokes (
  id text primary key,
  session_id uuid not null references public.lesson_sessions(id) on delete cascade,
  author_id uuid not null references auth.users(id) on delete cascade,
  color_index smallint not null default 0,
  points jsonb not null,
  created_at timestamptz not null default now()
);

create index if not exists whiteboard_strokes_session_idx
  on public.whiteboard_strokes (session_id, created_at);

alter table public.whiteboard_strokes enable row level security;
grant select, insert, delete on public.whiteboard_strokes to authenticated;

-- One question, asked by three policies: is this person in this lesson?
create or replace function app.is_lesson_participant(p_session_id uuid, p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $f$
  select exists (
    select 1
      from public.lesson_sessions s
      join public.lesson_groups g on g.id = s.group_id
     where s.id = p_session_id
       and (
         g.teacher_id = p_user_id
         or exists (
           select 1 from public.group_bookings b
            where b.group_id = g.id
              and b.student_id = p_user_id
              and b.seat_status = 'confirmed'
         )
       )
  );
$f$;

drop policy if exists "lesson members read the board" on public.whiteboard_strokes;
create policy "lesson members read the board" on public.whiteboard_strokes
  for select to authenticated
  using (app.is_lesson_participant(session_id, auth.uid()));

drop policy if exists "a member draws their own strokes" on public.whiteboard_strokes;
create policy "a member draws their own strokes" on public.whiteboard_strokes
  for insert to authenticated
  with check (
    author_id = auth.uid()
    and app.is_lesson_participant(session_id, auth.uid())
  );

drop policy if exists "undo is yours, clear is the teacher's" on public.whiteboard_strokes;
create policy "undo is yours, clear is the teacher's" on public.whiteboard_strokes
  for delete to authenticated
  using (
    app.is_lesson_participant(session_id, auth.uid())
    and (
      author_id = auth.uid()
      or exists (
        select 1
          from public.lesson_sessions s
          join public.lesson_groups g on g.id = s.group_id
         where s.id = whiteboard_strokes.session_id
           and g.teacher_id = auth.uid()
      )
    )
  );

notify pgrst, 'reload schema';
