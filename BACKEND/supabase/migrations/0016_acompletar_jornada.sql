-- Acompletar una jornada ya registrada, en vez de rehacer el parte entero.
--
-- El destajo se sabe a veces dias despues de trabajarlo, pero tiene que quedar
-- apuntado en el dia que se hizo. La unica via que habia era reenviar el parte,
-- y reenviar BORRA las jornadas del dia y las vuelve a escribir: eso es
-- rehacer, no acompletar, y por ahi se pierde lo que ya estaba puesto.
--
-- Queda asi:
--   · Un parte enviado no se reenvia desde campo. Ni el de ayer ni el de hoy.
--   · Lo unico que se toca es un campo que siga en 0, de una persona que ya
--     esta en el parte, y solo lo toca el encargado que registro ese parte.
--   · Central (admin) conserva la via de correccion completa.

-- --- 1. La funcion de acompletar ---------------------------------------------

create or replace function completar_jornada(
  p_fecha date,
  p_vehiculo uuid,
  p_trabajador uuid,
  p_horas numeric default 0,
  p_destajo numeric default 0)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org    uuid := mi_org();
  v_parte  uuid;
  v_duenno uuid;
begin
  if v_org is null then
    raise exception 'Sesion sin organizacion';
  end if;
  if coalesce(p_horas, 0) <= 0 and coalesce(p_destajo, 0) <= 0 then
    raise exception 'No hay nada que acompletar: pon horas o destajo';
  end if;

  select id, encargado_id into v_parte, v_duenno
  from partes
  where org_id = v_org and fecha = p_fecha and vehiculo_id = p_vehiculo
    and enviado_at is not null;

  if v_parte is null then
    raise exception 'Esa furgoneta no tiene parte del %', p_fecha;
  end if;

  -- El parte es de quien lo registro. Al resto ni se les ofrece en la
  -- interfaz, pero la regla vive aqui, no en la pantalla.
  if v_duenno is distinct from mi_trabajador() and not es_admin() then
    raise exception 'Ese parte lo registro otra persona: solo quien lo registro puede acompletarlo';
  end if;

  -- Solo sube lo que vale 0. Nunca pisa un valor que ya significa algo, nunca
  -- da de alta a nadie y nunca baja una cifra.
  update jornadas
  set horas   = case when horas = 0   and coalesce(p_horas, 0)   > 0 then p_horas   else horas   end,
      destajo = case when destajo = 0 and coalesce(p_destajo, 0) > 0 then p_destajo else destajo end
  where parte_id = v_parte
    and trabajador_id = p_trabajador
    and pago_id is null
    and (   (horas = 0   and coalesce(p_horas, 0)   > 0)
         or (destajo = 0 and coalesce(p_destajo, 0) > 0));

  if not found then
    raise exception 'Esa jornada no se puede acompletar: o ya esta liquidada, o lo que intentas poner ya vale algo';
  end if;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'jornada.acompletada', 'parte', v_parte,
          jsonb_build_object('fecha', p_fecha, 'vehiculo', p_vehiculo,
                             'trabajador', p_trabajador,
                             'horas', p_horas, 'destajo', p_destajo));
end $function$;

grant execute on function completar_jornada(date, uuid, uuid, numeric, numeric)
  to anon, authenticated, service_role;

-- --- 2. `enviar_parte` deja de reescribir ------------------------------------
--
-- 0013 dejaba rellenar ceros desde el propio reenvio, pero solo en dias
-- pasados: el parte de HOY se reescribia entero, borrando el equipo que ya
-- hubiera. Ahora el reenvio se rechaza siempre y el relleno de ceros tiene su
-- propia puerta, `completar_jornada`, que ademas comprueba de quien es el
-- parte. El resto de la funcion no cambia.

create or replace function enviar_parte(p_fecha date, p_vehiculo uuid, p_chofer uuid, p_jornadas jsonb, p_temporales jsonb default '[]'::jsonb)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org        uuid := mi_org();
  v_encargado  uuid := mi_trabajador();
  v_parte      uuid;
  v_duenno     uuid;
  v_tarifa_ch  numeric(12,2);
  v_tarifa_tm  numeric(12,2);
  v_tarifa_pl  numeric(12,2);
  v_plazas     int;
  v_equipo     int;
  r            jsonb;
begin
  if v_org is null then
    raise exception 'Sesion sin organizacion';
  end if;
  if p_fecha > hoy_local() then
    raise exception 'No se puede registrar un parte con fecha futura';
  end if;
  if p_chofer is null then
    raise exception 'Falta asignar un chofer';
  end if;

  select id, encargado_id into v_parte, v_duenno from partes
  where org_id = v_org and fecha = p_fecha and vehiculo_id = p_vehiculo and enviado_at is not null;

  -- Un parte enviado no se rehace desde campo.
  if v_parte is not null and not es_admin() then
    if v_duenno is distinct from v_encargado then
      raise exception 'Esa furgoneta ya la registro otra persona el %', p_fecha;
    end if;
    raise exception 'Ya registraste esa furgoneta el %. El parte no se rehace: para rellenar horas o destajo que sigan en cero, entra a acompletar la jornada.', p_fecha;
  end if;

  select tarifa_chofer, tarifa_temporal into v_tarifa_ch, v_tarifa_tm
  from ajustes where org_id = v_org;

  select plazas_totales, tarifa_plaza into v_plazas, v_tarifa_pl
  from vehiculos where id = p_vehiculo and org_id = v_org and activo;
  if v_plazas is null then
    raise exception 'Vehiculo no disponible';
  end if;

  v_equipo := jsonb_array_length(p_jornadas);
  if v_equipo = 0 then
    raise exception 'El parte no lleva a nadie';
  end if;
  if v_equipo > v_plazas then
    raise exception 'El equipo (%) supera las plazas de la furgoneta (%)', v_equipo, v_plazas;
  end if;

  -- Una jornada tiene que valer algo: o horas, o destajo.
  for r in select * from jsonb_array_elements(p_jornadas) loop
    if coalesce((r->>'horas')::numeric, 0) <= 0 and coalesce((r->>'destajo')::numeric, 0) <= 0 then
      raise exception 'Hay alguien en el parte sin horas ni destajo: quitalo o ponle lo que le toca';
    end if;
  end loop;

  insert into partes (org_id, fecha, vehiculo_id, encargado_id, chofer_id, enviado_at, creado_por)
  values (v_org, p_fecha, p_vehiculo, v_encargado, p_chofer, now(), auth.uid())
  on conflict (org_id, fecha, vehiculo_id) where vehiculo_id is not null
  do update set enviado_at = now(),
                chofer_id  = excluded.chofer_id,
                encargado_id = coalesce(excluded.encargado_id, partes.encargado_id)
  returning id into v_parte;

  -- Solo se sustituye lo que aun no se ha pagado.
  delete from jornadas   where parte_id = v_parte and pago_id is null;
  delete from temporales where parte_id = v_parte;

  for r in select * from jsonb_array_elements(p_jornadas) loop
    insert into jornadas (org_id, parte_id, trabajador_id, rol, horas, destajo, tarifa_hora, origen)
    select
      v_org, v_parte, (r->>'trabajador_id')::uuid,
      coalesce((r->>'rol')::rol_en_parte, 'pasajero'),
      coalesce((r->>'horas')::numeric, 0),
      coalesce((r->>'destajo')::numeric, 0),
      -- La insignia de chofer es un suelo: ese dia se cobra la mayor de las
      -- dos tarifas, nunca menos de lo que la persona cobra normalmente.
      case when (r->>'rol') = 'chofer' then greatest(t.tarifa_hora, v_tarifa_ch) else t.tarifa_hora end,
      'campo'
    from trabajadores t
    where t.id = (r->>'trabajador_id')::uuid and t.org_id = v_org and t.activo
    on conflict (parte_id, trabajador_id) do nothing;   -- jornada ya liquidada: se respeta
  end loop;

  for r in select * from jsonb_array_elements(p_temporales) loop
    if coalesce((r->>'horas')::numeric, 0) > 0 or coalesce((r->>'destajo')::numeric, 0) > 0 then
      insert into temporales (org_id, parte_id, nombre, horas, destajo, tarifa_hora)
      values (v_org, v_parte, r->>'nombre',
              coalesce((r->>'horas')::numeric, 0),
              coalesce((r->>'destajo')::numeric, 0),
              v_tarifa_tm);
    end if;
  end loop;

  insert into plazas_vehiculo (org_id, vehiculo_id, parte_id, fecha, plazas, tarifa_aplicada)
  values (v_org, p_vehiculo, v_parte, p_fecha, v_equipo, v_tarifa_pl)
  on conflict (vehiculo_id, fecha) do update
    set plazas   = excluded.plazas,
        parte_id = excluded.parte_id
    where not plazas_vehiculo.editada_manual and plazas_vehiculo.pago_id is null;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'parte.enviado', 'parte', v_parte,
          jsonb_build_object('fecha', p_fecha, 'vehiculo', p_vehiculo, 'equipo', v_equipo));

  return v_parte;
end $function$;

-- --- 3. Un encargado no edita jornadas por su cuenta -------------------------
--
-- `jornadas_encargado` y `temporales_encargado` eran `for all`: desde el
-- navegador se podia hacer un UPDATE directo sobre las horas de cualquier parte
-- propio, sin pasar por ninguna funcion. Mientras eso siga abierto, "no se
-- modifican las personas ya puestas" es un adorno de la pantalla.
--
-- La aplicacion de campo nunca escribe en estas tablas: todo va por
-- `enviar_parte` y `completar_jornada`, que son SECURITY DEFINER y no dependen
-- de estas politicas. Se quedan en lectura, que ya la da `*_lectura`.

drop policy if exists jornadas_encargado   on jornadas;
drop policy if exists temporales_encargado on temporales;
