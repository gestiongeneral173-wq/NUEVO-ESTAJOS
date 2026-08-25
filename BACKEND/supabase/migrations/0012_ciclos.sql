-- Ciclos de pago: bloques anclados al mes, candado global y rango real.
--
-- Lo que habia hasta ahora: `liquidar_trabajador` barria TODO lo pendiente sin
-- ningun filtro de fecha y estampaba como etiqueta el periodo natural del dia
-- en que se pulsaba el boton. El importe salia bien de casualidad (barrer todo
-- incluye el arrastre), pero el rango impreso en la planilla mentia siempre que
-- hubiera dias atrasados. Y no existia nada que impidiera que una persona
-- cobrara el ciclo nuevo mientras otra seguia debiendo el viejo.
--
-- El modelo, tal como se decidio:
--
--   Quincenal   bloque 1: dias 1-14   -> se paga el 15
--               bloque 2: dias 15-28  -> se paga el 29
--               dias 29, 30 y 31 no tienen bloque propio: se arrastran y se
--               cobran con el bloque 1 del mes siguiente, el dia 15.
--   Mensual     mes natural completo  -> se paga el dia 1 del mes siguiente.
--
--   ponytail: el mensual se toma como mes natural ("se paga el mes -1"). Si
--   resulta que debe imitar al quincenal (1-28 pagado el 29, con cola que
--   arrastra), es cambiar las dos ramas 'mensual' de periodo_inicio/fin y la
--   de siguiente_periodo. Nada mas depende de ello.
--
-- El dia de pago de un bloque es el primer dia del bloque siguiente, asi que
-- ese dia queda fuera por construccion. No hace falta el "cierre real dos dias
-- antes" del documento de diseno: el cierre del bloque y el cierre de pago son
-- el mismo dia.

-- --- Columnas nuevas ---------------------------------------------------------

-- El candado global, como dos punteros en vez de una tabla de ciclos: guardan
-- el INICIO del ultimo ciclo que un administrador confirmo como cerrado. El
-- ciclo vigente es siempre el inmediatamente siguiente, lo que da gratis
-- "de uno en uno y en orden cronologico". Quien confirmo que y cuando ya lo
-- registra `auditoria`.
alter table ajustes add column if not exists ultimo_ciclo_q_cerrado date;
alter table ajustes add column if not exists ultimo_ciclo_m_cerrado date;

-- Cambiar de quincenal a mensual a mitad de ciclo cambia a que bloque
-- pertenece el trabajo ya registrado. El cambio espera al proximo pago.
alter table trabajadores add column if not exists payment_period_pendiente ciclo_pago;

-- Una lista de un ciclo ya confirmado no se puede cancelar (devolver a
-- pendiente haria reaparecer un ciclo cerrado); solo se puede quitar de la
-- vista. Booleano en vez de un valor nuevo del enum: `alter type ... add value`
-- no se puede usar en la misma transaccion en que se anade.
alter table listas_pago add column if not exists oculta boolean not null default false;

-- --- Limites de un bloque ----------------------------------------------------

-- Ambas devuelven el bloque EN EL QUE SE COBRA el dia `f`. Para los dias de
-- cola del mes (29, 30, 31) eso es el bloque 1-14 del mes siguiente, que es
-- justo lo que hace que la cola se arrastre sola.

create or replace function periodo_inicio(f date, c ciclo_pago)
 returns date
 language sql
 immutable
as $function$
  select case
    when c = 'mensual'              then date_trunc('month', f)::date
    when extract(day from f) <= 14  then date_trunc('month', f)::date
    when extract(day from f) <= 28  then (date_trunc('month', f) + interval '14 days')::date
    else                                 (date_trunc('month', f) + interval '1 month')::date
  end
$function$;

create or replace function periodo_fin(f date, c ciclo_pago)
 returns date
 language sql
 immutable
as $function$
  select case
    when c = 'mensual'              then (date_trunc('month', f) + interval '1 month - 1 day')::date
    when extract(day from f) <= 14  then (date_trunc('month', f) + interval '13 days')::date
    when extract(day from f) <= 28  then (date_trunc('month', f) + interval '27 days')::date
    else                                 (date_trunc('month', f) + interval '1 month 13 days')::date
  end
$function$;

-- Inicio del bloque siguiente al que empieza en `p_inicio`. `p_inicio` es
-- siempre un dia 1 o un dia 15, nunca una fecha suelta.
create or replace function siguiente_periodo(p_inicio date, c ciclo_pago)
 returns date
 language sql
 immutable
as $function$
  select case
    when c = 'mensual'                    then (p_inicio + interval '1 month')::date
    when extract(day from p_inicio) = 1   then (p_inicio + interval '14 days')::date
    else (date_trunc('month', p_inicio) + interval '1 month')::date
  end
$function$;

-- Inicio del bloque anterior. Solo se usa para sembrar el puntero del candado:
-- "el ultimo ciclo cerrado es el de antes del primero que hay que cobrar".
create or replace function periodo_anterior(p_inicio date, c ciclo_pago)
 returns date
 language sql
 immutable
as $function$
  select case
    when c = 'mensual'                    then (p_inicio - interval '1 month')::date
    when extract(day from p_inicio) = 15  then date_trunc('month', p_inicio)::date
    else (date_trunc('month', p_inicio) - interval '1 month' + interval '14 days')::date
  end
$function$;

-- --- El candado global -------------------------------------------------------

-- Un solo ciclo abierto a la vez para toda la nomina de ese tipo de pago.
-- Llegar a saldo cero no lo hace avanzar: hace falta `confirmar_ciclo()`.
create or replace function ciclo_vigente(c ciclo_pago)
 returns date
 language plpgsql
 stable
 security definer
 set search_path to 'public'
as $function$
declare
  v_ultimo date;
begin
  select case when c = 'quincenal' then ultimo_ciclo_q_cerrado else ultimo_ciclo_m_cerrado end
    into v_ultimo
  from ajustes where org_id = mi_org();

  -- El puntero se siembra al crear la organizacion (y esta migracion lo rellena
  -- para las que ya existian), asi que en la practica nunca es nulo. Si alguien
  -- creo la fila de `ajustes` a mano, se arranca por el bloque de hoy.
  if v_ultimo is null then
    return periodo_inicio(hoy_local(), c);
  end if;
  return siguiente_periodo(v_ultimo, c);
end $function$;

drop function if exists periodos_activos();
create or replace function periodos_activos()
 returns table(ciclo ciclo_pago, inicio date, fin date, cerrado boolean)
 language sql
 stable
as $function$
  select c,
         ciclo_vigente(c),
         periodo_fin(ciclo_vigente(c), c),
         hoy_local() > periodo_fin(ciclo_vigente(c), c)
  from unnest(array['quincenal', 'mensual']::ciclo_pago[]) as c
$function$;

create or replace function confirmar_ciclo(p_ciclo ciclo_pago)
 returns date
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org  uuid := mi_org();
  v_ini  date;
  v_fin  date;
  v_pend int;
begin
  if not es_admin() then raise exception 'No autorizado'; end if;

  v_ini := ciclo_vigente(p_ciclo);
  v_fin := periodo_fin(v_ini, p_ciclo);
  if hoy_local() <= v_fin then
    raise exception 'El ciclo % — % todavia no ha cerrado', v_ini, v_fin;
  end if;

  -- Toda la nomina de ese tipo tiene que estar liquidada hasta el cierre.
  -- Las furgonetas son siempre quincenales, asi que van con ese ciclo.
  select count(*) into v_pend from (
    select 1 from v_jornadas_detalle v
      join trabajadores t on t.id = v.trabajador_id
     where t.org_id = v_org and t.activo and t.payment_period = p_ciclo
       and v.pago_id is null and v.fecha <= v_fin
    union all
    select 1 from adelantos a
      join trabajadores t on t.id = a.trabajador_id
     where t.org_id = v_org and t.activo and t.payment_period = p_ciclo
       and a.pago_id is null and a.fecha <= v_fin
    union all
    select 1 from plazas_vehiculo pv
     where p_ciclo = 'quincenal' and pv.org_id = v_org
       and pv.pago_id is null and pv.fecha <= v_fin
    union all
    select 1 from adelantos a
     where p_ciclo = 'quincenal' and a.org_id = v_org and a.vehiculo_id is not null
       and a.pago_id is null and a.fecha <= v_fin
  ) pendientes;

  if v_pend > 0 then
    raise exception 'Quedan % lineas sin liquidar en el ciclo % — %. No se puede cerrar todavia.',
      v_pend, v_ini, v_fin;
  end if;

  if p_ciclo = 'quincenal' then
    update ajustes set ultimo_ciclo_q_cerrado = v_ini, actualizado_at = now() where org_id = v_org;
  else
    update ajustes set ultimo_ciclo_m_cerrado = v_ini, actualizado_at = now() where org_id = v_org;
  end if;
  if not found then
    raise exception 'La organizacion no tiene fila en ajustes';
  end if;

  insert into auditoria (org_id, user_id, accion, entidad, detalle)
  values (v_org, auth.uid(), 'ciclo.confirmado', 'ciclo',
          jsonb_build_object('ciclo', p_ciclo, 'inicio', v_ini, 'fin', v_fin));

  return ciclo_vigente(p_ciclo);
end $function$;

-- --- La organizacion nueva arranca con el candado sembrado -------------------
-- Sin puntero, `ciclo_vigente` no sabria por donde empezar a cobrar.

create or replace function crear_organizacion(p_nombre text, p_correo_admin text, p_tarifa_chofer numeric default 10.00, p_tarifa_temporal numeric default 8.00)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_user uuid;
  v_org  uuid;
begin
  select id into v_user from auth.users where lower(email) = lower(p_correo_admin);
  if v_user is null then
    raise exception 'No existe ningun usuario con el correo %. Crealo primero en Authentication → Users.', p_correo_admin;
  end if;

  if exists (select 1 from perfiles where user_id = v_user) then
    raise exception 'Ese usuario ya tiene perfil en una organizacion';
  end if;

  insert into organizaciones (nombre) values (p_nombre) returning id into v_org;

  -- El ultimo ciclo cerrado es el anterior al que esta corriendo: se empieza a
  -- cobrar por el bloque en curso, no por el historico.
  insert into ajustes (org_id, tarifa_chofer, tarifa_temporal,
                       ultimo_ciclo_q_cerrado, ultimo_ciclo_m_cerrado)
  values (v_org, p_tarifa_chofer, p_tarifa_temporal,
          periodo_anterior(periodo_inicio(hoy_local(), 'quincenal'), 'quincenal'),
          periodo_anterior(periodo_inicio(hoy_local(), 'mensual'),   'mensual'));

  insert into perfiles (user_id, org_id, rol) values (v_user, v_org, 'admin');

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, v_user, 'org.creada', 'organizacion', v_org,
          jsonb_build_object('nombre', p_nombre, 'admin', p_correo_admin));

  return v_org;
end $function$;

-- --- Liquidaciones con rango -------------------------------------------------
--
-- Se anade `p_forzar`: salta el ciclo y liquida todo lo pendiente. Lo usa la
-- baja, que es la unica excepcion prevista al candado. Como cambia el numero de
-- parametros hay que soltar la version anterior o quedarian las dos.

drop function if exists liquidar_trabajador(uuid, uuid, boolean);
drop function if exists liquidar_vehiculo(uuid, uuid, boolean);

create or replace function liquidar_trabajador(p_trabajador uuid, p_lista uuid default null::uuid, p_estricto boolean default true, p_forzar boolean default false)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org   uuid := mi_org();
  v_ciclo ciclo_pago;
  v_ini   date;
  v_fin   date;
  v_dev   numeric(12,2);
  v_ade   numeric(12,2);
  v_pago  uuid;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede liquidar';
  end if;

  select payment_period into v_ciclo
  from trabajadores where id = p_trabajador and org_id = v_org and activo;
  if v_ciclo is null then
    raise exception 'Trabajador no encontrado';
  end if;

  if p_forzar then
    -- Baja: liquidacion total, sin ciclo.
    -- ponytail: `hoy_local()` como tope. Por la interfaz no entra nada con
    -- fecha futura (enviar_parte las rechaza, el adelanto no tiene campo fecha).
    v_fin := hoy_local();
    v_ini := v_fin;
  else
    v_ini := ciclo_vigente(v_ciclo);
    v_fin := periodo_fin(v_ini, v_ciclo);
    if hoy_local() <= v_fin then
      raise exception 'El ciclo % — % todavia no ha cerrado', v_ini, v_fin;
    end if;
  end if;

  -- Arrastre: si esta persona tiene pendiente algo mas antiguo que el inicio
  -- oficial (porque el candado global la dejo atras, o por la cola de fin de
  -- mes), el rango se ensancha hacia atras hasta esa fecha. Asi la etiqueta del
  -- pago dice lo que de verdad se cobro, no la del ciclo en curso.
  select least(v_ini,
               (select min(v.fecha) from v_jornadas_detalle v
                 where v.trabajador_id = p_trabajador and v.pago_id is null and v.fecha <= v_fin),
               (select min(a.fecha) from adelantos a
                 where a.trabajador_id = p_trabajador and a.pago_id is null and a.fecha <= v_fin))
    into v_ini;

  select coalesce(sum(v.total), 0) into v_dev
  from v_jornadas_detalle v
  where v.trabajador_id = p_trabajador and v.pago_id is null
    and v.fecha between v_ini and v_fin;

  select coalesce(sum(a.monto), 0) into v_ade
  from adelantos a
  where a.trabajador_id = p_trabajador and a.pago_id is null
    and a.fecha between v_ini and v_fin;

  if v_dev = 0 and v_ade = 0 then
    if p_estricto then
      raise exception 'No hay nada pendiente de liquidar en el ciclo % — %', v_ini, v_fin;
    end if;
    return null;
  end if;

  insert into pagos (org_id, trabajador_id, ciclo, periodo_inicio, periodo_fin,
                     total_devengado, total_adelantos, neto, lista_id, pagado_por)
  values (v_org, p_trabajador, v_ciclo, v_ini, v_fin,
          v_dev, v_ade, round(v_dev - v_ade, 2), p_lista, auth.uid())
  returning id into v_pago;

  update jornadas set pago_id = v_pago
  where trabajador_id = p_trabajador and pago_id is null
    and parte_id in (select id from partes
                      where org_id = v_org and fecha between v_ini and v_fin);

  update adelantos set pago_id = v_pago
  where trabajador_id = p_trabajador and pago_id is null
    and fecha between v_ini and v_fin;

  -- El cambio de periodicidad esperaba a que se cerrara un pago: es ahora.
  update trabajadores
     set payment_period = payment_period_pendiente, payment_period_pendiente = null
   where id = p_trabajador and payment_period_pendiente is not null;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'pago.trabajador', 'trabajador', p_trabajador,
          jsonb_build_object('neto', round(v_dev - v_ade, 2), 'desde', v_ini, 'hasta', v_fin));

  return v_pago;
end $function$;

create or replace function liquidar_vehiculo(p_vehiculo uuid, p_lista uuid default null::uuid, p_estricto boolean default true, p_forzar boolean default false)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org  uuid := mi_org();
  v_ini  date;
  v_fin  date;
  v_dev  numeric(12,2);
  v_ade  numeric(12,2);
  v_pago uuid;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede liquidar';
  end if;
  if not exists (select 1 from vehiculos where id = p_vehiculo and org_id = v_org and activo) then
    raise exception 'Vehiculo no encontrado';
  end if;

  -- Las furgonetas solo tienen ciclo quincenal.
  if p_forzar then
    v_fin := hoy_local();
    v_ini := v_fin;
  else
    v_ini := ciclo_vigente('quincenal');
    v_fin := periodo_fin(v_ini, 'quincenal');
    if hoy_local() <= v_fin then
      raise exception 'El ciclo % — % todavia no ha cerrado', v_ini, v_fin;
    end if;
  end if;

  select least(v_ini,
               (select min(pv.fecha) from plazas_vehiculo pv
                 where pv.vehiculo_id = p_vehiculo and pv.org_id = v_org
                   and pv.pago_id is null and pv.fecha <= v_fin),
               (select min(a.fecha) from adelantos a
                 where a.vehiculo_id = p_vehiculo and a.org_id = v_org
                   and a.pago_id is null and a.fecha <= v_fin))
    into v_ini;

  select coalesce(sum(pv.plazas * pv.tarifa_aplicada), 0) into v_dev
  from plazas_vehiculo pv
  where pv.vehiculo_id = p_vehiculo and pv.org_id = v_org and pv.pago_id is null
    and pv.fecha between v_ini and v_fin;

  select coalesce(sum(a.monto), 0) into v_ade
  from adelantos a
  where a.vehiculo_id = p_vehiculo and a.org_id = v_org and a.pago_id is null
    and a.fecha between v_ini and v_fin;

  if v_dev = 0 and v_ade = 0 then
    if p_estricto then
      raise exception 'No hay nada pendiente de liquidar en el ciclo % — %', v_ini, v_fin;
    end if;
    return null;
  end if;

  insert into pagos (org_id, vehiculo_id, ciclo, periodo_inicio, periodo_fin,
                     total_devengado, total_adelantos, neto, lista_id, pagado_por)
  values (v_org, p_vehiculo, 'quincenal', v_ini, v_fin,
          v_dev, v_ade, round(v_dev - v_ade, 2), p_lista, auth.uid())
  returning id into v_pago;

  update plazas_vehiculo set pago_id = v_pago
  where vehiculo_id = p_vehiculo and org_id = v_org and pago_id is null
    and fecha between v_ini and v_fin;

  update adelantos set pago_id = v_pago
  where vehiculo_id = p_vehiculo and org_id = v_org and pago_id is null
    and fecha between v_ini and v_fin;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'pago.vehiculo', 'vehiculo', p_vehiculo,
          jsonb_build_object('neto', round(v_dev - v_ade, 2), 'desde', v_ini, 'hasta', v_fin));

  return v_pago;
end $function$;

-- --- Listas de pago ----------------------------------------------------------

create or replace function generar_lista(p_tipo tipo_lista, p_ciclo ciclo_pago, p_encargado text, p_ids uuid[])
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org    uuid := mi_org();
  v_lista  uuid;
  v_id     uuid;
  v_ini    date;
  v_fin    date;
  v_monto  numeric(12,2);
  v_nombre text;
  v_pago   uuid;
  v_total  numeric(12,2) := 0;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede generar listas';
  end if;
  if coalesce(array_length(p_ids, 1), 0) = 0 then
    raise exception 'La lista esta vacia';
  end if;

  -- La lista de pago existe para repartir efectivo en mano a traves de un
  -- tercero, y eso es una practica solo quincenal. El mensual se paga por
  -- nomina, persona a persona desde Escanear.
  if p_ciclo <> 'quincenal' then
    raise exception 'La lista de pago solo existe para el ciclo quincenal';
  end if;

  v_ini := ciclo_vigente(p_ciclo);
  v_fin := periodo_fin(v_ini, p_ciclo);

  insert into listas_pago (org_id, tipo, ciclo, periodo_inicio, periodo_fin, encargado, creado_por)
  values (v_org, p_tipo, p_ciclo, v_ini, v_fin, p_encargado, auth.uid())
  returning id into v_lista;

  foreach v_id in array p_ids loop
    if p_tipo = 'empleado' then
      select nombre || ' ' || apellido into v_nombre
      from trabajadores where id = v_id and org_id = v_org;
      v_pago := liquidar_trabajador(v_id, v_lista, false);
    else
      select nombre into v_nombre from vehiculos where id = v_id and org_id = v_org;
      v_pago := liquidar_vehiculo(v_id, v_lista, false);
    end if;

    -- Sin pago no hay nada que repartir: esa persona no entra en la lista.
    if v_pago is not null then
      -- El monto es el que acaba de calcular el servidor, no un saldo global.
      select neto into v_monto from pagos where id = v_pago;
      insert into listas_pago_items (lista_id, trabajador_id, vehiculo_id, nombre, monto, pago_id)
      values (v_lista,
              case when p_tipo = 'empleado' then v_id end,
              case when p_tipo = 'furgoneta' then v_id end,
              coalesce(v_nombre, '—'), v_monto, v_pago);
      v_total := v_total + v_monto;
    end if;
  end loop;

  update listas_pago set total = v_total, estado = 'pagada' where id = v_lista;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'lista.generada', 'lista', v_lista,
          jsonb_build_object('tipo', p_tipo, 'total', v_total, 'desde', v_ini, 'hasta', v_fin));

  return v_lista;
end $function$;

create or replace function cancelar_lista(p_lista uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org     uuid := mi_org();
  v_ciclo   ciclo_pago;
  v_ini     date;
  v_cerrado date;
begin
  if not es_admin() then raise exception 'No autorizado'; end if;

  select ciclo, periodo_inicio into v_ciclo, v_ini
  from listas_pago where id = p_lista and org_id = v_org;
  if v_ciclo is null then
    raise exception 'Lista no encontrada';
  end if;

  -- Devolver a pendiente algo de un ciclo ya confirmado lo haria reaparecer
  -- como abierto. De un ciclo cerrado solo se puede ocultar la lista.
  select case when v_ciclo = 'quincenal' then ultimo_ciclo_q_cerrado else ultimo_ciclo_m_cerrado end
    into v_cerrado
  from ajustes where org_id = v_org;

  if v_cerrado is not null and v_ini <= v_cerrado then
    raise exception 'Ese ciclo ya esta confirmado: la lista solo se puede ocultar';
  end if;

  update jornadas        set pago_id = null where pago_id in (select id from pagos where lista_id = p_lista);
  update adelantos       set pago_id = null where pago_id in (select id from pagos where lista_id = p_lista);
  update plazas_vehiculo set pago_id = null where pago_id in (select id from pagos where lista_id = p_lista);

  update listas_pago_items set pago_id = null where lista_id = p_lista;
  delete from pagos where lista_id = p_lista;

  update listas_pago set estado = 'cancelada', total = 0 where id = p_lista;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id)
  values (v_org, auth.uid(), 'lista.cancelada', 'lista', p_lista);
end $function$;

create or replace function ocultar_lista(p_lista uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_org uuid := mi_org();
begin
  if not es_admin() then raise exception 'No autorizado'; end if;

  update listas_pago set oculta = true where id = p_lista and org_id = v_org;
  if not found then raise exception 'Lista no encontrada'; end if;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id)
  values (v_org, auth.uid(), 'lista.oculta', 'lista', p_lista);
end $function$;

-- --- Bajas: liquidan antes de desactivar -------------------------------------
--
-- Antes solo ponian `activo = false`. Como `v_saldo_*` filtra por `activo` y el
-- front carga trabajadores con `.eq("activo", true)`, lo que se le debiera a
-- esa persona desaparecia de todas las pantallas sin haberse pagado: quedaba
-- una deuda real que no salia en ningun total y que no habia forma de liquidar
-- sin reactivarla a mano por SQL.
--
-- La entidad se conserva marcada como baja: los recibos de `pagos` son lo unico
-- que acredita lo que se le pago, y borrarlos en cascada dejaria las listas sin
-- cuadrar y sin nada que ensenar ante una reclamacion.

create or replace function dar_baja_trabajador(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_org uuid := mi_org();
begin
  if not es_admin() then raise exception 'No autorizado'; end if;
  if not exists (select 1 from trabajadores where id = p_id and org_id = v_org and activo) then
    raise exception 'Trabajador no encontrado';
  end if;

  -- Liquidacion forzada: todo lo pendiente, sin importar de que ciclo venga.
  perform liquidar_trabajador(p_id, null, false, true);

  update trabajadores set activo = false, baja_at = now()
  where id = p_id and org_id = v_org;
  update pines_encargado set activo = false where trabajador_id = p_id;
  update perfiles set activo = false where trabajador_id = p_id;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id)
  values (v_org, auth.uid(), 'trabajador.baja', 'trabajador', p_id);
end $function$;

create or replace function dar_baja_vehiculo(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_org uuid := mi_org();
begin
  if not es_admin() then raise exception 'No autorizado'; end if;
  if not exists (select 1 from vehiculos where id = p_id and org_id = v_org and activo) then
    raise exception 'Vehiculo no encontrado';
  end if;

  perform liquidar_vehiculo(p_id, null, false, true);

  update vehiculos set activo = false, baja_at = now()
  where id = p_id and org_id = v_org;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id)
  values (v_org, auth.uid(), 'vehiculo.baja', 'vehiculo', p_id);
end $function$;

-- --- El cambio de periodicidad se difiere al proximo pago --------------------
--
-- Cambiar a alguien de quincenal a mensual a mitad de ciclo cambia a que bloque
-- pertenece el trabajo YA registrado, asi que el rango que se le liquidaria
-- dejaria de cuadrar con lo que se le habia ido acumulando. Como trigger y no
-- en la pantalla: asi da igual por donde entre el UPDATE.

create or replace function diferir_cambio_periodicidad()
 returns trigger
 language plpgsql
as $function$
begin
  -- El propio pago es quien aplica el cambio, y ese UPDATE deja `pendiente` a
  -- null: eso se deja pasar tal cual.
  if old.payment_period_pendiente is not null and new.payment_period_pendiente is null then
    return new;
  end if;

  if new.payment_period is distinct from old.payment_period then
    new.payment_period_pendiente := new.payment_period;
    new.payment_period           := old.payment_period;
  end if;
  return new;
end $function$;

create or replace trigger trg_diferir_cambio_periodicidad
  before update on trabajadores
  for each row execute function diferir_cambio_periodicidad();

-- --- Siembra del candado para las organizaciones que ya existian -------------
-- El ultimo ciclo cerrado pasa a ser el anterior al bloque mas antiguo que
-- todavia tenga algo sin liquidar; si no hay nada pendiente, el anterior al de
-- hoy. Asi el primer ciclo que el sistema pide cobrar es el correcto y no se
-- salta trabajo viejo.
update ajustes a set
  ultimo_ciclo_q_cerrado = coalesce(a.ultimo_ciclo_q_cerrado, periodo_anterior(periodo_inicio(
    coalesce((select min(f) from (
      select min(v.fecha) as f from v_jornadas_detalle v
        join trabajadores t on t.id = v.trabajador_id
       where t.org_id = a.org_id and t.payment_period = 'quincenal' and v.pago_id is null
      union all
      select min(ad.fecha) from adelantos ad
        join trabajadores t on t.id = ad.trabajador_id
       where t.org_id = a.org_id and t.payment_period = 'quincenal' and ad.pago_id is null
      union all
      select min(pv.fecha) from plazas_vehiculo pv
       where pv.org_id = a.org_id and pv.pago_id is null
      union all
      select min(ad.fecha) from adelantos ad
       where ad.org_id = a.org_id and ad.vehiculo_id is not null and ad.pago_id is null
    ) x), hoy_local()), 'quincenal'), 'quincenal')),
  ultimo_ciclo_m_cerrado = coalesce(a.ultimo_ciclo_m_cerrado, periodo_anterior(periodo_inicio(
    coalesce((select min(f) from (
      select min(v.fecha) as f from v_jornadas_detalle v
        join trabajadores t on t.id = v.trabajador_id
       where t.org_id = a.org_id and t.payment_period = 'mensual' and v.pago_id is null
      union all
      select min(ad.fecha) from adelantos ad
        join trabajadores t on t.id = ad.trabajador_id
       where t.org_id = a.org_id and t.payment_period = 'mensual' and ad.pago_id is null
    ) x), hoy_local()), 'mensual'), 'mensual'));

grant execute on function periodo_anterior(date, ciclo_pago) to anon, authenticated, service_role;
grant execute on function crear_organizacion(text, text, numeric, numeric) to anon, authenticated, service_role;
grant execute on function ciclo_vigente(ciclo_pago) to anon, authenticated, service_role;
grant execute on function siguiente_periodo(date, ciclo_pago) to anon, authenticated, service_role;
grant execute on function periodos_activos() to anon, authenticated, service_role;
grant execute on function confirmar_ciclo(ciclo_pago) to anon, authenticated, service_role;
grant execute on function ocultar_lista(uuid) to anon, authenticated, service_role;
grant execute on function liquidar_trabajador(uuid, uuid, boolean, boolean) to anon, authenticated, service_role;
grant execute on function liquidar_vehiculo(uuid, uuid, boolean, boolean) to anon, authenticated, service_role;

notify pgrst, 'reload schema';
