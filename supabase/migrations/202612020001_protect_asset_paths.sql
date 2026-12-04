-- Las rutas de Storage (avatar_path, cover_path) solo las escribe WebFlux con service_role,
-- después de subir el archivo a la carpeta del propio recurso. Antes, el permiso UPDATE de
-- tabla permitía que un usuario apuntara su avatar_path al archivo de otra persona y luego
-- pidiera "quitar foto", lo que borraba la imagen ajena.
--
-- La app Flutter no escribe directamente en estas tablas: todas las modificaciones pasan por
-- WebFlux. Por eso se retira el UPDATE directo a los roles de cliente sin perder funciones.
-- Las políticas RLS de actualización se conservan, pero ya no tienen efecto para clientes.

revoke update on public.profiles from anon, authenticated;
revoke update on public.communities from anon, authenticated;

-- service_role conserva sus permisos (grant all en 202611300001).
