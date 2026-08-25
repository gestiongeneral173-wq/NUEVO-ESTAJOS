-- Correcciones sobre el esquema de 0001-0007. Dos cosas que se comportaban
-- mal en producción y que no se ven leyendo el código del front:
--
--   1. Guardar la tarifa de chofer/temporales no hacía nada cuando la fila
--      de `ajustes` de la organización no existía: el front manda un UPDATE
--      y un UPDATE que no toca ninguna fila no es un error, así que la
--      pantalla seguía enseñando 0,00 sin decir nada. Ahora se pasa por una
--      función que hace upsert y que grita si quien llama no es admin.
--
--   2. `verificar_pin()` contaba los fallos de los últimos 15 minutos por
--      huella y no los limpiaba nunca. Escenario real: al encargado se le da
--      un PIN nuevo porque no conseguía entrar con el viejo — para entonces
--      ya lleva 5 fallos, y el PIN nuevo tampoco entra durante otro cuarto
--      de hora. Un acierto ahora borra los fallos de esa huella: el freno a
--      la fuerza bruta sigue igual (quien falla sigue sumando), pero deja de
--      castigar a quien acaba de recibir su PIN.

create or replace function set_tarifas(p_chofer numeric default null, p_temporal numeric default null)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org uuid := mi_org();
begin
  if not es_admin() then raise exception 'Solo un administrador puede cambiar las tarifas'; end if;
  if v_org is null then raise exception 'Sesion sin organizacion'; end if;

  insert into ajustes (org_id, tarifa_chofer, tarifa_temporal)
  values (v_org, coalesce(p_chofer, 10.00), coalesce(p_temporal, 8.00))
  on conflict (org_id) do update set
    tarifa_chofer   = coalesce(p_chofer,   ajustes.tarifa_chofer),
    tarifa_temporal = coalesce(p_temporal, ajustes.tarifa_temporal),
    actualizado_at  = now();

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'tarifas.cambiadas', 'ajustes', v_org,
          jsonb_build_object('chofer', p_chofer, 'temporal', p_temporal));
end $function$;

create or replace function verificar_pin(p_pin text, p_huella text)
 returns table(trabajador_id uuid, org_id uuid, user_id uuid)
 language plpgsql
 security definer
 set search_path to 'public', 'extensions'
as $function$
declare
  v_fallos     int;
  v_n          int := 0;
  v_trabajador uuid;
  v_org        uuid;
  v_user       uuid;
  v_fila       record;
begin
  select count(*) into v_fallos
  from intentos_pin
  where huella = p_huella and not exito and creado_at > now() - interval '15 minutes';

  if v_fallos >= 5 then
    raise exception 'Demasiados intentos. Espera unos minutos.';
  end if;

  for v_fila in
    select pe.trabajador_id, pe.org_id, pf.user_id
    from pines_encargado pe
    join perfiles pf on pf.trabajador_id = pe.trabajador_id and pf.activo
    where pe.activo
      and pe.expira_at > now()
      and pe.pin_hash = crypt(p_pin, pe.pin_hash)
  loop
    v_n := v_n + 1;
    v_trabajador := v_fila.trabajador_id;
    v_org        := v_fila.org_id;
    v_user       := v_fila.user_id;
  end loop;

  if v_n = 0 then
    insert into intentos_pin (huella, exito) values (p_huella, false);
    return;
  end if;

  if v_n > 1 then
    -- Coincidencia ambigua entre organizaciones: se trata como fallo en
    -- vez de arriesgarse a abrir la sesión equivocada.
    insert into intentos_pin (huella, exito) values (p_huella, false);
    raise exception 'PIN ambiguo, contacta con tu administrador';
  end if;

  insert into intentos_pin (huella, exito) values (p_huella, true);
  -- El PIN era bueno: esta huella deja de estar frenada.
  delete from intentos_pin where huella = p_huella and not exito;

  trabajador_id := v_trabajador;
  org_id        := v_org;
  user_id       := v_user;
  return next;
end $function$;

notify pgrst, 'reload schema';
