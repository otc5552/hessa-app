-- A rating is earned by a lesson, not by the whole group finishing.
--
-- submit_review used to require the booking itself to be completed, which on a
-- group that runs several lessons meant the student could not rate the teacher
-- until the group closed. It now also accepts a student whose group has had at
-- least one session end. The rest of the function is unchanged: the student
-- must hold the booking, the rating is 1..5, and one review per booking.
--
-- The original function was declared with p_rating smallint; this one takes an
-- integer, so creating it makes a second overload. The smallint one is dropped
-- below so a call cannot land on the old rule.

create or replace function public.submit_review(
  p_booking_id uuid,
  p_rating int,
  p_comment text default null
) returns public.reviews
language plpgsql security definer set search_path = 'public', 'pg_temp'
as $f$
declare
  v_booking public.group_bookings;
  v_group public.lesson_groups;
  v_review public.reviews;
begin
  perform app.require_active();
  select * into v_booking from public.group_bookings where id = p_booking_id;
  if not found then perform app.raise_app_error('booking_not_found'); end if;
  if v_booking.student_id is distinct from auth.uid() then perform app.raise_app_error('not_your_booking'); end if;

  if v_booking.seat_status <> 'completed'
     and not exists (
       select 1 from public.lesson_sessions s
        where s.group_id = v_booking.group_id and s.status = 'ended'
     )
  then
    perform app.raise_app_error('booking_not_completed', v_booking.seat_status::text);
  end if;

  if p_rating is null or p_rating < 1 or p_rating > 5 then
    perform app.raise_app_error('rating_out_of_range');
  end if;

  select * into v_group from public.lesson_groups where id = v_booking.group_id;

  begin
    insert into public.reviews (booking_id, group_id, student_id, teacher_id, rating, comment)
    values (p_booking_id, v_booking.group_id, v_booking.student_id, v_group.teacher_id, p_rating, p_comment)
    returning * into v_review;
  exception when unique_violation then
    perform app.raise_app_error('review_already_exists');
  end;

  return v_review;
end $f$;

drop function if exists public.submit_review(uuid, smallint, text);
