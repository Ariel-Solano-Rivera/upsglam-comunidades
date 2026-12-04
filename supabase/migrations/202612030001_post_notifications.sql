-- Avisa a los miembros de un grupo cuando alguien publica una foto en él y agrega
-- las publicaciones a Realtime para que el feed muestre la foto nueva sin deslizar.
begin;

-- Nuevo tipo de aviso: `post`. La restricción original se creó en la columna, así
-- que PostgreSQL la llamó notifications_kind_check.
alter table public.notifications drop constraint if exists notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check
  check (kind in ('like', 'comment', 'follow', 'member_joined', 'member_added', 'post'));

-- Un aviso por miembro activo, excepto quien publica. Al borrar la publicación,
-- la FK `post_id ... on delete cascade` borra también sus avisos.
create or replace function public.notify_post() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.notifications(user_id, actor_id, kind, post_id, community_id)
  select m.user_id, new.author_id, 'post', new.id, new.community_id
  from public.community_members m
  where m.community_id = new.community_id
    and m.status = 'active'
    and m.user_id <> new.author_id;
  return new;
end;
$$;
revoke all on function public.notify_post() from public;

drop trigger if exists posts_notify on public.posts;
create trigger posts_notify after insert on public.posts
for each row execute function public.notify_post();

-- RLS (posts_read) limita los eventos a las publicaciones que cada persona puede ver.
do $$
begin
  alter publication supabase_realtime add table public.posts;
exception when duplicate_object then null;
end $$;

notify pgrst, 'reload schema';

commit;
