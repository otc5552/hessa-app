-- The platform's own rating of a teacher, separate from what students give.
--
-- His words: "البرنامج يقيم المدرس بعدد حصصه". So the score is a function of
-- how many lessons the teacher has actually taught, and of nothing else: no
-- student opinion enters it.
--
-- Scale: 0 to 5, starting at 2.0 for a teacher with no lessons and rising in a
-- straight line to 5.0 at 90 lessons. 90 is the top tier the owner already set
-- (teacher_tier_vip_min), so the platform rating and the tier ladder top out
-- together. It starts at 2.0 rather than 0 so a brand new teacher is shown as
-- untested, not as bad.
--
--   lessons:   0    15    35    60    90+
--   score:    2.0   2.5   3.2   4.0   5.0
--
-- A lesson is a lesson_sessions row with status 'ended', the same count the
-- tiers use.

create or replace view public.v_teacher_directory as
select p.id,
  p.full_name,
  p.avatar_url,
  t.bio,
  t.qualification,
  s.name_ar as specialty,
  t.years_experience,
  t.rating_avg,
  t.rating_count,
  t.is_accepting_students,
  ( select count(*) from lesson_groups g
     where g.teacher_id = p.id and g.status = any (array['published'::group_status, 'filling'::group_status])
  ) as open_groups,
  ( select min(g.student_price_egp) from lesson_groups g
     where g.teacher_id = p.id and g.status = any (array['published'::group_status, 'filling'::group_status])
  ) as min_price_egp,
  coalesce(l.lessons, 0) as lessons_completed,
  round((2.0 + 3.0 * least(coalesce(l.lessons, 0), 90)::numeric / 90.0), 1) as platform_rating
from profiles p
join teacher_profiles t on t.user_id = p.id
left join specialties s on s.id = t.specialty_id
left join lateral (
  select count(*) as lessons
    from lesson_sessions s
    join lesson_groups g on g.id = s.group_id
   where g.teacher_id = p.id and s.status = 'ended'
) l on true
where p.role = 'teacher'::user_role and p.status = 'active'::account_status and t.status = 'approved'::teacher_status;
