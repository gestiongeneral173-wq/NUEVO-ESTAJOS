-- Boton de panico: corta el acceso de la aplicacion a la base.
--
-- La idea: si alguien se ha metido en Central y esta sacando datos, un
-- administrador corta por lo sano desde la propia pantalla. Volver a abrir NO
-- se puede hacer desde la aplicacion — hace falta entrar al SQL Editor de
-- Supabase y ejecutar los GRANT a mano (BACKEND/scripts/restablecer-acceso.sql).
--
-- Por que se hace con REVOKE y no con una bandera:
--
--   Una bandera en una tabla, o en el navegador, no corta nada. La clave anon
--   viaja dentro del JavaScript que descarga cualquiera, asi que quien tenga
--   una sesion puede seguir llamando a PostgREST directamente con curl y
--   leerlo todo. Lo unico que de verdad cierra la puerta es quitarle el
--   permiso a los roles `anon` y `authenticated` dentro de Postgres.
--
-- `service_role` y `postgres` NO se tocan: son los que permiten restablecer.

-- --- La contraseña ----------------------------------------------------------
--
-- Se guarda con el mismo bcrypt que los PINes: en la tabla solo queda el hash.

-- Con DEFAULT para que ninguna organizacion nazca sin ella: si `panico_hash`
-- fuese null, el boton de panico existiria en la pantalla y no funcionaria.
-- La de arranque es la misma para todas y se cambia desde Configuracion —
-- sirve para que nadie corte el acceso por un clic accidental o con una sesion
-- robada, no para guardar un secreto.
alter table ajustes add column if not exists panico_hash text
  default extensions.crypt('another_brick', extensions.gen_salt('bf'));

alter table ajustes alter column panico_hash
  set default extensions.crypt('another_brick', extensions.gen_salt('bf'));

update ajustes
set panico_hash = extensions.crypt('another_brick', extensions.gen_salt('bf'))
where panico_hash is null;

create or replace function cambiar_password_panico(p_actual text, p_nueva text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org  uuid := mi_org();
  v_hash text;
begin
  if not es_admin() then raise exception 'No autorizado'; end if;
  if length(coalesce(p_nueva, '')) < 8 then
    raise exception 'La contraseña de panico necesita al menos 8 caracteres';
  end if;

  select panico_hash into v_hash from ajustes where org_id = v_org;
  if v_hash is null then
    raise exception 'Esta organizacion no tiene contraseña de panico configurada';
  end if;
  if extensions.crypt(coalesce(p_actual, ''), v_hash) <> v_hash then
    raise exception 'La contraseña actual no es correcta';
  end if;

  update ajustes
  set panico_hash = extensions.crypt(p_nueva, extensions.gen_salt('bf')),
      actualizado_at = now()
  where org_id = v_org;

  insert into auditoria (org_id, user_id, accion, entidad)
  values (v_org, auth.uid(), 'panico.password', 'sistema');
end $function$;

-- --- El corte ---------------------------------------------------------------

create or replace function activar_panico(p_password text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org  uuid := mi_org();
  v_hash text;
begin
  if not es_admin() then raise exception 'No autorizado'; end if;

  select panico_hash into v_hash from ajustes where org_id = v_org;
  if v_hash is null then
    raise exception 'Esta organizacion no tiene contraseña de panico configurada';
  end if;
  if extensions.crypt(coalesce(p_password, ''), v_hash) <> v_hash then
    raise exception 'Contraseña incorrecta';
  end if;

  -- El rastro se escribe ANTES de cortar. La funcion es SECURITY DEFINER, asi
  -- que el insert corre como su dueño y no le afecta el revoke de abajo, pero
  -- dejarlo escrito primero evita depender de ese detalle.
  insert into auditoria (org_id, user_id, accion, entidad, detalle)
  values (v_org, auth.uid(), 'panico.activado', 'sistema',
          jsonb_build_object('cuando', now()));

  -- A partir de aqui, ni la aplicacion ni nadie con la clave anon puede tocar
  -- nada. `service_role` conserva todo: es la via de vuelta.
  execute 'revoke all on all tables in schema public from anon, authenticated';
  execute 'revoke all on all sequences in schema public from anon, authenticated';
  execute 'revoke all on all functions in schema public from anon, authenticated';
  execute 'revoke usage on schema public from anon, authenticated';

  -- Y a PUBLIC, que es el que de verdad tiene la puerta abierta: Postgres da
  -- USAGE sobre el esquema `public` y EXECUTE sobre las funciones al pseudo-rol
  -- PUBLIC por defecto. Sin esto, quitarselo a `anon` y `authenticated` no
  -- quita nada: lo siguen teniendo por herencia.
  execute 'revoke usage on schema public from public';
  execute 'revoke execute on all functions in schema public from public';

  -- Y que lo que se cree despues tampoco nazca abierto.
  execute 'alter default privileges in schema public revoke all on tables from anon, authenticated';
  execute 'alter default privileges in schema public revoke all on sequences from anon, authenticated';
  execute 'alter default privileges in schema public revoke all on functions from anon, authenticated';
  execute 'alter default privileges in schema public revoke execute on functions from public';
end $function$;

-- Nadie mas que un administrador logueado deberia poder ni intentarlo. Hay que
-- quitarselo tambien a PUBLIC: Postgres concede EXECUTE sobre las funciones
-- nuevas al pseudo-rol PUBLIC, asi que revocarselo solo a `anon` no le quita
-- nada — lo sigue teniendo por herencia.
revoke execute on function activar_panico(text) from public, anon;
revoke execute on function cambiar_password_panico(text, text) from public, anon;
grant execute on function activar_panico(text) to authenticated, service_role;
grant execute on function cambiar_password_panico(text, text) to authenticated, service_role;

notify pgrst, 'reload schema';
