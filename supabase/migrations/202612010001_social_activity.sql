-- Seguidores, notificaciones, conversaciones de grupo y perfil para cuentas invitadas.
begin;

-- ------------------------------------------------------------------ Seguidores
create table public.follows (
  follower_id uuid not null references public.profiles(id) on delete cascade,
  followed_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (follower_id, followed_id),
  check (follower_id <> followed_id)
);
create index follows_followed_idx on public.follows (followed_id);

create view public.profile_stats with (security_invoker = true) as
select
  p.id,
  (select count(*) from public.follows f where f.followed_id = p.id)::integer as followers_count,
  (select count(*) from public.follows f where f.follower_id = p.id)::integer as following_count
from public.profiles p;

-- -------------------------------------------------------------- Notificaciones
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  actor_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('like', 'comment', 'follow', 'member_joined', 'member_added')),
  post_id uuid references public.posts(id) on delete cascade,
  community_id uuid references public.communities(id) on delete cascade,
  read_at timestamptz,
  created_at timestamptz not null default now(),
  check (user_id <> actor_id)
);
create index notifications_user_created_idx on public.notifications (user_id, created_at desc);
-- Quitar y volver a dar like, o seguir de nuevo, no acumula avisos repetidos.
create unique index notifications_like_unique on public.notifications (user_id, actor_id, post_id) where kind = 'like';
create unique index notifications_follow_unique on public.notifications (user_id, actor_id) where kind = 'follow';

create function public.notify_like() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    delete from public.notifications where kind = 'like' and actor_id = old.user_id and post_id = old.post_id;
    return old;
  end if;
  insert into public.notifications(user_id, actor_id, kind, post_id, community_id)
  select p.author_id, new.user_id, 'like', p.id, p.community_id
  from public.posts p
  where p.id = new.post_id and p.author_id <> new.user_id
  on conflict do nothing;
  return new;
end;
$$;
create trigger likes_notify after insert or delete on public.likes
for each row execute function public.notify_like();

create function public.notify_comment() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.notifications(user_id, actor_id, kind, post_id, community_id)
  select p.author_id, new.author_id, 'comment', p.id, p.community_id
  from public.posts p
  where p.id = new.post_id and p.author_id <> new.author_id;
  return new;
end;
$$;
create trigger comments_notify after insert on public.comments
for each row execute function public.notify_comment();

create function public.notify_follow() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    delete from public.notifications where kind = 'follow' and actor_id = old.follower_id and user_id = old.followed_id;
    return old;
  end if;
  insert into public.notifications(user_id, actor_id, kind)
  values (new.followed_id, new.follower_id, 'follow')
  on conflict do nothing;
  return new;
end;
$$;
create trigger follows_notify after insert or delete on public.follows
for each row execute function public.notify_follow();

revoke all on function public.notify_like() from public;
revoke all on function public.notify_comment() from public;
revoke all on function public.notify_follow() from public;

-- --------------------------------------------------- Conversaciones de grupo
create table public.community_messages (
  id uuid primary key default gen_random_uuid(),
  community_id uuid not null references public.communities(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(trim(body)) between 1 and 1000),
  created_at timestamptz not null default now()
);
create index community_messages_community_created_idx on public.community_messages (community_id, created_at desc);

-- Cada miembro decide qué ya leyó y desde cuándo vació su copia de la conversación.
alter table public.community_members
  add column chat_read_at timestamptz not null default now(),
  add column chat_cleared_at timestamptz;

create view public.conversation_inbox with (security_invoker = true) as
select
  m.user_id,
  c.id as community_id,
  c.name,
  c.slug,
  latest.body as last_body,
  latest.created_at as last_at,
  author.display_name as last_author,
  (
    select count(*)
    from public.community_messages x
    where x.community_id = c.id
      and x.author_id <> m.user_id
      and x.created_at > m.chat_read_at
      and (m.chat_cleared_at is null or x.created_at > m.chat_cleared_at)
  )::integer as unread_count
from public.community_members m
join public.communities c on c.id = m.community_id
left join lateral (
  select x.body, x.created_at, x.author_id
  from public.community_messages x
  where x.community_id = c.id
    and (m.chat_cleared_at is null or x.created_at > m.chat_cleared_at)
  order by x.created_at desc
  limit 1
) latest on true
left join public.profiles author on author.id = latest.author_id
where m.status = 'active';

-- ------------------------------------------------------------ Permisos y RLS
alter table public.follows enable row level security;
alter table public.notifications enable row level security;
alter table public.community_messages enable row level security;

create policy follows_read on public.follows for select to authenticated using (true);
create policy notifications_read_own on public.notifications for select to authenticated using (user_id = auth.uid());
create policy messages_read_member on public.community_messages for select to authenticated using (
  public.is_active_member(community_id, auth.uid())
);

-- Las escrituras pasan por WebFlux; el cliente solo lee, para recibir Realtime.
revoke all on public.follows, public.notifications, public.community_messages,
  public.profile_stats, public.conversation_inbox from anon, authenticated;
grant select on public.follows, public.notifications, public.community_messages to authenticated;
grant all on public.follows, public.notifications, public.community_messages to service_role;
grant select on public.profile_stats, public.conversation_inbox to service_role;

do $$
begin
  alter publication supabase_realtime add table public.notifications;
exception when duplicate_object then null;
end $$;
do $$
begin
  alter publication supabase_realtime add table public.community_messages;
exception when duplicate_object then null;
end $$;

-- ------------------------------------- Cuentas invitadas (sin correo ni nombre)
create or replace function public.create_profile_for_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  email_name text := nullif(split_part(coalesce(new.email, ''), '@', 1), '');
  base_username text;
  visible_name text;
begin
  base_username := lower(regexp_replace(
    coalesce(nullif(new.raw_user_meta_data ->> 'username', ''), email_name, 'invitado'),
    '[^a-zA-Z0-9._]', '', 'g'));
  if char_length(base_username) < 3 then base_username := 'user'; end if;
  visible_name := coalesce(nullif(trim(new.raw_user_meta_data ->> 'display_name'), ''), email_name, 'Invitado');
  if char_length(visible_name) < 2 then visible_name := 'Usuario UPSGlam'; end if;
  insert into public.profiles(id, username, display_name)
  values (
    new.id,
    left(base_username, 20) || '_' || right(replace(new.id::text, '-', ''), 6),
    left(visible_name, 80)
  );
  return new;
end;
$$;

notify pgrst, 'reload schema';

commit;
