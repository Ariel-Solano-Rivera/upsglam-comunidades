-- Séptimo filtro (adicional a los seis exigidos): mascota Valdok sobre los rostros.
-- Necesario porque processing_requests.filter_code referencia public.filters(code).
insert into public.filters(code, name, kind, description, parameter_schema) values
  ('valdok', 'Valdok', 'composition', 'Cabeza de Valdok compuesta sobre cada rostro detectado con YOLOv8-face.',
   '{"intensity":{"type":"number","minimum":0,"maximum":1,"default":1}}')
on conflict (code) do nothing;
