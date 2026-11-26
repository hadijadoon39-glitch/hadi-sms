-- HADI SMS: 015 — editable result cards.
--
-- Stores per-student, per-exam result card overrides (school name, session,
-- attendance, position, teacher/principal remarks, display name/class/roll)
-- so school admins and teachers can edit a generated result card.
-- Subject marks themselves stay in exam_results (edited through the existing
-- result update path, same as the Grader screen).
--
-- STATUS: PREPARED, NOT APPLIED. Run in the Supabase SQL Editor when ready.
-- Until this table exists, the app keeps card-level edits in on-device
-- storage, so editing works either way.

create table if not exists public.result_cards (
  id uuid primary key default gen_random_uuid(),
  school_id integer not null references public.schools(id) on delete cascade,
  exam_id bigint not null references public.exams(id) on delete cascade,
  student_id uuid not null references public.students(id) on delete cascade,
  school_name text,
  student_name text,
  class_name text,
  section_name text,
  roll_number text,
  session text,
  attendance_present integer,
  attendance_total integer,
  position text,
  teacher_remarks text,
  principal_remarks text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (school_id, exam_id, student_id)
);

alter table public.result_cards enable row level security;

drop policy if exists result_cards_school_read on public.result_cards;
create policy result_cards_school_read on public.result_cards
  for select to authenticated
  using (school_id = public.get_my_school_id());

drop policy if exists result_cards_school_write on public.result_cards;
create policy result_cards_school_write on public.result_cards
  for all to authenticated
  using (school_id = public.get_my_school_id()
    and exists (select 1 from public.profiles p where p.id = auth.uid()
      and p.school_id = public.get_my_school_id()
      and lower(coalesce(p.role, '')) in ('principal', 'school_admin', 'teacher', 'staff')
      and coalesce(p.is_active, true)))
  with check (school_id = public.get_my_school_id()
    and exists (select 1 from public.profiles p where p.id = auth.uid()
      and p.school_id = public.get_my_school_id()
      and lower(coalesce(p.role, '')) in ('principal', 'school_admin', 'teacher', 'staff')
      and coalesce(p.is_active, true)));

grant select, insert, update, delete on public.result_cards to authenticated;
