-- One room per group, not one per student.
--
-- The chat was built as one conversation per booking: reserve_seat calls
-- ensure_booking_conversation, which creates a 'booking' conversation holding
-- that student and the teacher. That gives every student their own thread. What
-- the platform wants is the opposite: the teacher and all the students of a
-- group talk in one room.
--
-- ensure_booking_conversation keeps its name and its signature, because
-- reserve_seat calls it, and now delegates: it finds or creates the group's
-- single 'group' conversation and makes sure the teacher and every student
-- holding a seat are members of it. Calling it again for a second student adds
-- that student to the same room rather than making a new one.

create or replace function app.ensure_group_conversation(p_group_id uuid)
returns uuid
language plpgsql security definer set search_path = 'public', 'pg_temp'
as $f$
declare
  v_group public.lesson_groups;
  v_id uuid;
begin
  select * into v_group from public.lesson_groups where id = p_group_id;
  if not found then perform app.raise_app_error('group_not_found'); end if;

  select id into v_id
    from public.conversations
   where group_id = p_group_id and type = 'group'
   limit 1;

  if v_id is null then
    insert into public.conversations (type, group_id, title, created_by)
    values ('group', p_group_id, v_group.title, v_group.teacher_id)
    returning id into v_id;
  end if;

  -- the teacher, and everyone who holds a seat in the group
  insert into public.conversation_members (conversation_id, profile_id, member_role)
  values (v_id, v_group.teacher_id, 'teacher')
  on conflict do nothing;

  insert into public.conversation_members (conversation_id, profile_id, member_role)
  select v_id, b.student_id, 'student'
    from public.group_bookings b
   where b.group_id = p_group_id
     and b.seat_status in ('confirmed', 'completed')
  on conflict do nothing;

  return v_id;
end $f$;

revoke all on function app.ensure_group_conversation(uuid) from public;

create or replace function public.ensure_booking_conversation(p_booking_id uuid)
returns uuid
language plpgsql security definer set search_path = 'public', 'pg_temp'
as $f$
declare
  v_group_id uuid;
begin
  select group_id into v_group_id from public.group_bookings where id = p_booking_id;
  if v_group_id is null then perform app.raise_app_error('booking_not_found'); end if;
  return app.ensure_group_conversation(v_group_id);
end $f$;

-- Nothing to backfill today, but a group that already holds confirmed seats
-- when this lands gets its room now rather than at the next booking.
do $$
declare g uuid;
begin
  for g in select distinct group_id from public.group_bookings
            where seat_status in ('confirmed', 'completed') loop
    perform app.ensure_group_conversation(g);
  end loop;
end $$;
