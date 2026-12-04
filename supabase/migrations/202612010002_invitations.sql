-- Invitaciones a grupos: una membresía `pending` espera la respuesta de la persona.
begin;

alter table public.community_members
  add column invited_by uuid references public.profiles(id) on delete set null;
create index community_members_invited_by_idx on public.community_members (invited_by);

-- Unirse pasa por WebFlux. Antes un cliente podía insertarse como miembro activo
-- de un grupo privado llamando directamente a la API de Supabase.
drop policy if exists members_join_self on public.community_members;
revoke insert on public.community_members from anon, authenticated;

-- La foto del grupo también se muestra en la lista de conversaciones.
create or replace view public.conversation_inbox with (security_invoker = true) as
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
  )::integer as unread_count,
  c.avatar_path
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

-- Avisa al instante de una invitación nueva; RLS limita lo que recibe cada persona.
do $$
begin
  alter publication supabase_realtime add table public.community_members;
exception when duplicate_object then null;
end $$;

notify pgrst, 'reload schema';

commit;
