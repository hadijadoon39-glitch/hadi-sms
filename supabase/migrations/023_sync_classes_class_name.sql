-- HADI SMS: 023 — keep classes.class_name filled from name.
--
-- Bug (2026-12-08, reported by Noor): adding a class (or adding a student
-- with a new class) fails with:
--   "null value in column class_name of classes violates not-null
--    constraint" (Postgres 23502).
-- Cause: the classes table has both class_name (NOT NULL, from the
-- foundation migration) and name (nullable, added by 014), but the app
-- writes only `name`. The insert then leaves class_name NULL.
-- Fix has two layers:
--   1. This trigger fills class_name from name on insert, and keeps it
--      in sync on rename — so the current APK works immediately with
--      no rebuild.
--   2. The app code was also fixed to send class_name explicitly
--      (class_screen.dart insert + rename update).
-- Safe to re-run.

create or replace function public.sync_classes_class_name()
returns trigger
language plpgsql
as $$
begin
  -- New row without class_name: copy it from name.
  if new.class_name is null then
    new.class_name := new.name;
  end if;

  -- Rename: name changed but class_name left untouched: keep in sync.
  if tg_op = 'UPDATE'
     and new.name is distinct from old.name
     and new.class_name is not distinct from old.class_name then
    new.class_name := new.name;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_sync_classes_class_name on public.classes;
create trigger trg_sync_classes_class_name
before insert or update on public.classes
for each row execute function public.sync_classes_class_name();
