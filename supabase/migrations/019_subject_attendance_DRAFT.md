# Subject-wise attendance — draft migration 019 (NOT applied)

## Why this is needed (checked 2026-12-07)

Student Guardian shows attendance % per subject. hadi_sms cannot do that today:
- `public.attendance` (migration 008) has ONE row per student per day —
  columns are only school_id, student_id, attendance_date, status, remarks.
  There is NO subject column anywhere in the attendance feature, and no
  `subject_attendance` / timetable-subject table exists.
- So a subject % cannot be calculated from existing data. Faking it from the
  daily % would be wrong — Noor's rule is no fake completion.

## Proposed design (needs Noor's go-ahead before any live change)

New table `public.subject_attendance`, mirroring the RLS pattern of
`public.attendance` (school isolation + staff-only insert, parents read-only
for their own children):

```sql
create table if not exists public.subject_attendance (
  id uuid primary key default gen_random_uuid(),
  school_id integer not null references public.schools(id) on delete cascade,
  student_id uuid not null references public.students(id) on delete cascade,
  subject text not null,
  attendance_date date not null,
  status text not null check (status in ('present', 'absent', 'late', 'leave')),
  marked_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (student_id, subject, attendance_date)
);
```

- Subjects: reuse the default compulsory list already in class result entry
  (Urdu, English, Math, Science, Social Studies) + any subject a teacher
  teaches (profiles.subject).
- Teacher work changes: attendance screen gains a subject picker; marking
  becomes per-subject instead of (or in addition to) once-a-day. That is extra
  daily work for teachers — Noor / the schools should confirm they want it.
- Parent dashboard then shows, per child and per subject: % + warning when
  below 75% (Student Guardian style). No app change needed beyond reading
  this table — same pattern as the calendar added in v2.1.11.
- Backfill: old days stay daily-only; subject % starts from the day teachers
  begin per-subject marking. Do NOT backfill by copying the daily status into
  every subject — that would invent data.

## What was already done instead (v2.1.11+14, no migration needed)

- Attendance calendar per child (from `attendance.attendance_date`).
- Fee challan detail per child (from `student_fees` + `fee_payments`).
- Both read tables that already exist; no SQL to run, no teacher workflow change.

## Decision needed from Noor

1. Subject-wise attendance chahiye? (Teachers ko har subject ki alag hazri
   lagani hogi — roz ka extra kaam.)
2. If yes: migration 019 live Supabase par apply karun + attendance screen
   mein subject picker add karun?
