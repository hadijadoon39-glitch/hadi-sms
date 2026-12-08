-- HADI SMS: 020 — complete the database setup for login.
--
-- The app (login, splash, session router) calls the RPC
-- public.ensure_my_school_link() after sign-in, but no migration ever
-- defined that function, so every login failed with the generic
-- "Authentication failed" error even with a correct password.
-- This migration defines it, and re-asserts the new-user signup trigger
-- from 999 (idempotent) so dashboard-created users also get a profile row.
--
-- What ensure_my_school_link() does for the signed-in user:
--   * creates a profiles row if none exists (role from user metadata,
--     default 'principal'; school_id from metadata when present), and
--   * fills in a missing school_id from metadata when one is available.
-- It never overwrites an existing role or school_id.
-- A profile with no school_id still cannot log in: the app then reports
-- "Your account is not linked to a school" until an admin links it.

create or replace function public.ensure_my_school_link()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_meta jsonb;
  v_role text;
  v_school_id integer;
begin
  if v_uid is null then
    raise exception 'Not authenticated';
  end if;

  select coalesce(raw_app_meta_data, '{}'::jsonb)
      || coalesce(raw_user_meta_data, '{}'::jsonb)
    into v_meta
    from auth.users
   where id = v_uid;

  v_role := lower(trim(coalesce(v_meta ->> 'role', 'principal')));
  if v_role = 'admin' then v_role := 'principal'; end if;
  if v_role not in ('principal', 'teacher', 'parent', 'staff') then
    v_role := 'principal';
  end if;

  begin
    v_school_id := nullif(trim(coalesce(v_meta ->> 'school_id', '')), '')::integer;
  exception when others then
    v_school_id := null;
  end;

  insert into public.profiles (id, email, role, full_name, school_id, is_active)
  select v_uid,
         u.email,
         v_role,
         coalesce(v_meta ->> 'full_name', v_meta ->> 'name', ''),
         v_school_id,
         true
    from auth.users u
   where u.id = v_uid
  on conflict (id) do update set
    school_id = coalesce(public.profiles.school_id, excluded.school_id);
end;
$$;

revoke all on function public.ensure_my_school_link() from public;
grant execute on function public.ensure_my_school_link() to authenticated;

-- Re-assert the new-user signup trigger (999_auth_signup_trigger.sql).
-- Safe to re-run: drops the trigger first, then recreates it.
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_school_signup();
