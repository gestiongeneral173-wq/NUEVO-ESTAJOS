-- Restablecer la aplicacion despues del boton de panico.
--
-- Pega esto en el SQL Editor de Supabase (Dashboard → SQL Editor). Es la unica
-- via de vuelta: desde la aplicacion no se puede, porque la aplicacion es
-- justamente lo que se ha desconectado.
--
-- Antes de ejecutarlo conviene mirar quien lo activo y cuando:
--
--   select creado_at, user_id, detalle from auditoria
--   where accion = 'panico.activado' order by creado_at desc limit 5;
--
-- Y, si el motivo fue un acceso no autorizado, cambiar antes las contraseñas de
-- los administradores y rotar los PINes de los encargados.

-- `activar_panico()` se lo quito tambien a PUBLIC, que es de donde colgaba de
-- verdad el permiso. Se devuelve el USAGE del esquema (es el valor por defecto
-- de Postgres) pero NO el EXECUTE de las funciones: eso se concede solo a los
-- tres roles de abajo, que es mas estricto que el estado original y no cambia
-- nada para la aplicacion.
grant usage on schema public to public;
grant usage on schema public to anon, authenticated, service_role;

grant select, insert, update, delete on all tables in schema public
  to authenticated, service_role;
grant usage, select on all sequences in schema public
  to authenticated, service_role;
grant execute on all functions in schema public to anon, authenticated, service_role;

alter default privileges in schema public
  grant select, insert, update, delete on tables to authenticated, service_role;
alter default privileges in schema public
  grant usage, select on sequences to authenticated, service_role;
alter default privileges in schema public
  grant execute on functions to anon, authenticated, service_role;

-- El grant de arriba abre TODAS las funciones: hay que volver a cerrar las que
-- no deben estarlo. `verificar_pin` es solo para la Edge Function (0010), y las
-- dos del panico solo para un administrador con sesion (0014).
revoke execute on function verificar_pin(text, text) from anon, authenticated;
revoke execute on function activar_panico(text) from anon;
revoke execute on function cambiar_password_panico(text, text) from anon;

insert into auditoria (org_id, accion, entidad, detalle)
select id, 'panico.restablecido', 'sistema', jsonb_build_object('cuando', now())
from organizaciones;

notify pgrst, 'reload schema';

select 'Acceso restablecido. Recarga la aplicacion.' as resultado;
