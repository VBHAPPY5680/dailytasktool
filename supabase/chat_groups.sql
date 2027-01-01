-- Daily Use Tool — Chat groups (run once in Supabase SQL Editor; safe to re-run)
create table if not exists public.chat_groups (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 60),
  created_by uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
create table if not exists public.chat_group_members (
  group_id uuid not null references public.chat_groups(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'member',
  joined_at timestamptz not null default now(),
  primary key (group_id, user_id)
);
create table if not exists public.group_messages (
  id bigserial primary key,
  group_id uuid not null references public.chat_groups(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 4000),
  created_at timestamptz not null default now()
);
create index if not exists group_messages_group_idx on public.group_messages (group_id, id);
create index if not exists chat_group_members_user_idx on public.chat_group_members (user_id);

create or replace function public.dut_is_group_member(gid uuid) returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from public.chat_group_members where group_id = gid and user_id = auth.uid())
$$;

alter table public.chat_groups enable row level security;
alter table public.chat_group_members enable row level security;
alter table public.group_messages enable row level security;

drop policy if exists grp_sel on public.chat_groups;
create policy grp_sel on public.chat_groups for select to authenticated using (public.dut_is_group_member(id));
drop policy if exists grpm_sel on public.chat_group_members;
create policy grpm_sel on public.chat_group_members for select to authenticated using (public.dut_is_group_member(group_id));
drop policy if exists gmsg_sel on public.group_messages;
create policy gmsg_sel on public.group_messages for select to authenticated using (public.dut_is_group_member(group_id));
drop policy if exists gmsg_ins on public.group_messages;
create policy gmsg_ins on public.group_messages for insert to authenticated with check (sender_id = auth.uid() and public.dut_is_group_member(group_id));

create or replace function public.create_group(p_name text, p_members uuid[]) returns uuid
language plpgsql security definer set search_path = public as $$
declare gid uuid; m uuid;
begin
  if auth.uid() is null then raise exception 'not logged in'; end if;
  insert into chat_groups (name, created_by) values (left(trim(p_name), 60), auth.uid()) returning id into gid;
  insert into chat_group_members (group_id, user_id, role) values (gid, auth.uid(), 'admin');
  foreach m in array coalesce(p_members, '{}') loop
    if m <> auth.uid() and exists (select 1 from friendships f where f.status = 'accepted'
         and ((f.requester_id = auth.uid() and f.addressee_id = m) or (f.addressee_id = auth.uid() and f.requester_id = m))) then
      insert into chat_group_members (group_id, user_id) values (gid, m) on conflict do nothing;
    end if;
  end loop;
  return gid;
end $$;

create or replace function public.group_add_members(p_group uuid, p_members uuid[]) returns void
language plpgsql security definer set search_path = public as $$
declare m uuid;
begin
  if not exists (select 1 from chat_group_members where group_id = p_group and user_id = auth.uid() and role = 'admin') then
    raise exception 'only admin can add members'; end if;
  foreach m in array coalesce(p_members, '{}') loop
    if exists (select 1 from friendships f where f.status = 'accepted'
         and ((f.requester_id = auth.uid() and f.addressee_id = m) or (f.addressee_id = auth.uid() and f.requester_id = m))) then
      insert into chat_group_members (group_id, user_id) values (p_group, m) on conflict do nothing;
    end if;
  end loop;
end $$;

create or replace function public.group_leave(p_group uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from chat_group_members where group_id = p_group and user_id = auth.uid();
  if not exists (select 1 from chat_group_members where group_id = p_group) then
    delete from chat_groups where id = p_group;
  elsif not exists (select 1 from chat_group_members where group_id = p_group and role = 'admin') then
    update chat_group_members set role = 'admin'
     where group_id = p_group and user_id = (select user_id from chat_group_members where group_id = p_group order by joined_at limit 1);
  end if;
end $$;

create or replace function public.group_members(p_group uuid)
returns table (user_id uuid, username text, display_name text, role text)
language sql security definer stable set search_path = public as $$
  select m.user_id, p.username, p.display_name, m.role
  from chat_group_members m join profiles p on p.id = m.user_id
  where m.group_id = p_group and public.dut_is_group_member(p_group)
  order by m.joined_at
$$;

create or replace function public.list_groups()
returns table (id uuid, name text, created_by uuid, member_count bigint, last_body text, last_at timestamptz, last_sender text)
language sql security definer stable set search_path = public as $$
  select g.id, g.name, g.created_by,
    (select count(*) from chat_group_members x where x.group_id = g.id),
    lm.body, coalesce(lm.created_at, g.created_at),
    coalesce(p.display_name, p.username)
  from chat_groups g
  join chat_group_members me on me.group_id = g.id and me.user_id = auth.uid()
  left join lateral (select body, created_at, sender_id from group_messages where group_id = g.id order by id desc limit 1) lm on true
  left join profiles p on p.id = lm.sender_id
  order by coalesce(lm.created_at, g.created_at) desc
$$;

grant execute on function public.create_group(text, uuid[]) to authenticated;
grant execute on function public.group_add_members(uuid, uuid[]) to authenticated;
grant execute on function public.group_leave(uuid) to authenticated;
grant execute on function public.group_members(uuid) to authenticated;
grant execute on function public.list_groups() to authenticated;

do $$ begin
  alter publication supabase_realtime add table public.group_messages;
exception when duplicate_object then null; when undefined_object then null; end $$;
