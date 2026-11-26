-- HADI SMS: per-student homework completion tracking.
-- Used for the homework percentage in the Attendance list and Student
-- Detail screen. NOT applied yet — apply via Supabase Dashboard SQL
-- Editor when ready.
create table if not exists public.homework_completions (
  id uuid primary key default gen_random_uuid(),
  school_id integer not null references public.schools(id) on delete cascade,
  assignment_id uuid not null references public.assignments(id) on delete cascade,
  student_id uuid not null references public.students(id) on delete cascade,
  status text not null default 'done' check (status in ('done', 'not_done')),
  marked_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (assignment_id, student_id)
);

create index if not exists idx_homework_completions_student
  on public.homework_completions(student_id);

create index if not exists idx_homework_completions_assignment
  on public.homework_completions(assignment_id);

alter table public.homework_completions enable row level security;

drop policy if exists "homework_completions_school_read" on public.homework_completions;
create policy "homework_completions_school_read"
on public.homework_completions
for select to authenticated
using (
  school_id = (
    select p.school_id
    from public.profiles p
    where p.id = auth.uid()
  )
);

drop policy if exists "homework_completions_write" on public.homework_completions;
create policy "homework_completions_write"
on public.homework_completions
for all to authenticated
using (
  school_id = (
    select p.school_id
    from public.profiles p
    where p.id = auth.uid()
  )
  and exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.role in ('principal', 'teacher')
  )
)
with check (
  school_id = (
    select p.school_id
    from public.profiles p
    where p.id = auth.uid()
  )
  and exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.role in ('principal', 'teacher')
  )
);
