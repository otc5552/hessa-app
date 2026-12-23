# What a teacher has to upload

The rule lives in one place in the database, `app.required_teacher_documents()`,
and `teacher_missing_documents(teacher_id)` is just that list minus what the
teacher has already uploaded. The app reads both, so changing the rule is a
function replacement and nothing else.

## The rule now

Required (all four):

| kind | what it is |
| --- | --- |
| `national_id_front` | بطاقة الرقم القومي — الوجه الأمامي |
| `national_id_back` | بطاقة الرقم القومي — الوجه الخلفي |
| `qualification` | إثبات المؤهل الدراسي |
| `intro_video` | فيديو ١ — بتشرح فيه درس |

Optional, offered on the same screen but never counted as missing:

| kind | what it is |
| --- | --- |
| `teaching_video_2` | فيديو ٢ — شرح إضافي |
| `syndicate_card` | كارنيه النقابة |
| `cv` | السيرة الذاتية |

The ID has to be unexpired as well; that check is in the review screen and the
date is stored on the document row itself.

## Why `intro_video` and not a new kind

The first teaching video reuses the existing `intro_video` slot, so every
teacher who already uploaded one keeps it and nobody has to upload twice. The
label changed; the storage path and the row did not.

## Video limits

`teacher_video_limits()` returns 10s-120s and 50MB from the platform settings.
The short-clip decision (about a minute, 20-30MB) fits inside those bounds, so
no new setting was needed. Both video slots use the same limits.

## The SQL that was applied

```sql
CREATE OR REPLACE FUNCTION app.required_teacher_documents() RETURNS text[]
LANGUAGE sql IMMUTABLE SET search_path TO 'public', 'pg_temp'
AS $function$ select array['national_id_front','national_id_back','qualification','intro_video']::text[]; $function$;
```

To put `cv` back, add it to that array. Nothing else needs to change: the app
already offers it as an optional upload, and the review queue reads the list
from the database rather than from the app.
