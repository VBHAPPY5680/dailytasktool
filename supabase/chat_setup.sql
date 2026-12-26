-- ============================================================
-- Daily Use Tool — Chat setup v2 (usernames, friends, messages,
-- replies, edits, reactions, photos, files, voice notes)
-- Run ONCE in Supabase Dashboard → SQL Editor → New Query.
-- Safe to run again (also upgrades an older chat setup).
-- ============================================================

-- 1) Usernames on profiles (searchable, unique, case-insensitive)
alter table public.profiles add column if not exists username text;
alter table public.profiles add column if not exists display_name text;
create unique index if not exists profiles_username_key on public.profiles (lower(username));

create or replace function public.set_username(p_username text, p_display text default null)
returns text language plpgsql security definer set search_path = public as $$
declare u text := lower(trim(p_username));
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if u !~ '^[a-z0-9_]{3,20}$' then raise exception 'Username must be 3-20 letters, numbers or _'; end if;
  if exists (select 1 from public.profiles where lower(username) = u and id <> auth.uid()) then
    raise exception 'That username is already taken';
  end if;
  insert into public.profiles (id, email, username, display_name)
  values (auth.uid(), (select email from auth.users where id = auth.uid()), u, nullif(trim(p_display), ''))
  on conflict (id) do update set username = excluded.username, display_name = excluded.display_name;
  return u;
end $$;

-- 2) Search people by username prefix (never exposes email)
create or replace function public.search_users(q text)
returns table (id uuid, username text, display_name text)
language sql security definer set search_path = public stable as $$
  select p.id, p.username, p.display_name
  from public.profiles p
  where auth.uid() is not null
    and p.username is not null
    and p.id <> auth.uid()
    and length(trim(q)) >= 2
    and left(lower(p.username), length(trim(q))) = lower(trim(q))
  order by p.username
  limit 10;
$$;

-- 3) Friendships (request -> accept)
create table if not exists public.friendships (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references auth.users on delete cascade,
  addressee_id uuid not null references auth.users on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted')),
  created_at timestamptz default now(),
  check (requester_id <> addressee_id)
);
create unique index if not exists friendships_pair on public.friendships (least(requester_id, addressee_id), greatest(requester_id, addressee_id));
alter table public.friendships enable row level security;

drop policy if exists "friendships select" on public.friendships;
create policy "friendships select" on public.friendships for select
  using (auth.uid() in (requester_id, addressee_id));
drop policy if exists "friendships insert" on public.friendships;
create policy "friendships insert" on public.friendships for insert
  with check (requester_id = auth.uid() and status = 'pending');
drop policy if exists "friendships accept" on public.friendships;
create policy "friendships accept" on public.friendships for update
  using (addressee_id = auth.uid()) with check (addressee_id = auth.uid() and status = 'accepted');
drop policy if exists "friendships delete" on public.friendships;
create policy "friendships delete" on public.friendships for delete
  using (auth.uid() in (requester_id, addressee_id));
revoke update on public.friendships from authenticated;
grant update (status) on public.friendships to authenticated;

create or replace function public.my_friendships()
returns table (friendship_id uuid, user_id uuid, username text, display_name text, status text, i_requested boolean, created_at timestamptz)
language sql security definer set search_path = public stable as $$
  select f.id, p.id, p.username, p.display_name, f.status, (f.requester_id = auth.uid()), f.created_at
  from public.friendships f
  join public.profiles p on p.id = case when f.requester_id = auth.uid() then f.addressee_id else f.requester_id end
  where auth.uid() in (f.requester_id, f.addressee_id);
$$;

-- 4) Messages (only between accepted friends)
create table if not exists public.messages (
  id bigint generated always as identity primary key,
  sender_id uuid not null references auth.users on delete cascade,
  receiver_id uuid not null references auth.users on delete cascade,
  body text not null default '',
  created_at timestamptz default now(),
  read_at timestamptz
);
alter table public.messages add column if not exists delivered_at timestamptz;
alter table public.messages add column if not exists edited_at timestamptz;
alter table public.messages add column if not exists reply_to bigint references public.messages(id) on delete set null;
alter table public.messages add column if not exists attachment_path text;
alter table public.messages add column if not exists attachment_type text;
alter table public.messages add column if not exists attachment_name text;
alter table public.messages add column if not exists attachment_size integer;

alter table public.messages drop constraint if exists messages_body_check;
alter table public.messages drop constraint if exists messages_content_check;
alter table public.messages add constraint messages_content_check
  check (char_length(body) <= 4000 and (char_length(body) >= 1 or attachment_path is not null));

create index if not exists messages_pair_idx on public.messages (sender_id, receiver_id, created_at desc);
create index if not exists messages_recv_idx on public.messages (receiver_id, read_at);
alter table public.messages enable row level security;

drop policy if exists "messages select" on public.messages;
create policy "messages select" on public.messages for select
  using (auth.uid() in (sender_id, receiver_id));

drop policy if exists "messages insert" on public.messages;
create policy "messages insert" on public.messages for insert
  with check (
    sender_id = auth.uid()
    and (attachment_path is null or attachment_path like (auth.uid()::text || '/%'))
    and exists (
      select 1 from public.friendships f
      where f.status = 'accepted'
        and ((f.requester_id = auth.uid() and f.addressee_id = receiver_id)
          or (f.addressee_id = auth.uid() and f.requester_id = receiver_id)))
  );

drop policy if exists "messages mark read" on public.messages;
drop policy if exists "messages update parties" on public.messages;
create policy "messages update parties" on public.messages for update
  using (auth.uid() in (sender_id, receiver_id)) with check (auth.uid() in (sender_id, receiver_id));

drop policy if exists "messages delete own" on public.messages;
create policy "messages delete own" on public.messages for delete
  using (sender_id = auth.uid());

revoke update on public.messages from authenticated;
grant update (read_at, delivered_at, body, edited_at) on public.messages to authenticated;

-- Who may change what: sender edits text, receiver marks delivered/read
create or replace function public.messages_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.sender_id <> old.sender_id or new.receiver_id <> old.receiver_id
     or new.created_at is distinct from old.created_at
     or new.reply_to is distinct from old.reply_to
     or new.attachment_path is distinct from old.attachment_path then
    raise exception 'This part of a message cannot be changed';
  end if;
  if auth.uid() = old.sender_id then
    if new.read_at is distinct from old.read_at or new.delivered_at is distinct from old.delivered_at then
      raise exception 'Only the receiver can mark a message delivered or read';
    end if;
    if new.body is distinct from old.body then new.edited_at := now(); end if;
  elsif auth.uid() = old.receiver_id then
    if new.body is distinct from old.body or new.edited_at is distinct from old.edited_at then
      raise exception 'Only the sender can edit a message';
    end if;
  end if;
  return new;
end $$;
drop trigger if exists messages_guard_trg on public.messages;
create trigger messages_guard_trg before update on public.messages
  for each row execute function public.messages_guard();

-- 5) Reactions
create table if not exists public.message_reactions (
  message_id bigint not null references public.messages(id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  emoji text not null check (char_length(emoji) <= 8),
  created_at timestamptz default now(),
  primary key (message_id, user_id)
);
alter table public.message_reactions enable row level security;
drop policy if exists "reactions select" on public.message_reactions;
create policy "reactions select" on public.message_reactions for select
  using (exists (select 1 from public.messages m where m.id = message_id and auth.uid() in (m.sender_id, m.receiver_id)));
drop policy if exists "reactions insert" on public.message_reactions;
create policy "reactions insert" on public.message_reactions for insert
  with check (user_id = auth.uid() and exists (select 1 from public.messages m where m.id = message_id and auth.uid() in (m.sender_id, m.receiver_id)));
drop policy if exists "reactions update" on public.message_reactions;
create policy "reactions update" on public.message_reactions for update
  using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists "reactions delete" on public.message_reactions;
create policy "reactions delete" on public.message_reactions for delete
  using (user_id = auth.uid());

-- 6) Photos, files and voice notes (private storage, 5 MB limit)
insert into storage.buckets (id, name, public, file_size_limit)
values ('chat-files', 'chat-files', false, 5242880)
on conflict (id) do update set file_size_limit = 5242880, public = false;

drop policy if exists "chat upload own" on storage.objects;
create policy "chat upload own" on storage.objects for insert to authenticated
  with check (bucket_id = 'chat-files' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "chat read parties" on storage.objects;
create policy "chat read parties" on storage.objects for select to authenticated
  using (bucket_id = 'chat-files' and (
    (storage.foldername(name))[1] = auth.uid()::text
    or exists (select 1 from public.messages m where m.attachment_path = name and m.receiver_id = auth.uid())));
drop policy if exists "chat delete own" on storage.objects;
create policy "chat delete own" on storage.objects for delete to authenticated
  using (bucket_id = 'chat-files' and (storage.foldername(name))[1] = auth.uid()::text);

-- 7) Version marker so the app knows setup is complete
create or replace function public.chat_version() returns integer
language sql immutable as $$ select 2 $$;

-- 8) Lock helper functions to signed-in users only
revoke all on function public.set_username(text, text) from public, anon;
revoke all on function public.search_users(text) from public, anon;
revoke all on function public.my_friendships() from public, anon;
revoke all on function public.chat_version() from public, anon;
grant execute on function public.set_username(text, text) to authenticated;
grant execute on function public.search_users(text) to authenticated;
grant execute on function public.my_friendships() to authenticated;
grant execute on function public.chat_version() to authenticated;

-- 9) Realtime (instant delivery, ticks, reactions, new requests)
do $$ begin alter publication supabase_realtime add table public.messages;
exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.friendships;
exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.message_reactions;
exception when duplicate_object then null; end $$;

-- ============================================================
-- PART 2 — Chat upgrade: reply, edit, reactions, photos, voice
-- notes, files, delivered ticks. Safe to run again.
-- ============================================================

alter table public.messages add column if not exists reply_to bigint references public.messages(id) on delete set null;
alter table public.messages add column if not exists edited_at timestamptz;
alter table public.messages add column if not exists delivered_at timestamptz;
alter table public.messages add column if not exists media_path text;
alter table public.messages add column if not exists media_type text;
alter table public.messages add column if not exists media_name text;
alter table public.messages add column if not exists media_secs int;

-- a message can now be text, media, or both
alter table public.messages drop constraint if exists messages_body_check;
alter table public.messages drop constraint if exists messages_body_len;
alter table public.messages drop constraint if exists messages_has_content;
alter table public.messages alter column body drop not null;
alter table public.messages add constraint messages_body_len check (body is null or char_length(body) <= 4000);
alter table public.messages add constraint messages_has_content check (body is not null or media_path is not null);

-- who may change what: receiver -> read/delivered only, sender -> body only
drop policy if exists "messages edit own" on public.messages;
create policy "messages edit own" on public.messages for update
  using (sender_id = auth.uid()) with check (sender_id = auth.uid());
revoke update on public.messages from authenticated;
grant update (read_at, delivered_at, body, edited_at) on public.messages to authenticated;

create or replace function public.messages_guard() returns trigger language plpgsql as $$
begin
  if auth.uid() is not null then
    if auth.uid() = old.sender_id then
      if new.read_at is distinct from old.read_at or new.delivered_at is distinct from old.delivered_at then
        raise exception 'not allowed';
      end if;
      if new.body is distinct from old.body then new.edited_at := now(); end if;
    else
      if new.body is distinct from old.body or new.edited_at is distinct from old.edited_at then
        raise exception 'not allowed';
      end if;
    end if;
  end if;
  return new;
end $$;
drop trigger if exists messages_guard_trg on public.messages;
create trigger messages_guard_trg before update on public.messages
  for each row execute function public.messages_guard();

-- reactions
create table if not exists public.message_reactions (
  message_id bigint not null references public.messages(id) on delete cascade,
  user_id uuid not null references auth.users on delete cascade,
  emoji text not null check (char_length(emoji) between 1 and 8),
  primary key (message_id, user_id)
);
alter table public.message_reactions enable row level security;
alter table public.message_reactions replica identity full;
drop policy if exists "reactions select" on public.message_reactions;
create policy "reactions select" on public.message_reactions for select using (
  exists (select 1 from public.messages m where m.id = message_id and auth.uid() in (m.sender_id, m.receiver_id)));
drop policy if exists "reactions insert" on public.message_reactions;
create policy "reactions insert" on public.message_reactions for insert with check (
  user_id = auth.uid() and exists (select 1 from public.messages m where m.id = message_id and auth.uid() in (m.sender_id, m.receiver_id)));
drop policy if exists "reactions update" on public.message_reactions;
create policy "reactions update" on public.message_reactions for update
  using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists "reactions delete" on public.message_reactions;
create policy "reactions delete" on public.message_reactions for delete using (user_id = auth.uid());
do $$ begin
  alter publication supabase_realtime add table public.message_reactions;
exception when duplicate_object then null; end $$;

-- private storage for photos, voice notes and files (10 MB each)
insert into storage.buckets (id, name, public, file_size_limit)
values ('chat-media', 'chat-media', false, 10485760)
on conflict (id) do nothing;
drop policy if exists "chat media upload" on storage.objects;
create policy "chat media upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'chat-media' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "chat media read" on storage.objects;
create policy "chat media read" on storage.objects for select to authenticated
  using (bucket_id = 'chat-media' and (
    (storage.foldername(name))[1] = auth.uid()::text
    or exists (select 1 from public.messages m where m.media_path = name and m.receiver_id = auth.uid())));
drop policy if exists "chat media delete" on storage.objects;
create policy "chat media delete" on storage.objects for delete to authenticated
  using (bucket_id = 'chat-media' and (storage.foldername(name))[1] = auth.uid()::text);
