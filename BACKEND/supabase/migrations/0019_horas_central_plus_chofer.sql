-- Cuatro cambios que van juntos porque los tres primeros tocan la misma suma:
--
--   1. Central puede AÑADIR horas y destajo a una jornada que ya existe, sin
--      pisar lo que fichó el encargado. Lo añadido se guarda aparte para poder
--      enseñarlo como "10+2".
--   2. La insignia de chofer deja de ser una tarifa y pasa a ser un PLUS fijo:
--      6 € al pago del dia, y solo si esa persona cobra menos de 7 €/h.
--   3. Borrar una jornada pagada ya no la borra: la oculta. Sin pagar, se borra
--      de verdad y se recuenta el dia de la furgoneta.
--   4. Los temporales dejan de borrarse cada noche.
--
-- IMPORTANTE — la formula del importe esta escrita en DOS sitios: aqui, en
-- `v_jornadas_detalle.total`, y en el front, en `calcEmpleado()`. Las dos
-- cambian en este lote. `FRONTEND/scripts/test-calculos.mjs` compara ahora las
-- dos con los mismos datos para que no puedan volver a separarse en silencio.

-- ============================================================================
-- 1 · Las columnas nuevas
-- ============================================================================

-- Lo que Central añade encima de lo fichado. Se guarda aparte, no sumado, para
-- que en pantalla se pueda distinguir "10 de campo + 2 de oficina".
alter table jornadas add column if not exists horas_central   numeric not null default 0;
alter table jornadas add column if not exists destajo_central numeric not null default 0;

alter table jornadas drop constraint if exists jornadas_central_no_negativo;
alter table jornadas add  constraint jornadas_central_no_negativo
  check (horas_central >= 0 and horas_central <= 24 and destajo_central >= 0);

-- El plus del chofer, congelado el dia que se registro. Si mañana cambian los
-- 6 € o el umbral, lo de ayer no se reescribe — igual que la tarifa por hora.
alter table jornadas add column if not exists plus_chofer numeric not null default 0;

alter table jornadas drop constraint if exists jornadas_plus_no_negativo;
alter table jornadas add  constraint jornadas_plus_no_negativo check (plus_chofer >= 0);

-- Una jornada pagada no se borra: se oculta. La fila sigue respaldando su pago
-- y la purga de 60 dias se la lleva como a todo lo demas.
alter table jornadas add column if not exists oculta boolean not null default false;
create index if not exists jornadas_visibles_idx on jornadas (org_id, trabajador_id) where not oculta;

comment on column jornadas.horas_central is
  'Horas añadidas desde Central sobre las ya fichadas. Se enseñan aparte ("10+2").';
comment on column jornadas.plus_chofer is
  'Plus por conducir, congelado al registrar. 0 si esa persona no llegaba al umbral.';
comment on column jornadas.oculta is
  'Borrada desde Central estando ya pagada: no se ve, pero respalda su pago.';

-- Los dos numeros de la regla del chofer. Van en `ajustes` y no en el codigo
-- para que el dia que pidan cambiarlos sea un UPDATE y no una migracion; por
-- ahora no hay pantalla que los toque, son fijos a efectos practicos.
--
-- `tarifa_chofer` se queda donde esta, sin uso: era el suelo de la regla vieja
-- y lo ya registrado con ella no se toca.
alter table ajustes add column if not exists umbral_chofer numeric not null default 7.00;
alter table ajustes add column if not exists plus_chofer   numeric not null default 6.00;

comment on column ajustes.tarifa_chofer is
  'OBSOLETA desde 0019: era el suelo por hora de la regla anterior. Sustituida por umbral_chofer + plus_chofer.';

-- ============================================================================
-- 2 · La vista, que es de donde sale todo el dinero
-- ============================================================================
--
-- `liquidar_trabajador` y `v_saldo_trabajador` suman `total`, asi que con
-- cambiarlo aqui la nomina entera se entera sola.
--
-- Las columnas nuevas van AL FINAL: `create or replace view` solo deja añadir
-- por ahi, y soltar la vista arrastraria a las dos de saldo.

create or replace view v_jornadas_detalle as
select
  j.id, j.org_id, j.parte_id, j.trabajador_id, j.rol, j.horas, j.destajo,
  j.tarifa_hora, j.origen, j.pago_id,
  p.fecha, p.vehiculo_id, p.encargado_id,
  round(((j.horas + j.horas_central) * j.tarifa_hora)
        + j.destajo + j.destajo_central + j.plus_chofer, 2) as total,
  p.registrado_por,
  j.horas_central, j.destajo_central, j.plus_chofer
from jornadas j
join partes p on p.id = j.parte_id
where not j.oculta;

alter view v_jornadas_detalle set (security_invoker = on);

-- ============================================================================
-- 3 · La insignia de chofer, ahora un plus
-- ============================================================================
--
-- Antes: `tarifa_hora = greatest(tarifa, tarifa_chofer)` — conducir te subia la
-- tarifa al suelo de 10 €/h.
-- Ahora: la tarifa no se toca nunca, y quien cobra menos del umbral se lleva el
-- plus fijo por conducir ese dia.

create or replace function enviar_parte(p_fecha date, p_vehiculo uuid, p_chofer uuid, p_jornadas jsonb, p_temporales jsonb default '[]'::jsonb)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org        uuid := mi_org();
  v_registra   uuid := mi_trabajador();
  v_parte      uuid;
  v_duenno     uuid;
  v_encargados uuid[];
  v_encargado  uuid;
  v_choferes   int;
  v_umbral     numeric(12,2);
  v_plus       numeric(12,2);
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

  select id, registrado_por into v_parte, v_duenno from partes
  where org_id = v_org and fecha = p_fecha and vehiculo_id = p_vehiculo and enviado_at is not null;

  if v_parte is not null and not es_admin() then
    if v_duenno is distinct from v_registra then
      raise exception 'Esa furgoneta ya la registro otra persona el %', p_fecha;
    end if;
    raise exception 'Ya registraste esa furgoneta el %. El parte no se rehace: para rellenar horas o destajo que sigan en cero, entra a acompletar la jornada.', p_fecha;
  end if;

  select umbral_chofer, plus_chofer, tarifa_temporal
    into v_umbral, v_plus, v_tarifa_tm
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

  select count(*) into v_choferes
  from jsonb_array_elements(p_jornadas) e where (e->>'rol') = 'chofer';
  if v_choferes <> 1 then
    raise exception 'Una furgoneta lleva exactamente un chofer, y este parte lleva %', v_choferes;
  end if;
  if not exists (
    select 1 from jsonb_array_elements(p_jornadas) e
    where (e->>'rol') = 'chofer' and (e->>'trabajador_id')::uuid = p_chofer
  ) then
    raise exception 'El chofer del parte no coincide con el marcado en el equipo';
  end if;

  select array_agg((e->>'trabajador_id')::uuid) into v_encargados
  from jsonb_array_elements(p_jornadas) e
  where coalesce((e->>'es_encargado')::boolean, false);
  if coalesce(array_length(v_encargados, 1), 0) > 1 then
    raise exception 'Solo puede ir un encargado por furgoneta, y este parte lleva %',
      array_length(v_encargados, 1);
  end if;
  v_encargado := v_encargados[1];

  for r in select * from jsonb_array_elements(p_jornadas) loop
    if coalesce((r->>'horas')::numeric, 0) < 0 or coalesce((r->>'destajo')::numeric, 0) < 0 then
      raise exception 'Ni las horas ni el destajo pueden ser negativos';
    end if;
    if coalesce((r->>'horas')::numeric, 0) <= 0 and coalesce((r->>'destajo')::numeric, 0) <= 0 then
      raise exception 'Hay alguien en el parte sin horas ni destajo: quitalo o ponle lo que le toca';
    end if;
  end loop;

  insert into partes (org_id, fecha, vehiculo_id, encargado_id, registrado_por, chofer_id, enviado_at, creado_por)
  values (v_org, p_fecha, p_vehiculo, v_encargado, v_registra, p_chofer, now(), auth.uid())
  on conflict (org_id, fecha, vehiculo_id) where vehiculo_id is not null
  do update set enviado_at = now(),
                chofer_id  = excluded.chofer_id,
                encargado_id = excluded.encargado_id,
                registrado_por = coalesce(excluded.registrado_por, partes.registrado_por)
  returning id into v_parte;

  delete from jornadas   where parte_id = v_parte and pago_id is null;
  delete from temporales where parte_id = v_parte;

  for r in select * from jsonb_array_elements(p_jornadas) loop
    insert into jornadas (org_id, parte_id, trabajador_id, rol, horas, destajo,
                          tarifa_hora, plus_chofer, origen)
    select
      v_org, v_parte, (r->>'trabajador_id')::uuid,
      coalesce((r->>'rol')::rol_en_parte, 'pasajero'),
      coalesce((r->>'horas')::numeric, 0),
      coalesce((r->>'destajo')::numeric, 0),
      -- La tarifa por hora ya no se toca por conducir.
      t.tarifa_hora,
      -- El plus, congelado: solo para quien no llega al umbral.
      case when (r->>'rol') = 'chofer' and t.tarifa_hora < v_umbral then v_plus else 0 end,
      'campo'
    from trabajadores t
    where t.id = (r->>'trabajador_id')::uuid and t.org_id = v_org and t.activo
    on conflict (parte_id, trabajador_id) do nothing;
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
          jsonb_build_object('fecha', p_fecha, 'vehiculo', p_vehiculo, 'equipo', v_equipo,
                             'encargado_a_bordo', v_encargado));

  return v_parte;
end $function$;

-- ============================================================================
-- 4 · Que hay ya ese dia: la consulta previa de "Agregar horas"
-- ============================================================================
--
-- Central la llama al elegir fecha, ANTES de que el admin rellene nada, para
-- decidir que pantalla enseñar. Una jornada al dia por persona, mire donde
-- mire: puede estar en el parte de una furgoneta o en el de oficina.

create or replace function estado_jornada(p_trabajador uuid, p_fecha date)
 returns table (
   jornada_id      uuid,
   existe          boolean,
   liquidada       boolean,
   horas           numeric,
   destajo         numeric,
   horas_central   numeric,
   destajo_central numeric,
   origen          text,
   vehiculo        text
 )
 language sql
 stable
 security definer
 set search_path to 'public'
as $function$
  select j.id, true, j.pago_id is not null,
         j.horas, j.destajo, j.horas_central, j.destajo_central,
         j.origen::text, v.nombre
  from jornadas j
  join partes p on p.id = j.parte_id
  left join vehiculos v on v.id = p.vehiculo_id
  where j.org_id = mi_org()
    and j.trabajador_id = p_trabajador
    and p.fecha = p_fecha
    and not j.oculta
  limit 1
$function$;

-- ============================================================================
-- 5 · Agregar horas desde Central: suma, no pisa
-- ============================================================================
--
-- Si ese dia no hay nada, se crea la jornada en el parte de oficina.
-- Si ya hay algo —lo fichara campo o la oficina—, lo nuevo se SUMA en las
-- columnas `_central`, sin tocar lo que ya estaba. Corregir un error es otra
-- cosa y tiene su sitio: el lapiz del Reporte Diario.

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
  v_pagada boolean;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede registrar horas desde Central';
  end if;
  if p_fecha > hoy_local() then
    raise exception 'No se puede registrar una jornada con fecha futura';
  end if;
  -- Mismo limite que rige cualquier alta: esta puerta no reabre lo viejo.
  if p_fecha < hoy_local() - 30 then
    raise exception 'No se pueden apuntar horas de hace mas de 30 dias (% es de hace % dias)',
      p_fecha, hoy_local() - p_fecha;
  end if;
  if coalesce(p_horas, 0) < 0 or coalesce(p_destajo, 0) < 0 then
    raise exception 'Ni las horas ni el destajo pueden ser negativos';
  end if;
  if coalesce(p_horas, 0) <= 0 and coalesce(p_destajo, 0) <= 0 then
    raise exception 'Pon horas o destajo: algo tiene que valer';
  end if;

  select tarifa_hora into v_tarifa
  from trabajadores where id = p_trabajador and org_id = v_org and activo;
  if v_tarifa is null then
    raise exception 'Trabajador no encontrado';
  end if;

  -- ¿Ya tiene jornada ese dia, en cualquier parte?
  select j.id, j.pago_id is not null into v_jorn, v_pagada
  from jornadas j
  join partes p on p.id = j.parte_id
  where j.org_id = v_org and j.trabajador_id = p_trabajador
    and p.fecha = p_fecha and not j.oculta
  limit 1;

  if v_jorn is not null then
    if v_pagada then
      raise exception 'Esa jornada ya esta liquidada: no se le puede añadir nada';
    end if;

    update jornadas
       set horas_central   = horas_central   + coalesce(p_horas, 0),
           destajo_central = destajo_central + coalesce(p_destajo, 0)
     where id = v_jorn;

    insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
    values (v_org, auth.uid(), 'horas.central.sumadas', 'trabajador', p_trabajador,
            jsonb_build_object('fecha', p_fecha, 'jornada', v_jorn,
                               'horas', p_horas, 'destajo', p_destajo));
    return v_jorn;
  end if;

  -- No hay nada ese dia: se da de alta en el parte de oficina.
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
  returning id into v_jorn;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'horas.central', 'trabajador', p_trabajador,
          jsonb_build_object('fecha', p_fecha, 'horas', p_horas, 'destajo', p_destajo));

  return v_jorn;
end $function$;

-- ============================================================================
-- 6 · Borrar jornadas: pagada se oculta, sin pagar se borra y se recuenta
-- ============================================================================
--
-- La furgoneta cobra por plazas OCUPADAS. Hasta ahora el borrado se hacia
-- contra la tabla desde el navegador y dejaba `plazas_vehiculo` intacta: si
-- borrabas a 2 de 8, la furgoneta seguia facturando 8. Ahora se recuenta.

create or replace function borrar_jornadas(p_ids uuid[])
 returns table (borradas int, ocultadas int)
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org     uuid := mi_org();
  v_partes  uuid[];
  v_borr    int := 0;
  v_ocul    int := 0;
  r         record;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede borrar jornadas';
  end if;
  if p_ids is null or array_length(p_ids, 1) is null then
    raise exception 'No hay nada que borrar';
  end if;

  -- Los partes tocados, para recontar despues.
  select array_agg(distinct parte_id) into v_partes
  from jornadas where id = any(p_ids) and org_id = v_org;

  -- Pagada: se oculta. La fila se queda respaldando su pago.
  update jornadas set oculta = true
   where id = any(p_ids) and org_id = v_org and pago_id is not null and not oculta;
  get diagnostics v_ocul = row_count;

  -- Sin pagar: fuera de verdad.
  delete from jornadas
   where id = any(p_ids) and org_id = v_org and pago_id is null;
  get diagnostics v_borr = row_count;

  -- El dia de cada furgoneta afectada vuelve a valer lo que lleve encima.
  for r in
    select p.id as parte_id, p.vehiculo_id, p.fecha,
           (select count(*) from jornadas j where j.parte_id = p.id and not j.oculta) as quedan
    from partes p
    where p.id = any(v_partes) and p.vehiculo_id is not null
  loop
    if r.quedan = 0 then
      -- Un dia sin nadie a bordo no es un dia de cero euros: es que no salio.
      delete from plazas_vehiculo
       where vehiculo_id = r.vehiculo_id and fecha = r.fecha
         and pago_id is null and not editada_manual;
    else
      update plazas_vehiculo
         set plazas = r.quedan
       where vehiculo_id = r.vehiculo_id and fecha = r.fecha
         and pago_id is null and not editada_manual;
    end if;
  end loop;

  insert into auditoria (org_id, user_id, accion, entidad, detalle)
  values (v_org, auth.uid(), 'jornadas.borradas', 'jornada',
          jsonb_build_object('borradas', v_borr, 'ocultadas', v_ocul, 'ids', p_ids));

  return query select v_borr, v_ocul;
end $function$;

-- `proteger_liquidado` prohibe TODO update sobre una fila con pago, y eso
-- incluye la marca de ocultar. Se le abre una rendija de un solo dedo: se deja
-- pasar el update que no cambia nada mas que `oculta`. Cualquier otra columna
-- que se mueva sigue rechazada, que es lo que protege el dinero.
--
-- En `adelantos` y `plazas_vehiculo`, que no tienen esa columna, la comparacion
-- se reduce a "no ha cambiado nada" y el comportamiento es el de siempre.
create or replace function proteger_liquidado()
 returns trigger
 language plpgsql
as $function$
begin
  if coalesce(current_setting('estajos.purga', true), '') = 'on' then
    return case when tg_op = 'DELETE' then old else new end;
  end if;

  if tg_op = 'DELETE' then
    if old.pago_id is not null then
      raise exception 'No se puede borrar algo ya liquidado. Anula el pago primero.';
    end if;
    return old;
  end if;

  if old.pago_id is not null and new.pago_id is not distinct from old.pago_id then
    if to_jsonb(new) - 'oculta' = to_jsonb(old) - 'oculta' then
      return new;
    end if;
    raise exception 'No se puede modificar algo ya liquidado. Anula el pago primero.';
  end if;
  return new;
end $function$;

-- ============================================================================
-- 7 · Los temporales dejan de borrarse cada noche
-- ============================================================================
--
-- Se quedan hasta que la purga de 60 dias se los lleve, como todo lo demas.
-- `borrar_temporales_pasados()` se conserva por si hiciera falta a mano, pero
-- ya no la llama nadie sola.

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule('estajos-temporales');
  end if;
exception when others then
  null;   -- ni pg_cron ni la tarea: no habia nada que desprogramar
end $$;

grant execute on function estado_jornada(uuid, date) to anon, authenticated, service_role;
grant execute on function borrar_jornadas(uuid[])   to anon, authenticated, service_role;
