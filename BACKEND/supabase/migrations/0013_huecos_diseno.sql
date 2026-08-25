-- Los huecos que quedaban de "Explicacion del diseño.md", mas los dos que
-- salieron al construir los ciclos (neto negativo y fecha del adelanto).

-- --- 1. Una jornada no puede no valer nada -----------------------------------
--
-- «Pueden tener valor 0 individualmente, pero nunca los dos al mismo tiempo.»
-- Los dos CHECK eran independientes y ambos admitian cero, asi que se podia
-- guardar una jornada que no vale nada y no significa nada.
--
-- `not valid`: no revisa lo que ya hay (una fila vieja a cero no deberia
-- impedir la migracion) pero si todo lo que entre a partir de ahora.

alter table jornadas   drop constraint if exists jornadas_algo_que_pagar;
alter table jornadas   add  constraint jornadas_algo_que_pagar
  check (horas > 0 or destajo > 0) not valid;

alter table temporales drop constraint if exists temporales_algo_que_pagar;
alter table temporales add  constraint temporales_algo_que_pagar
  check (horas > 0 or destajo > 0) not valid;

-- --- 2. Un dia de furgoneta tampoco ------------------------------------------
--
-- «plazas_ocupadas > 0 y < 100.» El CHECK solo pedia >= 0.

alter table plazas_vehiculo drop constraint if exists plazas_vehiculo_plazas_check;
alter table plazas_vehiculo drop constraint if exists plazas_vehiculo_plazas_rango;
alter table plazas_vehiculo add  constraint plazas_vehiculo_plazas_rango
  check (plazas > 0 and plazas < 100) not valid;

-- Poner un dia a cero plazas ya no es un valor, es decir "ese dia no salio":
-- se borra la fila en vez de guardar un dia que vale 0,00 €.
create or replace function editar_plazas_dia(p_id uuid, p_plazas integer)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if not es_admin() then raise exception 'No autorizado'; end if;
  if p_plazas >= 100 then
    raise exception 'Una furgoneta no puede llevar % plazas', p_plazas;
  end if;

  if p_plazas <= 0 then
    delete from plazas_vehiculo where id = p_id and org_id = mi_org() and pago_id is null;
  else
    update plazas_vehiculo
    set plazas = p_plazas, editada_manual = true
    where id = p_id and org_id = mi_org() and pago_id is null;
  end if;

  if not found then
    raise exception 'El dia no existe o ya esta liquidado';
  end if;
end $function$;

-- --- 3. `dia_corte_mensual` no hacia nada, y ahora ademas sobra --------------
--
-- Existia en `ajustes` con valor 1 y no lo leia nadie: el dia 1 estaba escrito
-- a mano dentro de `periodo_inicio()`. El diseño pedia "que haga algo", pero al
-- decidirse que el ciclo mensual es el mes natural completo, un dia de corte
-- configurable contradice el modelo en vez de completarlo. Se quita.

alter table ajustes drop column if exists dia_corte_mensual;

-- --- 4. La correccion retroactiva del destajo diferido -----------------------
--
-- «El encargado puede volver a un dia pasado y editar horas o destajo, solo si
-- ese campo especifico sigue en 0.» Es el caso del destajo con precio diferido:
-- se apunta 0 porque todavia no se sabe cuanto vale, y se rellena despues.
--
-- Sustituye al rechazo plano que puso 0011. Es mas util y sigue cerrando el
-- fallo de la medianoche: no borra nada, no da de alta a nadie nuevo y no pisa
-- ningun valor que ya sea distinto de cero, asi que el parte de hoy enviado con
-- la fecha de ayer no puede corromper el de ayer.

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
  v_corregidas int := 0;
  v_tocadas    int;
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

  select id into v_parte from partes
  where org_id = v_org and fecha = p_fecha and vehiculo_id = p_vehiculo and enviado_at is not null;

  -- --- Correccion retroactiva: solo rellenar lo que sigue en cero -----------
  if v_parte is not null and p_fecha < hoy_local() and not es_admin() then
    for r in select * from jsonb_array_elements(p_jornadas) loop
      update jornadas
      set horas = case when horas = 0 and coalesce((r->>'horas')::numeric, 0) > 0
                       then (r->>'horas')::numeric else horas end,
          destajo = case when destajo = 0 and coalesce((r->>'destajo')::numeric, 0) > 0
                         then (r->>'destajo')::numeric else destajo end
      where parte_id = v_parte
        and trabajador_id = (r->>'trabajador_id')::uuid
        and pago_id is null
        and (   (horas = 0   and coalesce((r->>'horas')::numeric, 0) > 0)
             or (destajo = 0 and coalesce((r->>'destajo')::numeric, 0) > 0));
      get diagnostics v_tocadas = row_count;
      v_corregidas := v_corregidas + v_tocadas;
    end loop;

    if v_corregidas = 0 then
      raise exception 'El parte del % ya se cerro a medianoche. Solo se pueden rellenar horas o destajo que sigan en cero; para lo demas avisa a Central.', p_fecha;
    end if;

    insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
    values (v_org, auth.uid(), 'parte.corregido', 'parte', v_parte,
            jsonb_build_object('fecha', p_fecha, 'lineas', v_corregidas));
    return v_parte;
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

-- --- 5. La purga automatica a los 60 dias -----------------------------------
--
-- El diseño la repite en nueve tablas: lo liquidado se borra a los 60 dias. No
-- habia nada de eso, y la base crece para siempre.
--
-- CON UNA SALVEDAD DELIBERADA: tal como esta escrita la regla, borraria tambien
-- los recibos de pago, y eso choca de frente con conservar el historico de
-- nomina. Se purgan las lineas de detalle (jornadas, adelantos, dias de
-- furgoneta) que ya estan resumidas dentro de su pago, y `pagos` NO se toca
-- nunca. El efecto secundario aceptado: el desglose dia a dia de un pago de
-- hace mas de 60 dias deja de poder consultarse; el importe, el rango y a quien
-- se le pago siguen ahi.

-- `proteger_liquidado` impide borrar lo que lleva pago_id, que es justo lo que
-- la purga tiene que borrar. La marca de sesion la pone solo la funcion de
-- purga, que es SECURITY DEFINER: por PostgREST no hay forma de ejecutar un SET
-- suelto.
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

  -- Un UPDATE que solo mueve `pago_id` es justo lo que hacen liquidar_*,
  -- anular_pago y cancelar_lista: eso si se deja pasar.
  if old.pago_id is not null and new.pago_id is not distinct from old.pago_id then
    raise exception 'No se puede modificar algo ya liquidado. Anula el pago primero.';
  end if;
  return new;
end $function$;

create or replace function purgar_liquidados(p_dias integer default 60)
 returns integer
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_corte timestamptz := now() - make_interval(days => greatest(p_dias, 1));
  v_total int := 0;
  v_n     int;
begin
  perform set_config('estajos.purga', 'on', true);   -- true = solo esta transaccion

  delete from jornadas j using pagos p
   where j.pago_id = p.id and p.pagado_at < v_corte;
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  delete from adelantos a using pagos p
   where a.pago_id = p.id and p.pagado_at < v_corte;
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  delete from plazas_vehiculo pv using pagos p
   where pv.pago_id = p.id and p.pagado_at < v_corte;
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  -- Los temporales no se pagan por nomina: se van por fecha del parte.
  delete from temporales t using partes pa
   where t.parte_id = pa.id and pa.fecha < (v_corte::date);
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  -- Los partes que se quedaron sin nada colgando no pintan nada.
  delete from partes pa
   where pa.fecha < (v_corte::date)
     and not exists (select 1 from jornadas j where j.parte_id = pa.id)
     and not exists (select 1 from temporales t where t.parte_id = pa.id)
     and not exists (select 1 from plazas_vehiculo pv where pv.parte_id = pa.id);
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  insert into auditoria (org_id, accion, entidad, detalle)
  values (null, 'purga.liquidados', 'sistema',
          jsonb_build_object('dias', p_dias, 'filas', v_total));

  return v_total;
end $function$;

-- --- 6. Los temporales se borran solos ---------------------------------------
--
-- La pantalla lo prometia y no era verdad. Se van los de dias anteriores: los
-- de hoy siguen a la vista hasta que pase el dia.
create or replace function borrar_temporales_pasados()
 returns integer
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_n int;
begin
  delete from temporales t using partes pa
   where t.parte_id = pa.id and pa.fecha < hoy_local();
  get diagnostics v_n = row_count;

  if v_n > 0 then
    insert into auditoria (org_id, accion, entidad, detalle)
    values (null, 'purga.temporales', 'sistema', jsonb_build_object('filas', v_n));
  end if;
  return v_n;
end $function$;

-- Las dos tareas nocturnas. `pg_cron` no existe en un Postgres pelado (el
-- contenedor de `db-test.sh`), asi que si no esta se avisa y se sigue: las
-- funciones quedan igual y se pueden llamar a mano.
do $$
begin
  create extension if not exists pg_cron;

  perform cron.unschedule('estajos-temporales');
  perform cron.unschedule('estajos-purga');
exception when others then
  null;   -- ni la extension ni las tareas previas: se intenta programar abajo
end $$;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    -- 01:00 y 03:00 en Europe/Madrid son 23:00 y 01:00 UTC en verano. pg_cron
    -- va en UTC; una hora arriba o abajo da igual para una tarea de limpieza.
    perform cron.schedule('estajos-temporales', '0 0 * * *', 'select borrar_temporales_pasados()');
    perform cron.schedule('estajos-purga',      '0 2 * * *', 'select purgar_liquidados(60)');
  else
    raise notice 'pg_cron no disponible: purgar_liquidados() y borrar_temporales_pasados() quedan sin programar.';
  end if;
end $$;

-- --- 7. La baja de una furgoneta que aun debe jornadas -----------------------
--
-- El diseño pide bloquearla. La furgoneta ya se liquida sola al darla de baja
-- (0012), pero las jornadas de los EMPLEADOS que iban en ella pueden seguir sin
-- pagar, y retirar la furgoneta deja esos partes huerfanos de vehiculo.
drop function if exists dar_baja_vehiculo(uuid);
create or replace function dar_baja_vehiculo(p_id uuid, p_forzar boolean default false)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org uuid := mi_org();
  v_pend int;
begin
  if not es_admin() then raise exception 'No autorizado'; end if;
  if not exists (select 1 from vehiculos where id = p_id and org_id = v_org and activo) then
    raise exception 'Vehiculo no encontrado';
  end if;

  if not p_forzar then
    select count(*) into v_pend
    from jornadas j join partes pa on pa.id = j.parte_id
    where pa.vehiculo_id = p_id and pa.org_id = v_org and j.pago_id is null;

    if v_pend > 0 then
      raise exception 'Esa furgoneta tiene % jornadas de empleados sin liquidar', v_pend
        using errcode = 'P0001', hint = 'forzar';
    end if;
  end if;

  perform liquidar_vehiculo(p_id, null, false, true);

  update vehiculos set activo = false, baja_at = now()
  where id = p_id and org_id = v_org;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'vehiculo.baja', 'vehiculo', p_id,
          jsonb_build_object('forzada', p_forzar));
end $function$;

-- --- 8. El neto negativo ya no borra la deuda --------------------------------
--
-- Si los adelantos superaban lo devengado, se escribia un `neto` negativo y se
-- marcaba TODO como pagado: lo que sobraba de adelanto desaparecia. Ahora el
-- pago queda en cero (no se entrega nada) y el sobrante vuelve como adelanto
-- vivo del ciclo siguiente, que es como funciona una nomina de verdad.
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
  v_neto  numeric(12,2);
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
    -- fecha futura (enviar_parte las rechaza y el adelanto se limita a hoy).
    v_fin := hoy_local();
    v_ini := v_fin;
  else
    v_ini := ciclo_vigente(v_ciclo);
    v_fin := periodo_fin(v_ini, v_ciclo);
    if hoy_local() <= v_fin then
      raise exception 'El ciclo % — % todavia no ha cerrado', v_ini, v_fin;
    end if;
  end if;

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

  v_neto := round(v_dev - v_ade, 2);

  insert into pagos (org_id, trabajador_id, ciclo, periodo_inicio, periodo_fin,
                     total_devengado, total_adelantos, neto, lista_id, pagado_por)
  values (v_org, p_trabajador, v_ciclo, v_ini, v_fin,
          v_dev, v_ade, greatest(v_neto, 0), p_lista, auth.uid())
  returning id into v_pago;

  update jornadas set pago_id = v_pago
  where trabajador_id = p_trabajador and pago_id is null
    and parte_id in (select id from partes
                      where org_id = v_org and fecha between v_ini and v_fin);

  update adelantos set pago_id = v_pago
  where trabajador_id = p_trabajador and pago_id is null
    and fecha between v_ini and v_fin;

  -- Se adelanto mas de lo que llego a trabajar: el sobrante no se pierde, se
  -- queda como adelanto pendiente del ciclo siguiente.
  if v_neto < 0 then
    insert into adelantos (org_id, trabajador_id, monto, fecha, concepto, creado_por)
    values (v_org, p_trabajador, -v_neto, v_fin + 1,
            'Sobrante de adelantos del ciclo ' || v_ini || ' — ' || v_fin, auth.uid());
  end if;

  -- El cambio de periodicidad esperaba a que se cerrara un pago: es ahora.
  update trabajadores
     set payment_period = payment_period_pendiente, payment_period_pendiente = null
   where id = p_trabajador and payment_period_pendiente is not null;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'pago.trabajador', 'trabajador', p_trabajador,
          jsonb_build_object('neto', greatest(v_neto, 0), 'desde', v_ini, 'hasta', v_fin,
                             'sobrante', case when v_neto < 0 then -v_neto else 0 end));

  return v_pago;
end $function$;

grant execute on function purgar_liquidados(integer) to service_role;
grant execute on function borrar_temporales_pasados() to service_role;
grant execute on function dar_baja_vehiculo(uuid, boolean) to anon, authenticated, service_role;

notify pgrst, 'reload schema';
