# Teacher tiers

A teacher's tier is decided by **lessons taught**, and one lesson is one
session that **ended**, whatever the number of students in the group. A group
of five finishing one lesson is one lesson, not five; a cancelled or still-live
session is not a lesson yet.

| tier | from |
| --- | --- |
| مبتدئ | 0 |
| متمكن | 15 |
| متميز | 35 |
| محترف | 60 |
| VIP | 90 |

## Where the numbers live

Four rows in `public.platform_settings`, so the owner can change them from the
dashboard without a release:

```sql
insert into public.platform_settings (key, value) values
  ('teacher_tier_skilled_min', to_jsonb(15)),
  ('teacher_tier_distinguished_min', to_jsonb(35)),
  ('teacher_tier_pro_min', to_jsonb(60)),
  ('teacher_tier_vip_min', to_jsonb(90))
on conflict (key) do update set value = excluded.value;
```

`value` is jsonb, which is why the numbers are wrapped in `to_jsonb()`.

## How it is computed

In the app, `teacherTierProvider` (`lib/features/teacher/teacher_tier.dart`):
it reads the four settings and counts the teacher's `lesson_sessions` with
`status = 'ended'` joined through their `lesson_groups`. No tier is stored on
the profile, so a tier can never go stale or disagree between screens.

`lesson_sessions.status` is an enum of `scheduled`, `live`, `ended`,
`cancelled`; only `ended` counts.

## What is not done yet

The card shows on the teacher's own profile screen. Showing it to students on
a group card needs the count to be readable by someone who is not that teacher,
which means a `security definer` function rather than a client query — that is
the next step, not a change to the rule.
