-- HADI SMS: 021 — automatic school code for every school.
--
-- Noor (2026-12-08): every school should get an auto code like SCH-001.
-- A generated column derives the code from the school's id, so it is
-- assigned automatically on insert and stays correct for existing rows:
--   id 1 -> SCH-001, id 2 -> SCH-002, id 3 -> SCH-003, ...
-- No app code change is needed for the code to exist; the app can read
-- schools.school_code wherever the school is shown.

alter table public.schools
  add column if not exists school_code text
  generated always as ('SCH-' || lpad(id::text, 3, '0')) stored;

create unique index if not exists schools_school_code_key
  on public.schools (school_code);
