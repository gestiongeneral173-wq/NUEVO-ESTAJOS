-- El día se cierra a medianoche.
--
-- El fallo que esto evita: el encargado abre el asistente a las 23:50, lo
-- rellena, y le da a enviar a las 00:10. `NuevoRegistroWizard` fijó la fecha
-- al montarse, así que el parte se escribe con la fecha de AYER — y
-- `enviar_parte` hace `on conflict do update` + `delete from jornadas ... where
-- pago_id is null`, o sea que machaca el parte de ayer con la gente de hoy.
-- Dos días distintos acaban combinados en uno.
--
-- No hace falta un proceso nocturno: "cerrado" es la comparación
-- `fecha < hoy_local()`, evaluada en el momento. Un cron podría no
-- ejecutarse; una comparación de fechas siempre es verdad.

-- --- La fecha de hoy, en la zona en la que se trabaja -----------------------
--
-- `current_date` es la del servidor, que en Supabase va en UTC. En España
-- (UTC+1/+2) eso significa que entre medianoche y las 01:00 o 02:00 locales
-- `current_date` todavía devuelve la fecha de ayer.
--
-- ponytail: zona fija. Si algún día hay una organización en otro huso, esto
-- pasa a ser una columna de `ajustes` y la función recibe el org_id.

create or replace function hoy_local()
 returns date
 language sql
 stable
as $function$ select (now() at time zone 'Europe/Madrid')::date $function$;

-- --- El parte de un día pasado ya no se reescribe desde campo ---------------
--
-- Crear el parte de ayer que se olvidó sigue permitido: es un flujo legítimo
-- y la interfaz lo ofrece con el selector de fecha. Lo que se prohíbe es
-- SOBREESCRIBIR uno ya enviado de un día anterior, que es por donde se
-- combinan dos jornadas. Central (admin) conserva la vía para corregir.
--
-- Cambia además la tarifa del chofer: `v_tarifa_ch` sustituía la tarifa de la
-- persona, así que quien cobra más que la tarifa de chofer PERDÍA dinero por
-- conducir (12,00 €/h conduciendo a 10,00 = −16,00 € en una jornada de 8 h).
-- La tarifa de chofer es un suelo, no un reemplazo: `greatest()`.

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

  -- El parte de un día ya cerrado no se reescribe desde campo.
  if p_fecha < hoy_local()
     and not es_admin()
     and exists (select 1 from partes
                  where org_id = v_org and fecha = p_fecha
                    and vehiculo_id = p_vehiculo and enviado_at is not null) then
    raise exception 'El parte del % ya se cerro a medianoche. Avisa a Central para corregirlo.', p_fecha;
  end if;

  select tarifa_chofer, tarifa_temporal into v_tarifa_ch, v_tarifa_tm
  from ajustes where org_id = v_org;

  select plazas_totales, tarifa_plaza into v_plazas, v_tarifa_pl
  from vehiculos where id = p_vehiculo and org_id = v_org and activo;
  if v_plazas is null then
    raise exception 'Vehiculo no disponible';
  end if;

  v_equipo := jsonb_array_length(p_jornadas);
  if v_equipo > v_plazas then
    raise exception 'El equipo (%) supera las plazas de la furgoneta (%)', v_equipo, v_plazas;
  end if;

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
      -- La insignia de chofer es un suelo: ese día se cobra la mayor de las
      -- dos tarifas, nunca menos de lo que la persona cobra normalmente.
      case when (r->>'rol') = 'chofer' then greatest(t.tarifa_hora, v_tarifa_ch) else t.tarifa_hora end,
      'campo'
    from trabajadores t
    where t.id = (r->>'trabajador_id')::uuid and t.org_id = v_org and t.activo
    on conflict (parte_id, trabajador_id) do nothing;   -- jornada ya liquidada: se respeta
  end loop;

  for r in select * from jsonb_array_elements(p_temporales) loop
    insert into temporales (org_id, parte_id, nombre, horas, destajo, tarifa_hora)
    values (v_org, v_parte, r->>'nombre',
            coalesce((r->>'horas')::numeric, 0),
            coalesce((r->>'destajo')::numeric, 0),
            v_tarifa_tm);
  end loop;

  -- Produccion de la furgoneta: tantas plazas como gente a bordo. Si
  -- Central ya la corrigio a mano, o si el dia ya se pago, no se toca.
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

-- `registrar_horas_central` tambien debe medir el dia en local.
create or replace function registrar_horas_central(p_trabajador uuid, p_fecha date, p_horas numeric, p_destajo numeric default 0)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org    uuid := mi_org();
  v_tarifa numeric(12,2);
  v_parte  uuid;
  v_jorn   uuid;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede registrar horas desde Central';
  end if;
  if p_fecha > hoy_local() then
    raise exception 'No se puede registrar una jornada con fecha futura';
  end if;

  select tarifa_hora into v_tarifa
  from trabajadores where id = p_trabajador and org_id = v_org and activo;
  if v_tarifa is null then
    raise exception 'Trabajador no encontrado';
  end if;

  select id into v_parte from partes
  where org_id = v_org and fecha = p_fecha and vehiculo_id is null;

  if v_parte is null then
    insert into partes (org_id, fecha, vehiculo_id, enviado_at, creado_por)
    values (v_org, p_fecha, null, now(), auth.uid())
    returning id into v_parte;
  end if;

  insert into jornadas (org_id, parte_id, trabajador_id, rol, horas, destajo, tarifa_hora, origen)
  values (v_org, v_parte, p_trabajador, 'pasajero',
          coalesce(p_horas, 0), coalesce(p_destajo, 0), v_tarifa, 'central')
  on conflict (parte_id, trabajador_id) do update
    set horas = excluded.horas, destajo = excluded.destajo
    where jornadas.pago_id is null
  returning id into v_jorn;

  if v_jorn is null then
    raise exception 'Esa jornada ya esta liquidada y no se puede modificar';
  end if;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'horas.central', 'trabajador', p_trabajador,
          jsonb_build_object('fecha', p_fecha, 'horas', p_horas, 'destajo', p_destajo));

  return v_jorn;
end $function$;

grant execute on function hoy_local() to anon, authenticated, service_role;

notify pgrst, 'reload schema';
