-- Los dos grupos por defecto. Ejecútelo después de registrar la primera cuenta en la app:
-- esa cuenta (el perfil más antiguo) queda como dueña. Para elegir otra, sustituya la
-- consulta por su UUID de auth.users. Repetirlo no duplica grupos.
do $$
declare
  seed_owner uuid := (select id from public.profiles order by created_at limit 1);
begin
  if seed_owner is null then
    raise notice 'Seed omitido: registre primero una cuenta en la app.';
    return;
  end if;

  insert into public.communities(slug, name, description, category, owner_id) values
    ('feups-computacion', 'FEUPS Computación', 'Proyectos, eventos y vida universitaria de Computación.', 'Tecnología', seed_owner),
    ('asu-futbol', 'ASU Fútbol', 'Partidos, entrenamientos y representación universitaria.', 'Deportes', seed_owner)
  on conflict (slug) do nothing;
end $$;
