-- El agujero más gordo de los que salieron, y es de una línea de permisos.
--
-- `0007_grants.sql` hace `grant execute on all functions in schema public to
-- anon, authenticated, service_role`. Entre esas funciones está
-- `verificar_pin()`, que es justo la que NO debería poder llamar un
-- navegador: todo el diseño del login de Campo se apoya en que el PIN sólo
-- lo comprueba la Edge Function `campo-login` con la clave de servicio
-- (FRONTEND/src/auth/AuthProvider.jsx ni siquiera la conoce).
--
-- Con la clave anon —que es pública, va en el bundle del front— cualquiera
-- podía saltarse la Edge Function y llamar a la RPC directamente:
--
--   POST /rest/v1/rpc/verificar_pin  {"p_pin":"0001","p_huella":"lo-que-sea"}
--
-- Y como la huella la manda quien llama, el freno de 5 intentos por huella
-- no frenaba nada: cambiando la huella en cada intento se recorren los 9 000
-- PINes posibles sin tropezar una sola vez con el límite. Comprobado contra
-- el stack local: 8 llamadas seguidas, 8 respuestas HTTP 200, 8 huellas
-- distintas en `intentos_pin`.
--
-- La función se queda sólo para service_role, que es quien la llama de
-- verdad. `create or replace` conserva estos permisos; si alguna vez se
-- hace `drop` + `create` de esta función, hay que repetir el revoke.

revoke execute on function verificar_pin(text, text) from anon, authenticated, public;
grant  execute on function verificar_pin(text, text) to service_role;

-- Mismo motivo, menos grave: `crear_organizacion()` es una función de
-- puesta en marcha (se corre desde el SQL Editor). No comprueba es_admin()
-- porque cuando se usa todavía no hay administrador, así que con la clave
-- anon se le podía crear una organización a cualquier correo que existiera
-- en auth.users y aún no tuviera perfil.
revoke execute on function crear_organizacion(text, text, numeric, numeric)
  from anon, authenticated, public;
grant  execute on function crear_organizacion(text, text, numeric, numeric) to service_role;

notify pgrst, 'reload schema';
