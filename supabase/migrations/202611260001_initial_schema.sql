begin;

create extension if not exists pgcrypto with schema extensions;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text not null unique check (username ~ '^[a-z0-9._]{3,30}$'),
  display_name text not null check (char_length(display_name) between 2 and 80),
  bio text not null default '' check (char_length(bio) <= 300),
  avatar_path text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.communities (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug ~ '^[a-z0-9-]{3,60}$'),
  name text not null check (char_length(name) between 3 and 100),
  description text not null default '' check (char_length(description) <= 1000),
  category text not null check (char_length(category) between 2 and 60),
  visibility text not null default 'public' check (visibility in ('public', 'private')),
  owner_id uuid not null references public.profiles(id) on delete restrict,
  cover_path text,
  avatar_path text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.community_members (
  community_id uuid not null references public.communities(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'member' check (role in ('owner', 'admin', 'member')),
  status text not null default 'active' check (status in ('pending', 'active', 'blocked')),
  joined_at timestamptz not null default now(),
  primary key (community_id, user_id)
);

create table public.filters (
  code text primary key check (code ~ '^[a-z0-9_]{3,40}$'),
  name text not null,
  kind text not null check (kind in ('convolution', 'transformation', 'composition')),
  description text not null,
  parameter_schema jsonb not null default '{}'::jsonb,
  version integer not null default 1 check (version > 0),
  enabled boolean not null default true,
  unique (code, version)
);

create table public.processing_requests (
  id uuid primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  filter_code text not null references public.filters(code),
  original_path text not null,
  result_path text,
  parameters jsonb not null default '{}'::jsonb,
  status text not null check (status in ('accepted', 'queued', 'processing', 'succeeded', 'failed', 'rejected')),
  error_code text,
  error_message text,
  created_at timestamptz not null default now(),
  started_at timestamptz,
  completed_at timestamptz,
  updated_at timestamptz not null default now(),
  check (status <> 'succeeded' or (result_path is not null and completed_at is not null)),
  check (status not in ('failed', 'rejected') or error_code is not null)
);

create table public.gpu_metrics (
  request_id uuid primary key references public.processing_requests(id) on delete cascade,
  filter_code text not null references public.filters(code),
  width integer not null check (width > 0),
  height integer not null check (height > 0),
  block_x integer not null check (block_x > 0),
  block_y integer not null check (block_y > 0),
  block_z integer not null default 1 check (block_z > 0),
  grid_x integer not null check (grid_x > 0),
  grid_y integer not null check (grid_y > 0),
  grid_z integer not null default 1 check (grid_z > 0),
  threads_launched bigint not null check (threads_launched > 0),
  gpu_time_ms double precision not null check (gpu_time_ms >= 0),
  created_at timestamptz not null default now(),
  check (threads_launched = block_x::bigint * block_y * block_z * grid_x * grid_y * grid_z)
);

create table public.posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id) on delete cascade,
  community_id uuid not null references public.communities(id) on delete cascade,
  processing_request_id uuid not null unique references public.processing_requests(id) on delete restrict,
  caption text not null default '' check (char_length(caption) <= 1000),
  published_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.comments (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(trim(body)) between 1 and 1000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.likes (
  post_id uuid not null references public.posts(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);

create index posts_community_published_idx on public.posts (community_id, published_at desc);
create index posts_author_published_idx on public.posts (author_id, published_at desc);
create index comments_post_created_idx on public.comments (post_id, created_at);
create index processing_user_created_idx on public.processing_requests (user_id, created_at desc);
create index processing_status_created_idx on public.processing_requests (status, created_at);
create index community_members_user_status_idx on public.community_members (user_id, status);

create function public.set_updated_at() returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger profiles_updated_at before update on public.profiles for each row execute function public.set_updated_at();
create trigger communities_updated_at before update on public.communities for each row execute function public.set_updated_at();
create trigger processing_updated_at before update on public.processing_requests for each row execute function public.set_updated_at();
create trigger posts_updated_at before update on public.posts for each row execute function public.set_updated_at();
create trigger comments_updated_at before update on public.comments for each row execute function public.set_updated_at();

create function public.create_profile_for_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  base_username text;
begin
  base_username := lower(regexp_replace(coalesce(new.raw_user_meta_data ->> 'username', split_part(new.email, '@', 1)), '[^a-z0-9._]', '', 'g'));
  if char_length(base_username) < 3 then base_username := 'user'; end if;
  insert into public.profiles(id, username, display_name)
  values (
    new.id,
    left(base_username, 20) || '_' || right(replace(new.id::text, '-', ''), 6),
    left(coalesce(new.raw_user_meta_data ->> 'display_name', split_part(new.email, '@', 1), 'Usuario UPSGlam'), 80)
  );
  return new;
end;
$$;

create trigger on_auth_user_created after insert on auth.users
for each row execute function public.create_profile_for_new_user();

create function public.ensure_community_owner_membership() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.community_members(community_id, user_id, role, status)
  values (new.id, new.owner_id, 'owner', 'active')
  on conflict (community_id, user_id) do update set role = 'owner', status = 'active';
  return new;
end;
$$;

create trigger community_owner_membership after insert on public.communities
for each row execute function public.ensure_community_owner_membership();

create function public.validate_post_processing() returns trigger
language plpgsql set search_path = public as $$
begin
  if not exists (
    select 1 from public.processing_requests r
    where r.id = new.processing_request_id and r.user_id = new.author_id and r.status = 'succeeded'
  ) then
    raise exception 'processing request must be succeeded and owned by author' using errcode = '23514';
  end if;
  return new;
end;
$$;

create trigger posts_validate_processing before insert or update on public.posts
for each row execute function public.validate_post_processing();

create function public.is_active_member(target_community uuid, target_user uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.community_members
    where community_id = target_community and user_id = target_user and status = 'active'
  );
$$;

create function public.can_moderate(target_community uuid, target_user uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.community_members
    where community_id = target_community and user_id = target_user and status = 'active' and role in ('owner', 'admin')
  );
$$;

create view public.post_feed with (security_invoker = true) as
select
  p.id, p.author_id, p.community_id, p.processing_request_id, p.caption, p.published_at, p.updated_at,
  pr.result_path, pr.filter_code,
  pf.username as author_username, pf.display_name as author_display_name, pf.avatar_path as author_avatar_path,
  c.slug as community_slug, c.name as community_name,
  count(distinct l.user_id)::integer as likes_count,
  count(distinct cm.id)::integer as comments_count
from public.posts p
join public.processing_requests pr on pr.id = p.processing_request_id
join public.profiles pf on pf.id = p.author_id
join public.communities c on c.id = p.community_id
left join public.likes l on l.post_id = p.id
left join public.comments cm on cm.post_id = p.id
group by p.id, pr.id, pf.id, c.id;

insert into public.filters(code, name, kind, description, parameter_schema) values
  ('mean', 'Filtro de media', 'convolution', 'Promedio cuadrado con borde replicado.', '{"radius":{"type":"integer","enum":[1,2],"default":1}}'),
  ('sharpen', 'Nitidez', 'convolution', 'Realce cruzado de cuatro vecinos.', '{"intensity":{"type":"number","minimum":0,"maximum":2,"default":1}}'),
  ('laplacian', 'Laplaciano', 'convolution', 'Magnitud del Laplaciano de cuatro vecinos.', '{"intensity":{"type":"number","minimum":0,"maximum":2,"default":1}}'),
  ('thermal', 'Mapa térmico', 'transformation', 'Mapa térmico por luminancia.', '{"intensity":{"type":"number","minimum":0,"maximum":1,"default":1}}'),
  ('duotone', 'Duotono', 'transformation', 'Interpolación entre dos colores.', '{"intensity":{"type":"number","minimum":0,"maximum":1,"default":1},"lowColor":{"type":"string","default":"#001F54"},"highColor":{"type":"string","default":"#FFC629"}}'),
  ('ups_prism', 'UPS Prisma', 'composition', 'Composición institucional azul y amarilla.', '{"intensity":{"type":"number","minimum":0,"maximum":1,"default":0.75}}');

alter table public.profiles enable row level security;
alter table public.communities enable row level security;
alter table public.community_members enable row level security;
alter table public.filters enable row level security;
alter table public.processing_requests enable row level security;
alter table public.gpu_metrics enable row level security;
alter table public.posts enable row level security;
alter table public.comments enable row level security;
alter table public.likes enable row level security;

create policy profiles_read on public.profiles for select to authenticated using (true);
create policy profiles_update_own on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());
create policy communities_read on public.communities for select to authenticated using (visibility = 'public' or public.is_active_member(id, auth.uid()));
create policy communities_update_admin on public.communities for update to authenticated using (public.can_moderate(id, auth.uid())) with check (public.can_moderate(id, auth.uid()));
create policy members_read on public.community_members for select to authenticated using (user_id = auth.uid() or public.is_active_member(community_id, auth.uid()));
create policy members_join_self on public.community_members for insert to authenticated with check (user_id = auth.uid() and role = 'member' and status in ('active', 'pending'));
create policy members_leave_self on public.community_members for delete to authenticated using (user_id = auth.uid() and role = 'member');
create policy filters_read on public.filters for select to authenticated using (enabled);
create policy processing_read_own on public.processing_requests for select to authenticated using (user_id = auth.uid());
create policy metrics_read_own on public.gpu_metrics for select to authenticated using (
  exists (select 1 from public.processing_requests r where r.id = request_id and r.user_id = auth.uid())
);
create policy posts_read on public.posts for select to authenticated using (
  exists (select 1 from public.communities c where c.id = community_id and (c.visibility = 'public' or public.is_active_member(c.id, auth.uid())))
);
create policy posts_insert_own on public.posts for insert to authenticated with check (
  author_id = auth.uid() and public.is_active_member(community_id, auth.uid())
);
create policy posts_update_own on public.posts for update to authenticated using (author_id = auth.uid()) with check (author_id = auth.uid());
create policy posts_delete_own_or_admin on public.posts for delete to authenticated using (author_id = auth.uid() or public.can_moderate(community_id, auth.uid()));
create policy comments_read on public.comments for select to authenticated using (
  exists (select 1 from public.posts p where p.id = post_id)
);
create policy comments_insert_own on public.comments for insert to authenticated with check (author_id = auth.uid());
create policy comments_update_own on public.comments for update to authenticated using (author_id = auth.uid()) with check (author_id = auth.uid());
create policy comments_delete_own_or_admin on public.comments for delete to authenticated using (
  author_id = auth.uid() or exists (select 1 from public.posts p where p.id = post_id and public.can_moderate(p.community_id, auth.uid()))
);
create policy likes_read on public.likes for select to authenticated using (true);
create policy likes_insert_own on public.likes for insert to authenticated with check (user_id = auth.uid());
create policy likes_delete_own on public.likes for delete to authenticated using (user_id = auth.uid());

insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types) values
  ('originals', 'originals', false, 10485760, array['image/jpeg','image/png','image/webp']),
  ('results', 'results', false, 10485760, array['image/png']),
  ('avatars', 'avatars', false, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = excluded.public, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

create policy storage_originals_own_read on storage.objects for select to authenticated using (bucket_id = 'originals' and (storage.foldername(name))[1] = auth.uid()::text);
create policy storage_originals_own_insert on storage.objects for insert to authenticated with check (bucket_id = 'originals' and (storage.foldername(name))[1] = auth.uid()::text);
create policy storage_originals_own_delete on storage.objects for delete to authenticated using (bucket_id = 'originals' and (storage.foldername(name))[1] = auth.uid()::text);
create policy storage_results_own_read on storage.objects for select to authenticated using (bucket_id = 'results' and (storage.foldername(name))[1] = auth.uid()::text);
create policy storage_results_published_read on storage.objects for select to authenticated using (
  bucket_id = 'results' and exists (select 1 from public.processing_requests r join public.posts p on p.processing_request_id = r.id where r.result_path = name)
);
create policy storage_avatars_own_all on storage.objects for all to authenticated using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text) with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

grant select on public.post_feed to authenticated, service_role;

do $$
begin
  alter publication supabase_realtime add table public.likes;
exception when duplicate_object then null;
end $$;
do $$
begin
  alter publication supabase_realtime add table public.comments;
exception when duplicate_object then null;
end $$;

commit;
