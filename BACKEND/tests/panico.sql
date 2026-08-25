-- El boton de panico corta de verdad, y el script de vuelta lo devuelve.
-- Lo que se comprueba: que una contraseña mala no corta, que la buena si, que
-- despues `authenticated` no puede leer NADA (ni con la clave anon ni con
-- sesion), y que `service_role` conserva el acceso para poder restablecer.

begin;

insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at) values
  ('00000000-0000-0000-0000-00000000dd01', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'admin-panico@test', now(), now());

commit;

insert into organizaciones (id, nombre) values ('00000000-0000-0000-0000-00000000dd00', 'Org Panico');
insert into ajustes (org_id, panico_hash)
values ('00000000-0000-0000-0000-00000000dd00',
        extensions.crypt('another_brick', extensions.gen_salt('bf')));
insert into perfiles (user_id, org_id, rol) values
  ('00000000-0000-0000-0000-00000000dd01', '00000000-0000-0000-0000-00000000dd00', 'admin');

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000dd01';

-- --- Una contraseña equivocada no corta nada -------------------------------
do $$
begin
  perform activar_panico('otra_cosa');
  raise exception 'FALLO: se activo el panico con la contraseña equivocada';
exception
  when others then
    if sqlerrm not like 'Contraseña incorrecta%' then raise; end if;
end $$;

do $$
declare v_n int;
begin
  select count(*) into v_n from trabajadores;   -- sigue funcionando
  if v_n is null then raise exception 'FALLO: la base dejo de responder sin activarse'; end if;
end $$;

-- --- Cambiar la contraseña exige la actual ---------------------------------
do $$
begin
  perform cambiar_password_panico('la_que_no_es', 'otracosalarga');
  raise exception 'FALLO: se cambio la contraseña sin saber la actual';
exception
  when others then
    if sqlerrm not like 'La contraseña actual no es correcta%' then raise; end if;
end $$;

do $$
begin
  perform cambiar_password_panico('another_brick', 'corta');
  raise exception 'FALLO: acepto una contraseña de menos de 8 caracteres';
exception
  when others then
    if sqlerrm not like '%al menos 8 caracteres%' then raise; end if;
end $$;

-- --- La buena si corta ------------------------------------------------------
select activar_panico('another_brick');

reset role;

do $$
declare v_n int;
begin
  select count(*) into v_n from auditoria where accion = 'panico.activado';
  if v_n <> 1 then raise exception 'FALLO: el panico no dejo rastro en auditoria (% filas)', v_n; end if;
end $$;

-- Desde aqui, `authenticated` y `anon` no pueden nada. Se comprueba sobre el
-- catalogo: `set role` dentro de un bloque no sobrevive al error.
do $$
declare v_abiertas int;
begin
  select count(*) into v_abiertas
  from information_schema.role_table_grants
  where table_schema = 'public' and grantee in ('anon', 'authenticated');
  if v_abiertas <> 0 then
    raise exception 'FALLO: quedan % permisos de tabla para anon/authenticated', v_abiertas;
  end if;

  if has_schema_privilege('authenticated', 'public', 'usage') then
    raise exception 'FALLO: authenticated conserva usage sobre el esquema public';
  end if;
  if has_schema_privilege('anon', 'public', 'usage') then
    raise exception 'FALLO: anon conserva usage sobre el esquema public';
  end if;

  -- Y la via de vuelta sigue abierta.
  if not has_schema_privilege('service_role', 'public', 'usage') then
    raise exception 'FALLO: service_role perdio el acceso; no habria forma de restablecer';
  end if;
  if not has_table_privilege('service_role', 'trabajadores', 'select') then
    raise exception 'FALLO: service_role no puede leer trabajadores';
  end if;
end $$;

-- Un usuario logueado ya no puede ni mirar. Sin USAGE sobre el esquema, la
-- tabla ni siquiera se resuelve: el error es "no existe" (42P01) en vez de
-- "sin permiso" (42501). Las dos valen — la segunda es incluso mejor, porque
-- no confirma que la tabla exista.
do $$
begin
  set local role authenticated;
  perform 1 from trabajadores;
  raise exception 'FALLO: authenticated todavia puede leer trabajadores';
exception
  when insufficient_privilege or undefined_table then null;   -- lo que se espera
end $$;

select 'PASS panico_corta' as resultado;
