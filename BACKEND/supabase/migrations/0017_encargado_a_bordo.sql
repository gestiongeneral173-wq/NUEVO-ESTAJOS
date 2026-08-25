-- El encargado deja de ser "quien entro con el PIN" y pasa a ser un rol que se
-- marca a mano, como el de chofer.
--
-- Hasta ahora `partes.encargado_id` significaba dos cosas a la vez:
--   1. quien registro el parte (la sesion del PIN), y
--   2. quien iba de encargado en esa furgoneta.
--
-- Eran lo mismo porque la base lo tomaba de la sesion, sin preguntar. En cuanto
-- el encargado a bordo se elige a mano —y puede no haberlo— las dos cosas se
-- separan, y hay que separarlas de verdad: la propiedad del parte (quien puede
-- acompletarlo) es de QUIEN LO REGISTRO, no de quien lleve la insignia.
--
--   · `partes.registrado_por`  -> la sesion del PIN. Es la propiedad.
--   · `partes.encargado_id`    -> el encargado a bordo. Opcional, elegido.

-- --- 1. La columna que faltaba -----------------------------------------------
--
-- Para todo lo ya registrado las dos cosas eran la misma, asi que el relleno es
-- exacto: no hay parte antiguo que cambie de dueño.

alter table partes add column if not exists registrado_por uuid
  references trabajadores(id) on delete set null;

update partes set registrado_por = encargado_id
where registrado_por is null and encargado_id is not null;

create index if not exists partes_registrado_idx on partes (org_id, registrado_por);

comment on column partes.registrado_por is
  'Encargado que envio el parte desde campo. Es quien puede acompletarlo.';
comment on column partes.encargado_id is
  'Encargado a bordo de la furgoneta ese dia. Opcional: puede no haberlo.';

-- --- 2. La vista lleva las dos -----------------------------------------------
--
-- Central agrupa el reporte diario por esta columna. Tiene que seguir
-- agrupando por quien registro, o cada furgoneta sin encargado a bordo caeria
-- en el mismo monton de "sin asignar".

-- Entre `if` a proposito. `create or replace view` solo deja AÑADIR columnas
-- por el final, y 0019 le añade tres mas encima de esta version. Al repasar el
-- lote entero — que es como se sube un cambio en este proyecto — este bloque
-- se encontraba la vista de 0019 e intentaba dejarla en la de 0017: eso es
-- quitar columnas, y Postgres corta con `42P16: cannot drop columns from view`.
-- Soltar la vista tampoco vale: arrastraria a v_saldo_trabajador y
-- v_saldo_vehiculo, que cuelgan de ella.
--
-- Si `registrado_por` ya esta, esta migracion no tiene nada que hacer.
do $mig0017$
begin
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public'
                   and table_name   = 'v_jornadas_detalle'
                   and column_name  = 'registrado_por') then
    execute $vista$
      create or replace view v_jornadas_detalle as
      select
        j.id, j.org_id, j.parte_id, j.trabajador_id, j.rol, j.horas, j.destajo,
        j.tarifa_hora, j.origen, j.pago_id,
        p.fecha, p.vehiculo_id, p.encargado_id,
        round((j.horas * j.tarifa_hora) + j.destajo, 2) as total,
        p.registrado_por
      from jornadas j
      join partes p on p.id = j.parte_id
    $vista$;
    execute 'alter view v_jornadas_detalle set (security_invoker = on)';
  end if;
end $mig0017$;

-- --- 3. RLS: el parte es de quien lo registra --------------------------------
--
-- Las dos politicas exigian `encargado_id = mi_trabajador()`. Con el encargado
-- a bordo opcional eso es falso: un parte sin encargado tiene la columna a
-- null, y uno con encargado ajeno la tiene con el id de otro.

drop policy if exists partes_encargado_inserta  on partes;
drop policy if exists partes_encargado_actualiza on partes;

create policy partes_encargado_inserta on partes for insert to authenticated
  with check (
    org_id = mi_org() and mi_rol() = 'encargado' and
    registrado_por = mi_trabajador() and vehiculo_id is not null and
    fecha <= current_date
  );
create policy partes_encargado_actualiza on partes for update to authenticated
  using (
    org_id = mi_org() and mi_rol() = 'encargado' and
    registrado_por = mi_trabajador() and vehiculo_id is not null
  )
  with check (registrado_por = mi_trabajador() and vehiculo_id is not null);

-- --- 4. `enviar_parte`: los roles viajan con las personas --------------------
--
-- El encargado a bordo no lleva parametro propio: viaja dentro de `p_jornadas`
-- con `es_encargado: true`, igual que el chofer viaja con `rol: 'chofer'`. Asi
-- la firma no cambia (PostgREST no se queda con dos versiones de la funcion) y
-- la misma persona puede ser encargado y chofer, que es como estaba.
--
-- De paso se comprueban las dos reglas que antes no comprobaba nadie: un solo
-- chofer y un solo encargado por furgoneta.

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

  select id, registrado_por into v_parte, v_duenno from partes
  where org_id = v_org and fecha = p_fecha and vehiculo_id = p_vehiculo and enviado_at is not null;

  -- Un parte enviado no se rehace desde campo.
  if v_parte is not null and not es_admin() then
    if v_duenno is distinct from v_registra then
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

  -- Un solo chofer, y el que dice la cabecera.
  -- `e` y no `r`: `r` ya es la variable del bucle de mas abajo, y dentro de una
  -- consulta plpgsql no distingue el alias de la variable.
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

  -- Un encargado a bordo como mucho. Puede no haber ninguno.
  select array_agg((e->>'trabajador_id')::uuid) into v_encargados
  from jsonb_array_elements(p_jornadas) e
  where coalesce((e->>'es_encargado')::boolean, false);
  if coalesce(array_length(v_encargados, 1), 0) > 1 then
    raise exception 'Solo puede ir un encargado por furgoneta, y este parte lleva %',
      array_length(v_encargados, 1);
  end if;
  v_encargado := v_encargados[1];

  -- Una jornada tiene que valer algo: o horas, o destajo.
  for r in select * from jsonb_array_elements(p_jornadas) loop
    if coalesce((r->>'horas')::numeric, 0) <= 0 and coalesce((r->>'destajo')::numeric, 0) <= 0 then
      raise exception 'Hay alguien en el parte sin horas ni destajo: quitalo o ponle lo que le toca';
    end if;
  end loop;

  insert into partes (org_id, fecha, vehiculo_id, encargado_id, registrado_por, chofer_id, enviado_at, creado_por)
  values (v_org, p_fecha, p_vehiculo, v_encargado, v_registra, p_chofer, now(), auth.uid())
  on conflict (org_id, fecha, vehiculo_id) where vehiculo_id is not null
  do update set enviado_at = now(),
                chofer_id  = excluded.chofer_id,
                -- Sin coalesce: "no hay encargado a bordo" es una respuesta,
                -- no un hueco que haya que rellenar con la de antes.
                encargado_id = excluded.encargado_id,
                registrado_por = coalesce(excluded.registrado_por, partes.registrado_por)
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
          jsonb_build_object('fecha', p_fecha, 'vehiculo', p_vehiculo, 'equipo', v_equipo,
                             'encargado_a_bordo', v_encargado));

  return v_parte;
end $function$;

-- --- 5. `completar_jornada`: la propiedad tambien cambia de columna ----------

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

  select id, registrado_por into v_parte, v_duenno
  from partes
  where org_id = v_org and fecha = p_fecha and vehiculo_id = p_vehiculo
    and enviado_at is not null;

  if v_parte is null then
    raise exception 'Esa furgoneta no tiene parte del %', p_fecha;
  end if;

  -- El parte es de quien lo registro, lleve o no la insignia de encargado.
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
