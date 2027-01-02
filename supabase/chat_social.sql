-- Daily Use Tool — Social chat features (run once in Supabase SQL Editor; safe to re-run)

-- 1) Block / Report
create table if not exists public.chat_blocks (
  blocker uuid not null references auth.users(id) on delete cascade,
  blocked uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker, blocked)
);
alter table public.chat_blocks enable row level security;
drop policy if exists blk_sel on public.chat_blocks;
drop policy if exists blk_ins on public.chat_blocks;
drop policy if exists blk_del on public.chat_blocks;
create policy blk_sel on public.chat_blocks for select to authenticated using (blocker = auth.uid());
create policy blk_ins on public.chat_blocks for insert to authenticated with check (blocker = auth.uid());
create policy blk_del on public.chat_blocks for delete to authenticated using (blocker = auth.uid());

create table if not exists public.chat_reports (
  id bigserial primary key,
  reporter uuid not null references auth.users(id) on delete cascade,
  reported uuid not null references auth.users(id) on delete cascade,
  reason text,
  created_at timestamptz not null default now()
);
alter table public.chat_reports enable row level security;
drop policy if exists rep_ins on public.chat_reports;
create policy rep_ins on public.chat_reports for insert to authenticated with check (reporter = auth.uid());

-- block enforcement on 1:1 messages
create or replace function public.dut_block_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from chat_blocks b
             where (b.blocker = new.sender_id and b.blocked = new.receiver_id)
                or (b.blocker = new.receiver_id and b.blocked = new.sender_id)) then
    raise exception 'Message not sent: blocked';
  end if;
  return new;
end $$;
drop trigger if exists dut_block_guard on public.messages;
create trigger dut_block_guard before insert on public.messages
  for each row execute function public.dut_block_guard();

-- 2) Disappearing messages + purge
alter table public.messages add column if not exists expires_at timestamptz;
create or replace function public.purge_expired() returns void
language sql security definer set search_path = public as $$
  delete from messages where expires_at is not null and expires_at < now()
    and (sender_id = auth.uid() or receiver_id = auth.uid());
$$;

-- 3) Last seen
alter table public.profiles add column if not exists last_seen timestamptz;
create or replace function public.touch_seen() returns void
language sql security definer set search_path = public as $$
  update profiles set last_seen = now() where id = auth.uid();
$$;
create or replace function public.friend_last_seen()
returns table (user_id uuid, last_seen timestamptz)
language sql security definer stable set search_path = public as $$
  select p.id, p.last_seen from profiles p
  where p.id <> auth.uid() and exists (select 1 from friendships f where f.status = 'accepted'
    and ((f.requester_id = auth.uid() and f.addressee_id = p.id) or (f.addressee_id = auth.uid() and f.requester_id = p.id)))
$$;

-- 4) Group admin tools
alter table public.chat_groups add column if not exists description text;
create or replace function public.dut_is_group_admin(gid uuid) returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from chat_group_members where group_id = gid and user_id = auth.uid() and role = 'admin')
$$;
create or replace function public.group_remove_member(p_group uuid, p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.dut_is_group_admin(p_group) then raise exception 'admin only'; end if;
  if p_user = auth.uid() then raise exception 'use leave'; end if;
  delete from chat_group_members where group_id = p_group and user_id = p_user;
end $$;
create or replace function public.group_set_admin(p_group uuid, p_user uuid, p_admin boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.dut_is_group_admin(p_group) then raise exception 'admin only'; end if;
  update chat_group_members set role = case when p_admin then 'admin' else 'member' end
   where group_id = p_group and user_id = p_user;
end $$;
create or replace function public.group_update(p_group uuid, p_name text, p_desc text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.dut_is_group_admin(p_group) then raise exception 'admin only'; end if;
  update chat_groups set name = left(trim(p_name), 60), description = left(coalesce(p_desc, ''), 300) where id = p_group;
end $$;
create or replace function public.group_info(p_group uuid)
returns table (description text) language sql security definer stable set search_path = public as $$
  select g.description from chat_groups g where g.id = p_group and public.dut_is_group_member(p_group)
$$;

-- 5) Status (24h text stories)
create table if not exists public.status_posts (
  id bigserial primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 500),
  bg text not null default '#0f766e',
  created_at timestamptz not null default now()
);
alter table public.status_posts enable row level security;
drop policy if exists sp_sel on public.status_posts;
drop policy if exists sp_ins on public.status_posts;
drop policy if exists sp_del on public.status_posts;
create policy sp_sel on public.status_posts for select to authenticated using (
  created_at > now() - interval '24 hours' and (
    user_id = auth.uid() or exists (select 1 from friendships f where f.status = 'accepted'
      and ((f.requester_id = auth.uid() and f.addressee_id = status_posts.user_id)
        or (f.addressee_id = auth.uid() and f.requester_id = status_posts.user_id)))));
create policy sp_ins on public.status_posts for insert to authenticated with check (user_id = auth.uid());
create policy sp_del on public.status_posts for delete to authenticated using (user_id = auth.uid());

grant execute on function public.purge_expired() to authenticated;
grant execute on function public.touch_seen() to authenticated;
grant execute on function public.friend_last_seen() to authenticated;
grant execute on function public.group_remove_member(uuid, uuid) to authenticated;
grant execute on function public.group_set_admin(uuid, uuid, boolean) to authenticated;
grant execute on function public.group_update(uuid, text, text) to authenticated;
grant execute on function public.group_info(uuid) to authenticated;
