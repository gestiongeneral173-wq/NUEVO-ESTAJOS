-- ============================================================================
-- 0022 · El temporal ocupa plaza, y la furgoneta cobra por ella
-- ============================================================================
--
-- Hasta ahora la furgoneta facturaba `tarifa_plaza x jornadas`: los temporales
-- iban a bordo pero no contaban para nadie. Ocupan sitio como cualquiera, asi
-- que ocupan plaza y se pagan.
--
--   1. `enviar_parte` cuenta jornadas + temporales al escribir las plazas.
--   2. Un trigger recuenta cuando se agrega o se borra un temporal, que es
--      como Central corrige un error. El borrado se hace con un DELETE directo
--      desde el navegador, sin pasar por ninguna funcion, asi que el recuento
--      tiene que vivir en la tabla — la misma enfermedad que 0019 curo para
--      las jornadas.
--   3. `borrar_jornadas` recontaba solo jornadas: borrar a un empleado se
--      llevaba por delante las plazas de los temporales del mismo parte.
--   4. Los partes ya enviados y sin pagar se recalculan al final.
--
-- Lo que NO cambia: el limite de plazas de la furgoneta se sigue comprobando
-- contra el equipo en nomina. `plazas_totales` es informativo — lo que importa
-- es el coste por plaza, no si caben ocho o once.
-- Tampoco cambia lo del temporal: la app sigue sin pagarle a el. Lo que se
-- paga es el asiento, y el asiento es de la furgoneta.

-- ============================================================================
-- 1 · enviar_parte: las plazas son el equipo entero
-- ============================================================================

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
  v_ocupadas   int;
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

  -- El limite se mide contra el equipo en nomina, no contra el equipo entero:
  -- los temporales van y vienen y no van a bloquear un parte por un asiento.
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

  -- Lo que se factura: quien iba dentro, en nomina o no. Se cuenta contra la
  -- tabla y no contra el jsonb porque los temporales sin horas ni destajo se
  -- descartan arriba, y un duplicado en jornadas lo descarta el `on conflict`.
  select (select count(*) from jornadas   j where j.parte_id = v_parte and not j.oculta)
       + (select count(*) from temporales t where t.parte_id = v_parte)
    into v_ocupadas;

  insert into plazas_vehiculo (org_id, vehiculo_id, parte_id, fecha, plazas, tarifa_aplicada)
  values (v_org, p_vehiculo, v_parte, p_fecha, v_ocupadas, v_tarifa_pl)
  on conflict (vehiculo_id, fecha) do update
    set plazas   = excluded.plazas,
        parte_id = excluded.parte_id
    where not plazas_vehiculo.editada_manual and plazas_vehiculo.pago_id is null;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'parte.enviado', 'parte', v_parte,
          jsonb_build_object('fecha', p_fecha, 'vehiculo', p_vehiculo, 'equipo', v_equipo,
                             'plazas', v_ocupadas, 'encargado_a_bordo', v_encargado));

  return v_parte;
end $function$;

-- ============================================================================
-- 2 · Agregar o quitar un temporal recuenta el dia de esa furgoneta
-- ============================================================================
--
-- Se busca la fila por vehiculo+fecha, no por `parte_id`: las plazas que
-- Central escribe a mano pueden no tener parte detras. Y no se toca lo pagado
-- ni lo ajustado a mano, que es la guarda de siempre.

create or replace function recontar_plazas_del_parte()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_parte uuid := coalesce(new.parte_id, old.parte_id);
  v_quedan int;
begin
  select (select count(*) from jornadas   j where j.parte_id = v_parte and not j.oculta)
       + (select count(*) from temporales t where t.parte_id = v_parte)
    into v_quedan;

  if v_quedan = 0 then
    -- `plazas` tiene un check de > 0 desde 0013: un dia a cero no se escribe,
    -- se borra. Es la misma regla que `borrar_jornadas` — un dia sin nadie
    -- dentro no es un dia de cero euros, es que la furgoneta no salio.
    delete from plazas_vehiculo pv
     using partes p
     where p.id = v_parte
       and pv.vehiculo_id = p.vehiculo_id
       and pv.fecha       = p.fecha
       and pv.pago_id is null
       and not pv.editada_manual;
  else
    update plazas_vehiculo pv
       set plazas = v_quedan
      from partes p
     where p.id = v_parte
       and pv.vehiculo_id = p.vehiculo_id
       and pv.fecha       = p.fecha
       and pv.pago_id is null
       and not pv.editada_manual;
  end if;
  return null;
end $function$;

create or replace trigger trg_recontar_plazas
  after insert or delete on temporales
  for each row execute function recontar_plazas_del_parte();

-- ============================================================================
-- 3 · borrar_jornadas: al recontar, los temporales siguen a bordo
-- ============================================================================
--
-- Solo cambia `plazas = r.quedan` por `r.quedan + r.quedan_temp`. Sin esto,
-- borrar a un empleado del parte le quitaba a la furgoneta tambien las plazas
-- de los temporales, que ahi siguen.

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
           (select count(*) from jornadas j
              where j.parte_id = p.id and not j.oculta)  as quedan,
           (select count(*) from jornadas j
              where j.parte_id = p.id)                   as quedan_total,
           (select count(*) from temporales t
              where t.parte_id = p.id)                   as quedan_temp
    from partes p
    where p.id = any(v_partes) and p.vehiculo_id is not null
  loop
    if r.quedan = 0 then
      -- Un dia sin nadie en nomina a bordo no es un dia de cero euros: es que
      -- no salio. Los temporales que queden sueltos no sostienen el dia solos.
      delete from plazas_vehiculo
       where vehiculo_id = r.vehiculo_id and fecha = r.fecha
         and pago_id is null and not editada_manual;

      -- Y si no queda NADA (ni jornadas ocultas respaldando un pago, ni
      -- temporales), el parte tampoco pinta nada: se va, y el encargado
      -- puede volver a mandar esa furgoneta ese dia.
      if r.quedan_total = 0 and r.quedan_temp = 0 then
        delete from partes where id = r.parte_id and org_id = v_org;
      end if;
    else
      update plazas_vehiculo
         set plazas = r.quedan + r.quedan_temp
       where vehiculo_id = r.vehiculo_id and fecha = r.fecha
         and pago_id is null and not editada_manual;
    end if;
  end loop;

  insert into auditoria (org_id, user_id, accion, entidad, detalle)
  values (v_org, auth.uid(), 'jornadas.borradas', 'jornada',
          jsonb_build_object('borradas', v_borr, 'ocultadas', v_ocul, 'ids', p_ids));

  return query select v_borr, v_ocul;
end $function$;

-- ============================================================================
-- 4 · Los partes ya enviados
-- ============================================================================
--
-- Todavia no se ha pagado ninguna furgoneta con la regla nueva, asi que lo
-- pendiente se corrige para que ensene el importe real. Lo liquidado
-- (`pago_id`) y lo que Central ajusto a mano se quedan como estan: uno porque
-- ya es historia y lo prohibe `proteger_liquidado`, el otro porque alguien
-- decidio ese numero a proposito.

update plazas_vehiculo pv
   set plazas = (select count(*) from jornadas   j where j.parte_id = p.id and not j.oculta)
              + (select count(*) from temporales t where t.parte_id = p.id)
  from partes p
 where p.vehiculo_id = pv.vehiculo_id
   and p.fecha       = pv.fecha
   and pv.pago_id is null
   and not pv.editada_manual
   and exists (select 1 from temporales t where t.parte_id = p.id);

notify pgrst, 'reload schema';
