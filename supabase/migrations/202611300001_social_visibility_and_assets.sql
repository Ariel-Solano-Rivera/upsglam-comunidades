begin;

create function public.can_view_community(target_community uuid, target_user uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.communities c
    where c.id = target_community
      and (
        c.visibility = 'public'
        or public.is_active_member(c.id, target_user)
      )
  );
$$;

revoke all on function public.can_view_community(uuid, uuid) from public;
grant execute on function public.can_view_community(uuid, uuid) to authenticated, service_role;
revoke all on function public.is_active_member(uuid, uuid) from public;
revoke all on function public.can_moderate(uuid, uuid) from public;
grant execute on function public.is_active_member(uuid, uuid) to authenticated, service_role;
grant execute on function public.can_moderate(uuid, uuid) to authenticated, service_role;

create view public.community_directory with (security_invoker = true) as
select
  c.id,
  c.slug,
  c.name,
  c.description,
  c.category,
  c.visibility,
  c.owner_id,
  c.cover_path,
  c.avatar_path,
  c.created_at,
  c.updated_at,
  count(distinct cm.user_id) filter (where cm.status = 'active')::integer as members_count,
  count(distinct p.id)::integer as posts_count
from public.communities c
left join public.community_members cm on cm.community_id = c.id
left join public.posts p on p.community_id = c.id
group by c.id;

grant select on public.community_directory to authenticated, service_role;

create or replace view public.post_feed with (security_invoker = true) as
select
  p.id,
  p.author_id,
  p.community_id,
  p.processing_request_id,
  p.caption,
  p.published_at,
  p.updated_at,
  pr.result_path,
  pr.filter_code,
  pf.username as author_username,
  pf.display_name as author_display_name,
  pf.avatar_path as author_avatar_path,
  c.slug as community_slug,
  c.name as community_name,
  count(distinct l.user_id)::integer as likes_count,
  count(distinct cm.id)::integer as comments_count,
  c.visibility as community_visibility
from public.posts p
join public.processing_requests pr on pr.id = p.processing_request_id
join public.profiles pf on pf.id = p.author_id
join public.communities c on c.id = p.community_id
left join public.likes l on l.post_id = p.id
left join public.comments cm on cm.post_id = p.id
group by p.id, pr.id, pf.id, c.id;

grant select on public.post_feed to authenticated, service_role;

grant select on public.profiles, public.communities, public.community_members,
  public.filters, public.processing_requests, public.gpu_metrics, public.posts,
  public.comments, public.likes to authenticated;
grant update on public.profiles, public.communities, public.posts, public.comments
  to authenticated;
grant insert on public.community_members, public.posts, public.comments, public.likes
  to authenticated;
grant delete on public.community_members, public.posts, public.comments, public.likes
  to authenticated;
grant all on public.profiles, public.communities, public.community_members,
  public.filters, public.processing_requests, public.gpu_metrics, public.posts,
  public.comments, public.likes to service_role;

drop policy if exists posts_read on public.posts;
create policy posts_read on public.posts for select to authenticated using (
  public.can_view_community(community_id, auth.uid())
);

drop policy if exists comments_read on public.comments;
create policy comments_read on public.comments for select to authenticated using (
  exists (
    select 1 from public.posts p
    where p.id = post_id and public.can_view_community(p.community_id, auth.uid())
  )
);

drop policy if exists comments_insert_own on public.comments;
create policy comments_insert_own on public.comments for insert to authenticated with check (
  author_id = auth.uid()
  and exists (
    select 1 from public.posts p
    where p.id = post_id and public.can_view_community(p.community_id, auth.uid())
  )
);

drop policy if exists likes_read on public.likes;
create policy likes_read on public.likes for select to authenticated using (
  exists (
    select 1 from public.posts p
    where p.id = post_id and public.can_view_community(p.community_id, auth.uid())
  )
);

drop policy if exists likes_insert_own on public.likes;
create policy likes_insert_own on public.likes for insert to authenticated with check (
  user_id = auth.uid()
  and exists (
    select 1 from public.posts p
    where p.id = post_id and public.can_view_community(p.community_id, auth.uid())
  )
);

drop policy if exists storage_results_published_read on storage.objects;
create policy storage_results_published_read on storage.objects for select to authenticated using (
  bucket_id = 'results'
  and exists (
    select 1
    from public.processing_requests r
    join public.posts p on p.processing_request_id = r.id
    where r.result_path = name
      and public.can_view_community(p.community_id, auth.uid())
  )
);

insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values (
  'community-assets',
  'community-assets',
  false,
  10485760,
  array['image/jpeg','image/png','image/webp']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

create policy storage_community_assets_read on storage.objects
for select to authenticated using (
  bucket_id = 'community-assets'
  and case
    when (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
      then public.can_view_community((storage.foldername(name))[1]::uuid, auth.uid())
    else false
  end
);

create policy storage_community_assets_insert on storage.objects
for insert to authenticated with check (
  bucket_id = 'community-assets'
  and case
    when (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
      then public.can_moderate((storage.foldername(name))[1]::uuid, auth.uid())
    else false
  end
);

create policy storage_community_assets_update on storage.objects
for update to authenticated using (
  bucket_id = 'community-assets'
  and case
    when (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
      then public.can_moderate((storage.foldername(name))[1]::uuid, auth.uid())
    else false
  end
) with check (
  bucket_id = 'community-assets'
  and case
    when (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
      then public.can_moderate((storage.foldername(name))[1]::uuid, auth.uid())
    else false
  end
);

create policy storage_community_assets_delete on storage.objects
for delete to authenticated using (
  bucket_id = 'community-assets'
  and case
    when (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
      then public.can_moderate((storage.foldername(name))[1]::uuid, auth.uid())
    else false
  end
);

commit;
