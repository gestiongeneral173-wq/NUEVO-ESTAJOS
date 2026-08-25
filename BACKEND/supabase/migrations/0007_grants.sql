-- Permisos. La auditoría trajo la tabla de grants truncada a 100 filas (todas
-- del esquema auth, alfabéticamente antes que public), así que esto NO viene
-- del dump: son los grants por defecto que Supabase aplica a cualquier
-- proyecto nuevo (RLS es quien de verdad restringe el acceso; esto solo abre
-- la puerta a nivel de tabla para que las políticas puedan evaluarse).
--
-- ponytail: para confirmarlo del todo contra el proyecto real, en el SQL
-- Editor de Supabase: select grantee, table_name, privilege_type from
-- information_schema.role_table_grants where table_schema = 'public' order
-- by table_name;

grant usage on schema public to anon, authenticated, service_role;

grant select, insert, update, delete on all tables in schema public
  to authenticated;
grant select, insert, update, delete on all tables in schema public
  to service_role;
grant usage, select on all sequences in schema public
  to authenticated, service_role;

grant execute on all functions in schema public to anon, authenticated, service_role;

alter default privileges in schema public
  grant select, insert, update, delete on tables to authenticated, service_role;
alter default privileges in schema public
  grant usage, select on sequences to authenticated, service_role;
alter default privileges in schema public
  grant execute on functions to anon, authenticated, service_role;
