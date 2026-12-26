
-- ============================================================
-- Daily Use Tool — LOGIN FIX + ADMIN / PERMISSIONS (ek hi file)
-- Supabase Dashboard -> SQL Editor -> New query -> paste -> Run
-- Safe to run many times. It does NOT delete any data.
-- Fixes: "Database error saving new user", "infinite recursion
-- detected in policy", cloud data not loading after login.
-- Adds: admin role, per-user tool permissions, block users,
-- public/default tool settings, admin database tools.
-- ============================================================

create table if not exists public.profiles (
  id uuid references auth.users on delete cascade primary key,
  email text,
  role text default 'user',
  created_at timestamptz default now()
);
alter table public.profiles add column if not exists role text default 'user';
alter table public.profiles add column if not exists username text;
alter table public.profiles add column if not exists display_name text;
alter table public.profiles add column if not exists allowed_tools text[] default '{}';
alter table public.profiles add column if not exists status text default 'active';
alter table public.profiles add column if not exists access_request text;
alter table public.profiles add column if not exists access_request_at timestamptz;
alter table public.profiles add column if not exists last_seen timestamptz;
alter table public.profiles add column if not exists admin_level text;
update public.profiles set admin_level = 'owner' where role = 'admin' and admin_level is null;

create table if not exists public.user_data (
  id uuid default gen_random_uuid() primary key,
  user_id uuid references auth.users on delete cascade not null,
  data_type text not null,
  content jsonb not null default '[]'::jsonb,
  updated_at timestamptz default now()
);
create unique index if not exists user_data_unique on public.user_data(user_id, data_type);

-- App-wide settings (public tools, new-user default tools)
create table if not exists public.app_settings (
  key text primary key,
  value jsonb not null default '[]'::jsonb,
  updated_at timestamptz default now()
);
insert into public.app_settings (key, value) values ('public_tools', '[]'::jsonb) on conflict (key) do nothing;
insert into public.app_settings (key, value) values ('new_user_tools', '[]'::jsonb) on conflict (key) do nothing;

-- 1) Admin check without recursive policy
-- is_admin(): admin role AND (if the admin turned on 2-step) a session that passed the 2-step code
create or replace function public.is_admin()
returns boolean language sql security definer stable set search_path = public as $$
  select exists (select 1 from public.profiles p
                 where p.id = auth.uid() and p.role = 'admin' and coalesce(p.status,'active') <> 'blocked')
     and (coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2'
          or not exists (select 1 from auth.mfa_factors f where f.user_id = auth.uid() and f.status = 'verified'));
$$;
grant execute on function public.is_admin() to authenticated;

-- is_admin_role(): role only (used by the 2-step recovery path, before the code is entered)
create or replace function public.is_admin_role()
returns boolean language sql security definer stable set search_path = public as $$
  select exists (select 1 from public.profiles p
                 where p.id = auth.uid() and p.role = 'admin' and coalesce(p.status,'active') <> 'blocked');
$$;
grant execute on function public.is_admin_role() to authenticated;

-- Admin levels: owner = everything, manager = users + settings, support = view + enable/disable + logout
create or replace function public.admin_can(p_cap text)
returns boolean language sql security definer stable set search_path = public as $$
  select public.is_admin() and exists (
    select 1 from public.profiles p where p.id = auth.uid() and (
      coalesce(p.admin_level, 'owner') = 'owner'
      or (p.admin_level = 'manager' and p_cap in ('view','users_view','users_status','users_edit','settings'))
      or (p.admin_level = 'support' and p_cap in ('view','users_view','users_status'))));
$$;
grant execute on function public.admin_can(text) to authenticated;

-- 2) Signup trigger that can never block a signup (+ default tools for new users)
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare dt text[];
begin
  begin
    begin
      select array(select jsonb_array_elements_text(value)) into dt
        from public.app_settings where key = 'new_user_tools';
    exception when others then dt := '{}';
    end;
    insert into public.profiles (id, email, allowed_tools)
    values (new.id, new.email, coalesce(dt, '{}'))
    on conflict (id) do nothing;
  exception when others then
    null; -- never block account creation
  end;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- 3) Profile rows for people who signed up while the trigger was broken
insert into public.profiles (id, email)
select u.id, u.email from auth.users u
on conflict (id) do nothing;

-- 4) Guard: normal users can NOT change their own role / tools / status / email
create or replace function public.profiles_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  -- admin level bookkeeping
  if coalesce(new.role,'user') <> 'admin' then
    new.admin_level := null;
  elsif old.role is distinct from 'admin' and new.admin_level is null then
    new.admin_level := case when auth.uid() is null then 'owner' else 'support' end;
  end if;
  if new.admin_level is not null and new.admin_level not in ('owner','manager','support') then new.admin_level := 'support'; end if;

  if old.role = 'admin' and (coalesce(new.role,'user') <> 'admin' or coalesce(new.status,'active') = 'blocked')
     and not exists (select 1 from public.profiles p where p.id <> old.id and p.role = 'admin' and coalesce(p.status,'active') <> 'blocked') then
    raise exception 'Last admin ko demote ya disable nahi kar sakte';
  end if;
  if old.role = 'admin' and coalesce(old.admin_level,'owner') = 'owner'
     and (coalesce(new.role,'user') <> 'admin' or coalesce(new.status,'active') = 'blocked' or coalesce(new.admin_level,'owner') <> 'owner')
     and not exists (select 1 from public.profiles p where p.id <> old.id and p.role = 'admin'
                     and coalesce(p.admin_level,'owner') = 'owner' and coalesce(p.status,'active') <> 'blocked') then
    raise exception 'Last Owner ko demote ya disable nahi kar sakte';
  end if;
  if current_setting('app.bypass_guard', true) = '1' then return new; end if;
  if auth.uid() is not null and not public.is_admin() then
    new.id := old.id;
    new.email := old.email;
    new.role := old.role;
    new.status := old.status;
    new.allowed_tools := old.allowed_tools;
    new.admin_level := old.admin_level;
  elsif auth.uid() is not null then
    if (new.role is distinct from old.role or new.admin_level is distinct from old.admin_level) and not public.admin_can('admins') then
      raise exception 'Sirf Owner admin role ya level badal sakta hai';
    end if;
    if old.role = 'admin' and old.id <> auth.uid() and not public.admin_can('admins')
       and (new.status is distinct from old.status or new.allowed_tools is distinct from old.allowed_tools) then
      raise exception 'Admin account sirf Owner badal sakta hai';
    end if;
    if new.status is distinct from old.status and not public.admin_can('users_status') then
      raise exception 'Is level par account enable/disable allowed nahi hai';
    end if;
    if new.allowed_tools is distinct from old.allowed_tools and not public.admin_can('users_edit') then
      raise exception 'Is level par tool permissions badalna allowed nahi hai';
    end if;
  end if;
  return new;
end $$;
drop trigger if exists profiles_guard_trg on public.profiles;
create trigger profiles_guard_trg before update on public.profiles
  for each row execute procedure public.profiles_guard();

-- 5) First admin: works only while NO admin exists yet
create or replace function public.admin_exists()
returns boolean language sql security definer stable set search_path = public as $$
  select exists (select 1 from public.profiles where role = 'admin');
$$;
grant execute on function public.admin_exists() to authenticated;

create or replace function public.claim_first_admin()
returns text language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return 'login'; end if;
  if exists (select 1 from public.profiles where role = 'admin') then return 'taken'; end if;
  perform set_config('app.bypass_guard', '1', true);
  update public.profiles set role = 'admin', status = 'active', admin_level = 'owner' where id = auth.uid();
  return 'ok';
end $$;
grant execute on function public.claim_first_admin() to authenticated;

-- 6) Admin: database statistics
create or replace function public.admin_db_stats()
returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb := '{}'::jsonb; t text; n bigint; sf bigint; sb bigint;
begin
  if not public.admin_can('data') then raise exception 'Sirf Owner database dekh sakta hai'; end if;
  foreach t in array array['profiles','user_data','app_settings','friendships','messages','message_reactions'] loop
    if to_regclass('public.' || t) is not null then
      execute format('select count(*) from public.%I', t) into n;
      r := r || jsonb_build_object(t, n);
    end if;
  end loop;
  begin
    execute 'select count(*), coalesce(sum((metadata->>''size'')::bigint),0) from storage.objects' into sf, sb;
    r := r || jsonb_build_object('storage_files', sf, 'storage_bytes', sb);
  exception when others then null;
  end;
  r := r || jsonb_build_object('db_size', pg_database_size(current_database()));
  return r;
end $$;
grant execute on function public.admin_db_stats() to authenticated;

-- 8) ADMIN ACCOUNT MANAGEMENT: create / edit / disable / delete / logout
create extension if not exists pgcrypto with schema extensions;

drop function if exists public.admin_create_user(text,text,text,text,text[]);
create or replace function public.admin_create_user(p_email text, p_password text, p_name text default null,
  p_role text default 'user', p_tools text[] default '{}', p_level text default 'support')
returns jsonb language plpgsql security definer set search_path = public, extensions, auth as $$
declare uid uuid := gen_random_uuid(); em text := lower(trim(coalesce(p_email,'')));
begin
  if not public.admin_can('users_edit') then raise exception 'Is level par account banana allowed nahi hai'; end if;
  if p_role = 'admin' and not public.admin_can('admins') then raise exception 'Sirf Owner naya admin bana sakta hai'; end if;
  if em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Email sahi nahi hai'; end if;
  if length(coalesce(p_password,'')) < 6 then raise exception 'Password kam se kam 6 character ka ho'; end if;
  if exists (select 1 from auth.users where lower(email) = em) then raise exception 'Ye email pehle se registered hai'; end if;
  insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at, confirmation_token, recovery_token, email_change_token_new, email_change)
  values ('00000000-0000-0000-0000-000000000000', uid, 'authenticated', 'authenticated', em,
    crypt(p_password, gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}'::jsonb, jsonb_build_object('display_name', p_name), now(), now(), '', '', '', '');
  begin
    insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
    values (gen_random_uuid(), uid, uid::text, jsonb_build_object('sub', uid::text, 'email', em, 'email_verified', true), 'email', now(), now(), now());
  exception when undefined_column then
    insert into auth.identities (id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
    values (uid::text, uid, jsonb_build_object('sub', uid::text, 'email', em, 'email_verified', true), 'email', now(), now(), now());
  end;
  perform set_config('app.bypass_guard', '1', true);
  insert into public.profiles (id, email) values (uid, em) on conflict (id) do nothing;
  update public.profiles set display_name = nullif(trim(coalesce(p_name,'')),''),
    role = case when p_role = 'admin' then 'admin' else 'user' end,
    admin_level = case when p_role = 'admin' then (case when p_level in ('owner','manager','support') then p_level else 'support' end) else null end,
    allowed_tools = coalesce(p_tools, '{}'), status = 'active' where id = uid;
  perform public.audit('user.create', em, jsonb_build_object('role', p_role, 'level', case when p_role = 'admin' then p_level end));
  return jsonb_build_object('id', uid, 'email', em);
end $$;
grant execute on function public.admin_create_user(text,text,text,text,text[],text) to authenticated;

create or replace function public.admin_update_user(p_id uuid, p_email text default null, p_password text default null, p_name text default null)
returns jsonb language plpgsql security definer set search_path = public, extensions, auth as $$
declare em text := lower(trim(coalesce(p_email,'')));
begin
  if not public.admin_can('users_edit') then raise exception 'Is level par account edit allowed nahi hai'; end if;
  if not exists (select 1 from auth.users where id = p_id) then raise exception 'User nahi mila'; end if;
  if p_id <> auth.uid() and exists (select 1 from public.profiles where id = p_id and role = 'admin') and not public.admin_can('admins') then
    raise exception 'Admin account sirf Owner badal sakta hai';
  end if;
  perform set_config('app.bypass_guard', '1', true);
  if em <> '' then
    if em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Email sahi nahi hai'; end if;
    if exists (select 1 from auth.users where lower(email) = em and id <> p_id) then raise exception 'Ye email kisi aur account ka hai'; end if;
    update auth.users set email = em, email_confirmed_at = coalesce(email_confirmed_at, now()), updated_at = now() where id = p_id;
    begin update auth.identities set identity_data = identity_data || jsonb_build_object('email', em) where user_id = p_id and provider = 'email';
    exception when others then null; end;
    update public.profiles set email = em where id = p_id;
  end if;
  if coalesce(p_password,'') <> '' then
    if length(p_password) < 6 then raise exception 'Password kam se kam 6 character ka ho'; end if;
    update auth.users set encrypted_password = crypt(p_password, gen_salt('bf')), updated_at = now() where id = p_id;
  end if;
  if p_name is not null then
    update public.profiles set display_name = nullif(trim(p_name),'') where id = p_id;
  end if;
  perform public.audit('user.account', (select email from public.profiles where id = p_id),
    jsonb_build_object('email_changed', em <> '', 'password_reset', coalesce(p_password,'') <> '', 'name', p_name));
  return jsonb_build_object('ok', true);
end $$;
grant execute on function public.admin_update_user(uuid,text,text,text) to authenticated;

-- Disable / enable = real login ban (not only hidden tools)
create or replace function public.admin_set_status(p_id uuid, p_status text)
returns jsonb language plpgsql security definer set search_path = public, auth as $$
begin
  if not public.admin_can('users_status') then raise exception 'Is level par enable/disable allowed nahi hai'; end if;
  if p_id = auth.uid() then raise exception 'Apna account disable nahi kar sakte'; end if;
  if exists (select 1 from public.profiles where id = p_id and role = 'admin') and not public.admin_can('admins') then
    raise exception 'Admin account sirf Owner badal sakta hai';
  end if;
  perform set_config('app.bypass_guard', '1', true);
  if p_status = 'blocked' then
    update auth.users set banned_until = 'infinity', updated_at = now() where id = p_id;
    begin delete from auth.sessions where user_id = p_id; exception when others then null; end;
    update public.profiles set status = 'blocked' where id = p_id;
  else
    update auth.users set banned_until = null, updated_at = now() where id = p_id;
    update public.profiles set status = 'active' where id = p_id;
  end if;
  return jsonb_build_object('ok', true);
end $$;
grant execute on function public.admin_set_status(uuid,text) to authenticated;

create or replace function public.admin_force_logout(p_id uuid)
returns jsonb language plpgsql security definer set search_path = public, auth as $$
begin
  if not public.admin_can('users_status') then raise exception 'Is level par force logout allowed nahi hai'; end if;
  if p_id <> auth.uid() and exists (select 1 from public.profiles where id = p_id and role = 'admin') and not public.admin_can('admins') then
    raise exception 'Admin account sirf Owner badal sakta hai';
  end if;
  begin delete from auth.sessions where user_id = p_id; exception when others then null; end;
  perform public.audit('user.logout', (select email from public.profiles where id = p_id), null);
  return jsonb_build_object('ok', true);
end $$;
grant execute on function public.admin_force_logout(uuid) to authenticated;

create or replace function public.admin_delete_user(p_id uuid)
returns jsonb language plpgsql security definer set search_path = public, auth as $$
declare em text;
begin
  if not public.admin_can('users_delete') then raise exception 'Sirf Owner account delete kar sakta hai'; end if;
  if p_id = auth.uid() then raise exception 'Apna account delete nahi kar sakte'; end if;
  select email into em from public.profiles where id = p_id;
  if exists (select 1 from public.profiles where id = p_id and role = 'admin')
     and (select count(*) from public.profiles where role = 'admin') <= 1 then
    raise exception 'Last admin delete nahi ho sakta';
  end if;
  delete from auth.users where id = p_id;   -- profile, synced data, chats cascade
  delete from public.profiles where id = p_id;
  perform public.audit('user.delete', em, null);
  return jsonb_build_object('ok', true);
end $$;
grant execute on function public.admin_delete_user(uuid) to authenticated;


-- 9) ADMIN CONTROL CENTER: audit log, app updates (OTA), triggers
create table if not exists public.admin_audit (
  id bigserial primary key,
  at timestamptz default now(),
  actor uuid,
  actor_email text,
  action text not null,
  target text,
  detail jsonb
);
alter table public.admin_audit enable row level security;
drop policy if exists "audit admin read" on public.admin_audit;
create policy "audit admin read" on public.admin_audit for select using (public.is_admin());
revoke insert, update, delete on public.admin_audit from anon, authenticated;

create or replace function public.audit(p_action text, p_target text, p_detail jsonb default null)
returns void language plpgsql security definer set search_path = public, auth as $$
declare em text;
begin
  select email into em from public.profiles where id = auth.uid();
  insert into public.admin_audit (actor, actor_email, action, target, detail)
  values (auth.uid(), em, p_action, p_target, p_detail);
end $$;
revoke all on function public.audit(text, text, jsonb) from public, anon, authenticated;

create or replace function public.profiles_audit()
returns trigger language plpgsql security definer set search_path = public as $$
declare ch jsonb := '{}'::jsonb;
begin
  if auth.uid() is null or not public.is_admin() then return new; end if;
  if new.role is distinct from old.role then ch := ch || jsonb_build_object('role', jsonb_build_array(old.role, new.role)); end if;
  if new.status is distinct from old.status then ch := ch || jsonb_build_object('status', jsonb_build_array(old.status, new.status)); end if;
  if new.allowed_tools is distinct from old.allowed_tools then
    ch := ch || jsonb_build_object('tools', jsonb_build_array(to_jsonb(old.allowed_tools), to_jsonb(new.allowed_tools)));
  end if;
  if ch <> '{}'::jsonb then perform public.audit('user.update', new.email, ch); end if;
  return new;
end $$;
drop trigger if exists profiles_audit_trg on public.profiles;
create trigger profiles_audit_trg after update on public.profiles
  for each row execute procedure public.profiles_audit();

create or replace function public.settings_audit()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or not public.is_admin() then return new; end if;
  if tg_op = 'UPDATE' and old.value is not distinct from new.value then return new; end if;
  perform public.audit('settings.' || new.key, new.key, new.value);
  return new;
end $$;
drop trigger if exists settings_audit_trg on public.app_settings;
create trigger settings_audit_trg after insert or update on public.app_settings
  for each row execute procedure public.settings_audit();

create or replace function public.userdata_audit()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and old.user_id <> auth.uid() and public.is_admin() then
    perform public.audit('data.delete', coalesce((select email from public.profiles where id = old.user_id), old.user_id::text),
      jsonb_build_object('type', old.data_type));
  end if;
  return old;
end $$;
drop trigger if exists userdata_audit_trg on public.user_data;
create trigger userdata_audit_trg after delete on public.user_data
  for each row execute procedure public.userdata_audit();

-- App releases (admin publishes a new app version from the Admin Panel)
create table if not exists public.app_releases (
  build int primary key,
  notes text,
  size int,
  sha256 text not null,
  path text not null,
  mandatory boolean default false,
  is_active boolean default false,
  created_at timestamptz default now(),
  created_by uuid,
  activated_at timestamptz
);
alter table public.app_releases enable row level security;
drop policy if exists "releases admin read" on public.app_releases;
create policy "releases admin read" on public.app_releases for select using (public.is_admin());
revoke insert, update, delete on public.app_releases from anon, authenticated;
create unique index if not exists app_releases_one_active on public.app_releases ((true)) where is_active;

create or replace function public.get_active_release()
returns jsonb language sql security definer stable set search_path = public as $$
  select to_jsonb(r) from (
    select build, notes, size, sha256, path, mandatory, created_at, activated_at
    from public.app_releases where is_active limit 1
  ) r;
$$;
grant execute on function public.get_active_release() to anon, authenticated;

create or replace function public.admin_activate_release(p_build int)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.admin_can('updates') then raise exception 'Sirf Owner update publish kar sakta hai'; end if;
  if p_build is not null and not exists (select 1 from public.app_releases where build = p_build) then
    raise exception 'Build % nahi mila', p_build;
  end if;
  update public.app_releases set is_active = false where is_active;
  if p_build is not null then
    update public.app_releases set is_active = true, activated_at = now() where build = p_build;
  end if;
  perform public.audit('release.activate', coalesce('build ' || p_build, 'bundled version (OTA off)'), null);
  return jsonb_build_object('active', p_build);
end $$;
grant execute on function public.admin_activate_release(int) to authenticated;

create or replace function public.admin_publish_release(p_build int, p_notes text, p_path text, p_size int, p_sha text,
  p_mandatory boolean default false, p_activate boolean default false)
returns jsonb language plpgsql security definer set search_path = public as $$
declare mx int;
begin
  if not public.admin_can('updates') then raise exception 'Sirf Owner update publish kar sakta hai'; end if;
  select coalesce(max(build), 0) into mx from public.app_releases;
  if p_build <= mx then raise exception 'Build % purani hai (abhi latest build %)', p_build, mx; end if;
  if coalesce(p_sha,'') !~ '^[0-9a-f]{64}$' then raise exception 'File hash galat hai'; end if;
  insert into public.app_releases (build, notes, size, sha256, path, mandatory, created_by)
  values (p_build, nullif(trim(coalesce(p_notes,'')),''), p_size, p_sha, p_path, coalesce(p_mandatory,false), auth.uid());
  perform public.audit('release.publish', 'build ' || p_build, jsonb_build_object('notes', p_notes, 'size', p_size, 'sha256', p_sha, 'mandatory', p_mandatory));
  if p_activate then perform public.admin_activate_release(p_build); end if;
  return jsonb_build_object('build', p_build);
end $$;
grant execute on function public.admin_publish_release(int,text,text,int,text,boolean,boolean) to authenticated;

create or replace function public.admin_delete_release(p_build int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare pth text;
begin
  if not public.admin_can('updates') then raise exception 'Sirf Owner update publish kar sakta hai'; end if;
  if exists (select 1 from public.app_releases where build = p_build and is_active) then
    raise exception 'Active build delete nahi ho sakta — pehle koi aur build active karo';
  end if;
  delete from public.app_releases where build = p_build returning path into pth;
  perform public.audit('release.delete', 'build ' || p_build, null);
  return jsonb_build_object('path', pth);
end $$;
grant execute on function public.admin_delete_release(int) to authenticated;

-- Storage bucket for app files (public read, only admin can write)
insert into storage.buckets (id, name, public, file_size_limit)
values ('app-releases', 'app-releases', true, 20971520)
on conflict (id) do update set public = true;

do $$ begin
  drop policy if exists "releases upload admin" on storage.objects;
  create policy "releases upload admin" on storage.objects for insert to authenticated
    with check (bucket_id = 'app-releases' and public.admin_can('updates'));
  drop policy if exists "releases select admin" on storage.objects;
  create policy "releases select admin" on storage.objects for select to authenticated
    using (bucket_id = 'app-releases');
  drop policy if exists "releases update admin" on storage.objects;
  create policy "releases update admin" on storage.objects for update to authenticated
    using (bucket_id = 'app-releases' and public.admin_can('updates')) with check (bucket_id = 'app-releases' and public.admin_can('updates'));
  drop policy if exists "releases delete admin" on storage.objects;
  create policy "releases delete admin" on storage.objects for delete to authenticated
    using (bucket_id = 'app-releases' and public.admin_can('updates'));
exception when others then
  raise notice 'Storage policies could not be created here: %', sqlerrm;
end $$;

-- Error log (every device reports app errors here; only admin can read)
create table if not exists public.app_errors (
  id bigserial primary key,
  at timestamptz default now(),
  user_id uuid,
  email text,
  build int,
  tool text,
  message text,
  stack text,
  url text,
  ua text,
  fp text,
  count int default 1
);
create index if not exists app_errors_at_idx on public.app_errors (at desc);
alter table public.app_errors enable row level security;
drop policy if exists "errors admin read" on public.app_errors;
create policy "errors admin read" on public.app_errors for select using (public.is_admin());
revoke insert, update, delete on public.app_errors from anon, authenticated;

create or replace function public.log_app_error(p_build int, p_tool text, p_message text, p_stack text, p_url text, p_ua text, p_fp text)
returns void language plpgsql security definer set search_path = public, auth as $$
declare em text; v_fp text := left(coalesce(nullif(p_fp,''), p_message, ''), 200);
begin
  if coalesce(p_message,'') = '' then return; end if;
  if (select count(*) from public.app_errors where at > now() - interval '1 minute') >= 120 then return; end if;
  select email into em from public.profiles where id = auth.uid();
  update public.app_errors set count = count + 1, at = now()
  where id = (select id from public.app_errors
              where fp = v_fp and coalesce(build,0) = coalesce(p_build,0) and at > now() - interval '1 day'
              order by at desc limit 1);
  if not found then
    insert into public.app_errors (user_id, email, build, tool, message, stack, url, ua, fp)
    values (auth.uid(), em, p_build, left(p_tool,60), left(p_message,500), left(p_stack,2000), left(p_url,200), left(p_ua,200), v_fp);
  end if;
  if random() < 0.02 then delete from public.app_errors where at < now() - interval '30 days'; end if;
end $$;
grant execute on function public.log_app_error(int,text,text,text,text,text,text) to anon, authenticated;

create or replace function public.admin_clear_errors()
returns jsonb language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not public.admin_can('errors_clear') then raise exception 'Sirf Owner error log saaf kar sakta hai'; end if;
  delete from public.app_errors; get diagnostics n = row_count;
  perform public.audit('errors.clear', n || ' rows', null);
  return jsonb_build_object('deleted', n);
end $$;
grant execute on function public.admin_clear_errors() to authenticated;

-- Keep-alive (a daily ping from Cloudflare/GitHub stops the free Supabase project from pausing)
create table if not exists public.app_keepalive (id int primary key, at timestamptz default now());
alter table public.app_keepalive enable row level security;
revoke all on public.app_keepalive from anon, authenticated;
create or replace function public.keepalive_ping()
returns timestamptz language plpgsql security definer set search_path = public as $$
begin
  insert into public.app_keepalive (id, at) values (1, now())
  on conflict (id) do update set at = now();
  return now();
end $$;
grant execute on function public.keepalive_ping() to anon, authenticated;

-- Health check (admin only): one call that inspects the whole backend
create or replace function public.admin_health()
returns jsonb language plpgsql security definer set search_path = public, auth, storage as $$
declare r jsonb; rls jsonb := '{}'::jsonb; t text;
begin
  if not public.admin_can('view') then raise exception 'admin only'; end if;
  foreach t in array array['profiles','user_data','app_settings','admin_audit','app_releases','app_errors','app_keepalive','guest_visits','tool_usage','admin_secrets','friendships','messages','message_reactions'] loop
    rls := rls || jsonb_build_object(t, case
      when to_regclass('public.' || t) is null then 'missing'
      when (select c.relrowsecurity from pg_class c where c.oid = to_regclass('public.' || t)) then 'ok'
      else 'rls_off' end);
  end loop;
  r := jsonb_build_object(
    'sql_ver', 3,
    'tables', rls,
    'users_auth', (select count(*) from auth.users),
    'users_profiles', (select count(*) from public.profiles),
    'admins', (select count(*) from public.profiles where role = 'admin' and coalesce(status,'active') = 'active'),
    'admins_mfa', (select count(*) from public.profiles p where p.role = 'admin' and coalesce(p.status,'active') = 'active'
                   and exists (select 1 from auth.mfa_factors f where f.user_id = p.id and f.status = 'verified')),
    'signup_trigger', exists (select 1 from pg_trigger where tgrelid = 'auth.users'::regclass and not tgisinternal),
    'releases_bucket', (select jsonb_build_object('public', b.public) from storage.buckets b where b.id = 'app-releases'),
    'chat_bucket', exists (select 1 from storage.buckets b where b.id = 'chat-media'),
    'db_bytes', pg_database_size(current_database()),
    'active_build', (select build from public.app_releases where is_active),
    'errors_24h', (select count(*) from public.app_errors where at > now() - interval '24 hours'),
    'last_keepalive', (select at from public.app_keepalive where id = 1),
    'last_seen', (select max(last_seen) from public.profiles)
  );
  return r;
end $$;
grant execute on function public.admin_health() to authenticated;

-- Admin security: 2-step recovery codes, team overview, level changes
create table if not exists public.admin_recovery (
  id bigserial primary key, user_id uuid not null, code_hash text not null,
  used_at timestamptz, created_at timestamptz default now());
create index if not exists admin_recovery_user_idx on public.admin_recovery (user_id);
alter table public.admin_recovery enable row level security;
revoke all on public.admin_recovery from anon, authenticated;
create table if not exists public.admin_recovery_fail (user_id uuid, at timestamptz default now());
alter table public.admin_recovery_fail enable row level security;
revoke all on public.admin_recovery_fail from anon, authenticated;

create or replace function public.admin_set_recovery_codes(p_hashes text[])
returns jsonb language plpgsql security definer set search_path = public as $$
declare h text;
begin
  if not public.is_admin() then raise exception 'admin only'; end if;
  if p_hashes is null or coalesce(array_length(p_hashes,1),0) > 12 then raise exception 'Codes galat hain'; end if;
  delete from public.admin_recovery where user_id = auth.uid();
  foreach h in array p_hashes loop
    if h !~ '^[0-9a-f]{64}$' then raise exception 'Code hash galat hai'; end if;
    insert into public.admin_recovery (user_id, code_hash) values (auth.uid(), h);
  end loop;
  perform public.audit('security.recovery_codes', (select email from public.profiles where id = auth.uid()),
    jsonb_build_object('count', coalesce(array_length(p_hashes,1),0)));
  return jsonb_build_object('ok', true);
end $$;
grant execute on function public.admin_set_recovery_codes(text[]) to authenticated;

-- Lost the authenticator? One recovery code switches 2-step OFF for that admin (then enable it again).
create or replace function public.use_recovery_code(p_code text)
returns jsonb language plpgsql security definer set search_path = public, auth as $$
declare v_id bigint; h text;
begin
  if auth.uid() is null then raise exception 'Pehle login karo'; end if;
  if not public.is_admin_role() then raise exception 'Ye account admin nahi hai'; end if;
  if (select count(*) from public.admin_recovery_fail where user_id = auth.uid() and at > now() - interval '15 minutes') >= 5 then
    raise exception 'Bahut galat koshish — 15 minute baad dobara try karo';
  end if;
  h := encode(sha256(convert_to(upper(regexp_replace(coalesce(p_code,''), '[^A-Za-z0-9]', '', 'g')), 'UTF8')), 'hex');
  select id into v_id from public.admin_recovery where user_id = auth.uid() and used_at is null and code_hash = h limit 1;
  if v_id is null then
    insert into public.admin_recovery_fail (user_id) values (auth.uid());
    return jsonb_build_object('ok', false);
  end if;
  delete from auth.mfa_factors where user_id = auth.uid();
  delete from public.admin_recovery where user_id = auth.uid();
  perform public.audit('security.recovery_used', (select email from public.profiles where id = auth.uid()), null);
  return jsonb_build_object('ok', true);
end $$;
grant execute on function public.use_recovery_code(text) to authenticated;

create or replace function public.admin_security_overview()
returns jsonb language plpgsql security definer set search_path = public, auth as $$
declare r jsonb;
begin
  if not public.admin_can('view') then raise exception 'admin only'; end if;
  select jsonb_build_object(
    'me', jsonb_build_object(
      'mfa', exists (select 1 from auth.mfa_factors f where f.user_id = auth.uid() and f.status = 'verified'),
      'codes_left', (select count(*) from public.admin_recovery where user_id = auth.uid() and used_at is null)),
    'admins', coalesce((select jsonb_agg(jsonb_build_object(
        'id', p.id, 'email', p.email, 'name', p.display_name,
        'level', coalesce(p.admin_level, 'owner'), 'status', coalesce(p.status, 'active'),
        'mfa', exists (select 1 from auth.mfa_factors f where f.user_id = p.id and f.status = 'verified'),
        'last_sign_in', (select u.last_sign_in_at from auth.users u where u.id = p.id)) order by p.created_at)
      from public.profiles p where p.role = 'admin'), '[]'::jsonb)
  ) into r;
  return r;
end $$;
grant execute on function public.admin_security_overview() to authenticated;

create or replace function public.admin_set_level(p_id uuid, p_level text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.admin_can('admins') then raise exception 'Sirf Owner admin level badal sakta hai'; end if;
  if p_level not in ('owner','manager','support') then raise exception 'Level galat hai'; end if;
  if not exists (select 1 from public.profiles where id = p_id and role = 'admin') then raise exception 'Ye account admin nahi hai'; end if;
  update public.profiles set admin_level = p_level where id = p_id;
  perform public.audit('admin.level', (select email from public.profiles where id = p_id), jsonb_build_object('level', p_level));
  return jsonb_build_object('ok', true);
end $$;
grant execute on function public.admin_set_level(uuid,text) to authenticated;

-- Guest visits: people who use the app WITHOUT login (IP + country + tools). Admin can block an IP.
create table if not exists public.guest_visits (
  ip text primary key,
  country text,
  ua text,
  first_seen timestamptz default now(),
  last_seen timestamptz default now(),
  visits int default 1,
  tools jsonb default '{}'::jsonb,
  blocked boolean default false,
  note text
);
create index if not exists guest_visits_last_idx on public.guest_visits (last_seen desc);
alter table public.guest_visits enable row level security;
drop policy if exists "guests admin read" on public.guest_visits;
create policy "guests admin read" on public.guest_visits for select using (public.admin_can('view'));
revoke insert, update, delete on public.guest_visits from anon, authenticated;

create or replace function public.log_guest_visit(p_ip text, p_country text, p_ua text, p_tool text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_ip text := lower(trim(coalesce(p_ip,''))); r public.guest_visits; cfg jsonb;
  hdr jsonb; v_srv text; v_cc text; v_country text := p_country;
begin
  -- The IP/country the server itself saw (Cloudflare header) wins over what the browser claims
  begin hdr := nullif(current_setting('request.headers', true), '')::jsonb; exception when others then hdr := null; end;
  v_srv := lower(trim(coalesce(nullif(hdr ->> 'cf-connecting-ip',''), split_part(coalesce(hdr ->> 'x-forwarded-for',''), ',', 1), '')));
  if v_srv ~ '^[0-9a-f:.]{3,45}$' then v_ip := v_srv; end if;
  v_cc := nullif(trim(coalesce(hdr ->> 'cf-ipcountry','')), '');
  if v_cc is not null and v_cc <> 'XX' then v_country := v_cc; end if;
  select value into cfg from public.app_settings where key = 'guest_log';
  if cfg is not null and cfg ->> 'on' = 'false' then return jsonb_build_object('logged', false, 'blocked', false); end if;
  if v_ip !~ '^[0-9a-f:.]{3,45}$' then return jsonb_build_object('logged', false, 'blocked', false); end if;
  if not exists (select 1 from public.guest_visits where ip = v_ip)
     and (select count(*) from public.guest_visits) >= 20000 then
    return jsonb_build_object('logged', false, 'blocked', false);
  end if;
  insert into public.guest_visits (ip, country, ua) values (v_ip, left(nullif(v_country,''),8), left(p_ua,200))
  on conflict (ip) do update set
    country = coalesce(excluded.country, public.guest_visits.country),
    ua = coalesce(excluded.ua, public.guest_visits.ua),
    visits = public.guest_visits.visits + case when public.guest_visits.last_seen < now() - interval '30 minutes' then 1 else 0 end,
    last_seen = now()
  returning * into r;
  if p_tool is not null and p_tool ~ '^[A-Za-z0-9_]{1,30}$' then
    update public.guest_visits
       set tools = jsonb_set(coalesce(tools,'{}'::jsonb), array[p_tool], to_jsonb(coalesce((tools ->> p_tool)::int, 0) + 1))
     where ip = v_ip;
  end if;
  if random() < 0.01 then
    delete from public.guest_visits where last_seen < now() - interval '90 days' and not blocked and note is null;
  end if;
  return jsonb_build_object('logged', true, 'blocked', coalesce(r.blocked, false));
end $$;
grant execute on function public.log_guest_visit(text,text,text,text) to anon, authenticated;

create or replace function public.admin_guest_set(p_ip text, p_blocked boolean default null, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.admin_can('users_status') then raise exception 'Is level par guest block/unblock allowed nahi hai'; end if;
  update public.guest_visits
     set blocked = coalesce(p_blocked, blocked),
         note = case when p_note is null then note else nullif(trim(p_note), '') end
   where ip = p_ip;
  if not found then raise exception 'Ye IP list me nahi hai'; end if;
  perform public.audit(case when p_blocked is true then 'guest.block' when p_blocked is false then 'guest.unblock' else 'guest.note' end,
                       p_ip, case when p_note is not null then jsonb_build_object('note', p_note) end);
  return jsonb_build_object('ok', true);
end $$;
grant execute on function public.admin_guest_set(text,boolean,text) to authenticated;

create or replace function public.admin_guest_delete(p_ip text default null, p_older_than_days int default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not public.admin_can('users_delete') then raise exception 'Sirf Owner guest records delete kar sakta hai'; end if;
  if p_ip is not null then
    delete from public.guest_visits where ip = p_ip;
  elsif p_older_than_days is not null and p_older_than_days >= 1 then
    delete from public.guest_visits where last_seen < now() - make_interval(days => p_older_than_days) and not blocked;
  else
    raise exception 'IP ya din batao';
  end if;
  get diagnostics n = row_count;
  perform public.audit('guest.delete', coalesce(p_ip, 'older than ' || p_older_than_days || ' days'), jsonb_build_object('rows', n));
  return jsonb_build_object('deleted', n);
end $$;
grant execute on function public.admin_guest_delete(text,int) to authenticated;

-- 7) Row level security
alter table public.profiles enable row level security;
alter table public.user_data enable row level security;
alter table public.app_settings enable row level security;

drop policy if exists "own profile select" on public.profiles;
create policy "own profile select" on public.profiles for select using (auth.uid() = id);

drop policy if exists "own profile update" on public.profiles;
create policy "own profile update" on public.profiles for update using (auth.uid() = id);

drop policy if exists "own profile insert" on public.profiles;
create policy "own profile insert" on public.profiles for insert
  with check (auth.uid() = id and coalesce(role,'user') = 'user' and coalesce(status,'active') = 'active'
              and coalesce(array_length(allowed_tools,1),0) = 0);

drop policy if exists "admin profile select" on public.profiles;
create policy "admin profile select" on public.profiles for select using (public.is_admin());

drop policy if exists "admin profile update" on public.profiles;
create policy "admin profile update" on public.profiles for update using (public.is_admin()) with check (public.is_admin());

drop policy if exists "own data all" on public.user_data;
create policy "own data all" on public.user_data for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

drop policy if exists "admin data select" on public.user_data;
create policy "admin data select" on public.user_data for select using (public.admin_can('data'));

drop policy if exists "admin data delete" on public.user_data;
create policy "admin data delete" on public.user_data for delete using (public.admin_can('data'));

drop policy if exists "public settings read" on public.app_settings;
create policy "public settings read" on public.app_settings for select
  using (key in ('public_tools', 'announcement', 'maintenance', 'disabled_tools', 'assistant_name', 'assistant_look', 'assistant_connect', 'ui_anim', 'home_layout'));

drop policy if exists "admin settings all" on public.app_settings;
create policy "admin settings all" on public.app_settings for all using (public.admin_can('settings')) with check (public.admin_can('settings'));

grant select on public.app_settings to anon, authenticated;
grant insert, update, delete on public.app_settings to authenticated;

-- ------------------------------------------------------------
-- After this SQL, new app versions can be published from Admin Panel -> Updates.
-- Make YOURSELF admin: sign up / log in in the app, then open
-- Account page and press the "Is account ko Admin banao" button
-- (works only while no admin exists). OR run this line with your email:
-- update public.profiles set role = 'admin' where email = 'you@example.com';
-- ------------------------------------------------------------

-- ------------------------------------------------------------
-- Build 27: usage stats + Telegram alerts
-- ------------------------------------------------------------
-- 1) Which tools are used (counts only; no content)
create table if not exists public.tool_usage (
  day date not null default current_date,
  tool text not null,
  uid uuid not null default '00000000-0000-0000-0000-000000000000',
  n int not null default 0,
  primary key (day, tool, uid)
);
alter table public.tool_usage enable row level security;
revoke all on public.tool_usage from anon, authenticated;

create or replace function public.log_tool_use(p jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare k text; v int; u uuid := coalesce(auth.uid(), '00000000-0000-0000-0000-000000000000'::uuid);
begin
  if p is null or jsonb_typeof(p) <> 'object' then return; end if;
  for k, v in
    select e.key, case when jsonb_typeof(e.value) = 'number' then least(greatest((e.value #>> '{}')::numeric, 0), 500)::int else 0 end
    from jsonb_each(p) e limit 40
  loop
    if k ~ '^[A-Za-z0-9_]{1,24}$' and v > 0 then
      insert into public.tool_usage (day, tool, uid, n) values (current_date, k, u, v)
      on conflict (day, tool, uid) do update set n = public.tool_usage.n + excluded.n;
    end if;
  end loop;
  if random() < 0.01 then delete from public.tool_usage where day < current_date - 120; end if;
exception when others then null;
end $$;
grant execute on function public.log_tool_use(jsonb) to anon, authenticated;

create or replace function public.admin_usage(p_days int default 30)
returns jsonb language plpgsql security definer stable set search_path = public as $$
declare z uuid := '00000000-0000-0000-0000-000000000000'; d int := greatest(1, least(coalesce(p_days, 30), 120));
begin
  if not public.admin_can('view') then raise exception 'admin only'; end if;
  return jsonb_build_object(
    'tools', coalesce((select jsonb_agg(x order by (x->>'opens')::int desc) from (
      select jsonb_build_object('tool', tool, 'opens', sum(n), 'users', count(distinct uid) filter (where uid <> z), 'guests', count(distinct uid) filter (where uid = z)) x
      from public.tool_usage where day > current_date - d group by tool) s), '[]'::jsonb),
    'days', coalesce((select jsonb_agg(x order by x->>'day') from (
      select jsonb_build_object('day', day, 'opens', sum(n), 'users', count(distinct uid) filter (where uid <> z)) x
      from public.tool_usage where day > current_date - d group by day) s), '[]'::jsonb),
    'active_users', (select count(distinct uid) from public.tool_usage where day > current_date - d and uid <> z),
    'total_opens', (select coalesce(sum(n), 0) from public.tool_usage where day > current_date - d));
end $$;
grant execute on function public.admin_usage(int) to authenticated;

-- 2) Telegram alerts (bot token is stored in a table nobody but the database itself can read)
do $$ begin create extension if not exists pg_net with schema extensions; exception when others then null; end $$;
create table if not exists public.admin_secrets (key text primary key, value text);
alter table public.admin_secrets enable row level security;
revoke all on public.admin_secrets from anon, authenticated;

create or replace function public.tg_on(ev text)
returns boolean language plpgsql security definer stable set search_path = public as $$
declare e jsonb;
begin
  select value::jsonb into e from public.admin_secrets where key = 'tg_events';
  if not exists (select 1 from public.admin_secrets where key = 'tg_token') then return false; end if;
  return coalesce((e ->> ev)::boolean, true);
exception when others then return false;
end $$;

create or replace function public.tg_send(msg text)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare tok text; cid text;
begin
  select value into tok from public.admin_secrets where key = 'tg_token';
  select value into cid from public.admin_secrets where key = 'tg_chat';
  if coalesce(tok, '') = '' or coalesce(cid, '') = '' then return; end if;
  perform net.http_post(
    url := 'https://api.telegram.org/bot' || tok || '/sendMessage',
    body := jsonb_build_object('chat_id', cid, 'text', left(coalesce(msg, ''), 3500)),
    headers := '{"Content-Type":"application/json"}'::jsonb);
exception when others then null;
end $$;
revoke all on function public.tg_send(text) from public, anon, authenticated;
revoke all on function public.tg_on(text) from public, anon, authenticated;

create or replace function public.tg_trg_error() returns trigger language plpgsql security definer set search_path = public as $$
declare last_at timestamptz;
begin
  if not public.tg_on('errors') then return new; end if;
  select (value)::timestamptz into last_at from public.admin_secrets where key = 'tg_last_err';
  if last_at is not null and now() - last_at < interval '60 seconds' then return new; end if;
  insert into public.admin_secrets (key, value) values ('tg_last_err', now()::text)
    on conflict (key) do update set value = excluded.value;
  perform public.tg_send('⚠ App error' || E'\n' || 'Tool: ' || coalesce(new.tool, '-') || E'\n' || left(coalesce(new.message, ''), 300) || E'\n' || 'User: ' || coalesce(new.email, 'guest') || ' · build ' || coalesce(new.build::text, '?'));
  return new;
exception when others then return new;
end $$;
drop trigger if exists tg_on_error on public.app_errors;
create trigger tg_on_error after insert on public.app_errors for each row execute function public.tg_trg_error();

create or replace function public.tg_trg_signup() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if public.tg_on('signup') then perform public.tg_send('🆕 Naya user: ' || coalesce(new.email, '?')); end if;
  return new;
exception when others then return new;
end $$;
drop trigger if exists tg_on_signup on public.profiles;
create trigger tg_on_signup after insert on public.profiles for each row execute function public.tg_trg_signup();

create or replace function public.tg_trg_audit() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if public.tg_on('admin') then perform public.tg_send('🛡 Admin action: ' || coalesce(new.action, '?') || E'\n' || 'Target: ' || coalesce(new.target, '-') || E'\n' || 'By: ' || coalesce(new.actor_email, '?')); end if;
  return new;
exception when others then return new;
end $$;
drop trigger if exists tg_on_audit on public.admin_audit;
create trigger tg_on_audit after insert on public.admin_audit for each row execute function public.tg_trg_audit();

-- owner-only controls
create or replace function public.admin_tg_save(p_token text, p_chat text, p_events jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.admin_can('tg') then raise exception 'owner only'; end if;
  if coalesce(p_token, '') <> '' then insert into public.admin_secrets values ('tg_token', trim(p_token)) on conflict (key) do update set value = excluded.value; end if;
  if coalesce(p_chat, '') <> '' then insert into public.admin_secrets values ('tg_chat', trim(p_chat)) on conflict (key) do update set value = excluded.value; end if;
  if p_events is not null then insert into public.admin_secrets values ('tg_events', p_events::text) on conflict (key) do update set value = excluded.value; end if;
end $$;
create or replace function public.admin_tg_status()
returns jsonb language plpgsql security definer stable set search_path = public as $$
declare tok text; cid text; ev text;
begin
  if not public.admin_can('tg') then raise exception 'owner only'; end if;
  select value into tok from public.admin_secrets where key = 'tg_token';
  select value into cid from public.admin_secrets where key = 'tg_chat';
  select value into ev from public.admin_secrets where key = 'tg_events';
  return jsonb_build_object('token', coalesce(tok, '') <> '', 'token_hint', case when coalesce(tok,'') = '' then '' else '…' || right(tok, 4) end,
    'chat', coalesce(cid, ''), 'events', coalesce(ev::jsonb, '{"errors":true,"signup":true,"admin":true}'::jsonb),
    'pg_net', exists (select 1 from pg_extension where extname = 'pg_net'));
end $$;
create or replace function public.admin_tg_test()
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.admin_can('tg') then raise exception 'owner only'; end if;
  perform public.tg_send('✅ Daily Use Tool: Telegram alerts chal rahe hain.');
end $$;
create or replace function public.admin_tg_clear()
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.admin_can('tg') then raise exception 'owner only'; end if;
  delete from public.admin_secrets where key in ('tg_token', 'tg_chat', 'tg_events', 'tg_last_err');
end $$;
grant execute on function public.admin_tg_save(text, text, jsonb), public.admin_tg_status(), public.admin_tg_test(), public.admin_tg_clear() to authenticated;
