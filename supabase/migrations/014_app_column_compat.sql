-- HADI SMS: 014 — app column compatibility + missing grants.
--
-- The app's live screens use column names that some earlier migrations
-- do not define (they use different names, e.g. classes.class_name vs
-- the app's classes.name). This file adds the app-used columns so
-- inserts/selects from the Flutter app work against the real backend.
-- All changes are additive (ADD COLUMN IF NOT EXISTS) and safe to
-- re-run. It also grants table access to `authenticated` (RLS still
-- enforces school isolation) for tables whose migrations forgot grants,
-- widens the profiles role check to the roles the app actually uses,
-- and backfills parent_student_links.parent_id / school_id.

-- ------------------------------------------------------------------
-- classes / subjects / academic_sessions / sections
-- (migrations use class_name/subject_name/session_name; the app
-- inserts and reads `name`, `section_name`, `code`)
-- ------------------------------------------------------------------
alter table public.classes
  add column if not exists name text,
  add column if not exists section_name text,
  add column if not exists code text;
-- keep the two name spellings in sync for rows written either way
update public.classes set name = class_name where name is null and class_name is not null;
update public.classes set class_name = name where class_name is null and name is not null;

alter table public.subjects
  add column if not exists name text,
  add column if not exists code text;
update public.subjects set name = subject_name where name is null and subject_name is not null;
update public.subjects set subject_name = name where subject_name is null and name is not null;
update public.subjects set code = subject_code where code is null and subject_code is not null;
update public.subjects set subject_code = code where subject_code is null and code is not null;

alter table public.academic_sessions
  add column if not exists name text;
update public.academic_sessions set name = session_name where name is null and session_name is not null;
update public.academic_sessions set session_name = name where session_name is null and name is not null;

alter table public.sections
  add column if not exists school_id integer references public.schools(id) on delete cascade;

-- ------------------------------------------------------------------
-- inventory / hostel / payroll (app column names differ)
-- ------------------------------------------------------------------
alter table public.inventory_items
  add column if not exists name text,
  add column if not exists unit text;
update public.inventory_items set name = item_name where name is null and item_name is not null;

alter table public.hostel_rooms
  add column if not exists hostel_name text,
  add column if not exists notes text;
update public.hostel_rooms set hostel_name = block_name where hostel_name is null and block_name is not null;

alter table public.payroll_records
  add column if not exists employee_role text,
  add column if not exists paid_at date;
update public.payroll_records set employee_role = designation where employee_role is null and designation is not null;
update public.payroll_records set paid_at = paid_on where paid_at is null and paid_on is not null;

-- ------------------------------------------------------------------
-- notifications / school_settings (app uses flat columns; 005 created
-- a minimal notifications table and a jsonb settings table)
-- ------------------------------------------------------------------
alter table public.notifications
  add column if not exists category text not null default 'general',
  add column if not exists description text not null default '',
  add column if not exists message text,
  add column if not exists type text not null default 'general',
  add column if not exists target_role text,
  add column if not exists starts_at timestamptz,
  add column if not exists expires_at timestamptz,
  add column if not exists is_active boolean not null default true,
  add column if not exists created_by uuid references auth.users(id) on delete set null,
  add column if not exists updated_at timestamptz not null default now();

alter table public.school_settings
  add column if not exists auto_backup boolean not null default false,
  add column if not exists dark_mode boolean not null default false,
  add column if not exists notifications_enabled boolean not null default true;

-- ------------------------------------------------------------------
-- students (app reads/writes guardian + contact columns)
-- ------------------------------------------------------------------
alter table public.students
  add column if not exists father_name text,
  add column if not exists mother_name text,
  add column if not exists mobile_number text,
  add column if not exists parent_email text,
  add column if not exists gender text,
  add column if not exists blood_group text,
  add column if not exists roll_number text,
  add column if not exists student_photo_url text;

-- ------------------------------------------------------------------
-- profiles: the app uses roles the 001 check forbids
-- (super_admin / school_admin / student)
-- ------------------------------------------------------------------
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles
  add constraint profiles_role_check
  check (role in ('principal', 'teacher', 'parent', 'staff',
                  'super_admin', 'school_admin', 'student'));

-- ------------------------------------------------------------------
-- parent_student_links: backfill the 012-compatible columns and keep
-- parent_id mirrored from parent_profile_id for old rows.
-- ------------------------------------------------------------------
update public.parent_student_links
  set parent_id = parent_profile_id
  where parent_id is null and parent_profile_id is not null;

update public.parent_student_links l
  set school_id = s.school_id
  from public.students s
  where l.school_id is null and s.id = l.student_id;

create or replace function public.sync_parent_link_columns()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.parent_id is null then
    new.parent_id := new.parent_profile_id;
  end if;
  if new.parent_profile_id is null then
    new.parent_profile_id := new.parent_id;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_sync_parent_link_columns on public.parent_student_links;
create trigger trg_sync_parent_link_columns
before insert or update on public.parent_student_links
for each row execute function public.sync_parent_link_columns();

-- ------------------------------------------------------------------
-- grants: several migrations created tables + RLS policies but never
-- granted access to `authenticated`, so PostgREST would 401/403 even
-- for allowed rows. RLS policies still enforce school isolation.
-- ------------------------------------------------------------------
grant select, insert, update, delete on
  public.students, public.parent_student_links, public.invitations,
  public.audit_logs, public.notifications, public.school_settings,
  public.attendance, public.academic_sessions, public.classes,
  public.sections, public.subjects, public.transport_routes,
  public.hostel_rooms, public.inventory_items, public.payroll_records,
  public.accounting_entries, public.classrooms, public.assignments,
  public.assignment_students, public.parent_work_notifications,
  public.bank_accounts, public.leave_requests
to authenticated;

grant usage, select on all sequences in schema public to authenticated;
