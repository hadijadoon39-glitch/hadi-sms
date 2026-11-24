-- HADI SMS: 999 — wire the new-user signup trigger (run LAST).
--
-- 20261002093000 defines public.handle_new_school_signup() but never
-- creates the trigger on auth.users, so signing up would never create
-- a profiles row and every later query would fail with
-- "School ID not found". This file creates that trigger.
-- It must run AFTER 20261002093000 (hence the 999 prefix).

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_school_signup();
