-- Daily Use Tool — lock chat username (run once in Supabase SQL Editor; safe to re-run)
-- Once a username is set, it cannot be changed by the user (set_username RPC or direct update).
-- Admin can still change it. Empty/new usernames can still be set once.
create or replace function public.dut_lock_username() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.username is not null and old.username <> ''
     and new.username is distinct from old.username
     and not coalesce(public.is_admin(), false) then
    raise exception 'Username cannot be changed';
  end if;
  return new;
end $$;
drop trigger if exists dut_lock_username on public.profiles;
create trigger dut_lock_username before update on public.profiles
  for each row execute function public.dut_lock_username();
