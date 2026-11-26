-- HADI SMS: teacher/staff attendance (one record per staff member per date).
-- Used by the Attendance screen's Teacher tab. NOT applied yet — apply via
-- Supabase Dashboard SQL Editor when ready.
create table if not exists public.staff_attendance (
  id uuid primary key default gen_random_uuid(),
  school_id integer not null references public.schools(id) on delete cascade,
  staff_id uuid not null references public.profiles(id) on delete cascade,
  attendance_date date not null,
  status text not null check (status in ('present', 'absent', 'late', 'leave')),
  remarks text,
  marked_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (staff_id, attendance_date)
);

create index if not exists idx_staff_attendance_school_date
  on public.staff_attendance(school_id, attendance_date);

create index if not exists idx_staff_attendance_staff_date
  on public.staff_attendance(staff_id, attendance_date);

alter table public.staff_attendance enable row level security;

drop policy if exists "staff_attendance_school_read" on public.staff_attendance;
create policy "staff_attendance_school_read"
on public.staff_attendance
for select to authenticated
using (
  school_id = (
    select p.school_id
    from public.profiles p
    where p.id = auth.uid()
  )
);

drop policy if exists "staff_attendance_insert" on public.staff_attendance;
create policy "staff_attendance_insert"
on public.staff_attendance
for insert to authenticated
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
  and marked_by = auth.uid()
);

drop policy if exists "staff_attendance_update" on public.staff_attendance;
create policy "staff_attendance_update"
on public.staff_attendance
for update to authenticated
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
  and marked_by = auth.uid()
);

drop policy if exists "staff_attendance_delete" on public.staff_attendance;
create policy "staff_attendance_delete"
on public.staff_attendance
for delete to authenticated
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
);
