-- Daily Use Tool — Chat account = main account (run ONCE in Supabase SQL Editor)
-- Every user (existing + new) automatically gets a chat username & display name.
alter table public.profiles add column if not exists username text;
alter table public.profiles add column if not exists display_name text;
create unique index if not exists profiles_username_key on public.profiles (lower(username));

create or replace function public.dut_make_username(p_email text, p_id uuid)
returns text language plpgsql as $$
declare base text; u text; n int := 0;
begin
  base := lower(regexp_replace(split_part(coalesce(p_email,''), '@', 1), '[^a-zA-Z0-9_]', '', 'g'));
  if length(base) < 3 then base := 'user' || substr(replace(p_id::text, '-', ''), 1, 5); end if;
  base := left(base, 20); u := base;
  while exists (select 1 from public.profiles where lower(username) = u) and n < 30 loop
    u := left(base, 16) || floor(1000 + random() * 9000)::int; n := n + 1;
  end loop;
  return u;
end $$;

-- 1) backfill all existing accounts
update public.profiles p
   set username = public.dut_make_username(p.email, p.id),
       display_name = coalesce(nullif(p.display_name, ''), initcap(split_part(coalesce(p.email,''), '@', 1)))
 where p.username is null or p.username = '';

-- 2) auto-create for every new / edited account
create or replace function public.dut_profile_chat_defaults()
returns trigger language plpgsql as $$
begin
  if new.username is null or new.username = '' then
    new.username := public.dut_make_username(new.email, new.id);
  end if;
  if new.display_name is null or new.display_name = '' then
    new.display_name := initcap(split_part(coalesce(new.email,''), '@', 1));
  end if;
  return new;
end $$;
drop trigger if exists dut_profile_chat_defaults on public.profiles;
create trigger dut_profile_chat_defaults before insert or update on public.profiles
  for each row execute function public.dut_profile_chat_defaults();

-- 3) Contact list for the "New chat" screen: every account of the app (never exposes email)
create or replace function public.list_contacts()
returns table (id uuid, username text, display_name text)
language sql security definer set search_path = public stable as $$
  select p.id, p.username, p.display_name
  from public.profiles p
  where auth.uid() is not null
    and p.username is not null
    and p.id <> auth.uid()
    and coalesce(p.status, 'active') not in ('blocked', 'disabled')
  order by lower(coalesce(nullif(p.display_name, ''), p.username))
  limit 500;
$$;
revoke all on function public.list_contacts() from public, anon;
grant execute on function public.list_contacts() to authenticated;
