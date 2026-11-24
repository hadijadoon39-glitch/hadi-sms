# HADI SMS — Supabase migrations

## Apply order (Supabase Dashboard → SQL Editor, or `supabase db push`)

Run the files in this order against the **hadi-sms** project
(`tfntmrkvtrbxsxrzahoy`, https://tfntmrkvtrbxsxrzahoy.supabase.co):

1. `000_foundation.sql` — base tables the later files assume exist
   (schools, profiles, assignments, fees, exams, library, communication,
   …), plus the `private` helper functions used by 011/012.
2. `001_…` → `014_…` in numeric order.
3. The dated `2026…` migrations in numeric order.
4. `999_auth_signup_trigger.sql` — LAST (wires the signup trigger).

All files are idempotent (`IF NOT EXISTS` / `DROP … IF EXISTS`) and
safe to re-run. The live project was EMPTY before this set, so the
whole set must be applied once, in order.

## Known fixes baked into this set (2026-11-24)

- `000` creates the base tables 001+ assumed (`schools`, `profiles`,
  `assignments`, fee/exam/library/communication tables, …).
- `000` defines `private.current_school_id()`, `private.current_role()`,
  `private.is_school_admin()`, `private.teacher_can_access_class()`,
  `private.teacher_can_access_student()` and `public.get_my_school_id()`,
  which 011/012 call but never defined.
- `000` creates `transport_vehicles` (011 writes policies for it).
- `003` now creates `parent_student_links` with the `school_id` /
  `parent_id` columns 012 expects.
- `012` type fixes: `assignment_students` / `parent_work_notifications`
  use `uuid` student/assignment ids and `integer` school ids (they were
  `bigint`, which cannot reference the `uuid`/`integer` PKs).
- `014` adds the app-used columns some migrations missed
  (`classes.name`, `subjects.name/code`, `academic_sessions.name`,
  `notifications.*`, `school_settings` flat flags, student guardian
  columns, …), widens the profiles role check to the roles the app
  uses (`super_admin`, `school_admin`, `student`), and adds the
  `authenticated` grants several migrations forgot (RLS still enforces
  school isolation).
- `999` creates the `auth.users` signup trigger that
  `handle_new_school_signup()` was missing.
- `000` also creates `students`, `classes`, `sections`, `subjects` and
  `academic_sessions` (verbatim copies of the 003/009 definitions) so
  the fee/exam/library FKs in `000` resolve — those files' CREATEs
  become no-ops, their policies/indexes still apply.
- `20261002090000` fixed: `as $ begin` → `as $$ begin` (mismatched
  dollar-quote made the file unparseable).
- App-side id fix (2026-11-24): parent dashboard, library, result card
  and settings now treat student/class/subject ids as strings (the real
  backend uses uuid PKs; the demo-era code parsed them as int).

## Before production

- review every RLS policy
- add insert/update policies for each role
- move school registration to a server-side transaction/RPC
- hash invitation codes
- configure email templates and password reset redirect URLs
- configure storage policies for school logos/documents
