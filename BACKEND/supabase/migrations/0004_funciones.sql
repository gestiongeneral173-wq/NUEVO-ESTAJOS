-- Funciones. Transcritas tal cual de AUDITORIA/AUDITORIA SUPABASE RESPONSE
-- (pg_get_functiondef sobre el proyecto real), en orden de dependencia.

-- --- Identidad de sesión -----------------------------------------------

create or replace function mi_org()
 returns uuid
 language sql
 stable security definer
 set search_path to 'public'
as $function$ select org_id from perfiles where user_id = auth.uid() and activo $function$;

create or replace function mi_rol()
 returns rol_usuario
 language sql
 stable security definer
 set search_path to 'public'
as $function$ select rol from perfiles where user_id = auth.uid() and activo $function$;

create or replace function mi_trabajador()
 returns uuid
 language sql
 stable security definer
 set search_path to 'public'
as $function$ select trabajador_id from perfiles where user_id = auth.uid() and activo $function$;

create or replace function es_admin()
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$ select coalesce((select rol = 'admin' from perfiles where user_id = auth.uid() and activo), false) $function$;

-- --- Periodos de pago ----------------------------------------------------

create or replace function periodo_inicio(f date, c ciclo_pago)
 returns date
 language sql
 immutable
as $function$
  select case
    when c = 'mensual' then date_trunc('month', f)::date
    when extract(day from f) <= 15 then date_trunc('month', f)::date
    else (date_trunc('month', f) + interval '15 days')::date
  end
$function$;

create or replace function periodo_fin(f date, c ciclo_pago)
 returns date
 language sql
 immutable
as $function$
  select case
    when c = 'mensual' then (date_trunc('month', f) + interval '1 month - 1 day')::date
    when extract(day from f) <= 15 then (date_trunc('month', f) + interval '14 days')::date
    else (date_trunc('month', f) + interval '1 month - 1 day')::date
  end
$function$;

create or replace function periodos_activos()
 returns table(ciclo ciclo_pago, inicio date, fin date)
 language sql
 stable
as $function$
  select c, periodo_inicio(current_date, c), periodo_fin(current_date, c)
  from unnest(array['quincenal', 'mensual']::ciclo_pago[]) as c
$function$;

-- --- Triggers de fila ------------------------------------------------------

create or replace function fijar_org()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  -- Solo cuando hay sesion de usuario. Los procesos administrativos
  -- (semilla, migraciones, service_role) fijan el org_id explicitamente.
  if auth.uid() is not null then
    new.org_id := mi_org();
  end if;
  return new;
end $function$;

create or replace function sincronizar_encargado()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if old.es_encargado and not new.es_encargado then
    update pines_encargado set activo = false where trabajador_id = new.id and activo;
    update perfiles set activo = false where trabajador_id = new.id;
  end if;
  return new;
end $function$;

create or replace function rls_auto_enable()
 returns event_trigger
 language plpgsql
 security definer
 set search_path to 'pg_catalog'
as $function$
DECLARE
  cmd record;
BEGIN
  FOR cmd IN
    SELECT *
    FROM pg_event_trigger_ddl_commands()
    WHERE command_tag IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
      AND object_type IN ('table','partitioned table')
  LOOP
     IF cmd.schema_name IS NOT NULL AND cmd.schema_name IN ('public') AND cmd.schema_name NOT IN ('pg_catalog','information_schema') AND cmd.schema_name NOT LIKE 'pg_toast%' AND cmd.schema_name NOT LIKE 'pg_temp%' THEN
      BEGIN
        EXECUTE format('alter table if exists %s enable row level security', cmd.object_identity);
        RAISE LOG 'rls_auto_enable: enabled RLS on %', cmd.object_identity;
      EXCEPTION
        WHEN OTHERS THEN
          RAISE LOG 'rls_auto_enable: failed to enable RLS on %', cmd.object_identity;
      END;
     ELSE
        RAISE LOG 'rls_auto_enable: skip % (either system schema or not in enforced list: %.)', cmd.object_identity, cmd.schema_name;
     END IF;
  END LOOP;
END;
$function$;

-- --- PINes de encargado ----------------------------------------------------

create or replace function pines_activos()
 returns table(trabajador_id uuid, nombre text, ultimos text, expira_at timestamptz)
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select pe.trabajador_id,
         (t.nombre || ' ' || t.apellido) as nombre,
         pe.pin_ultimos,
         pe.expira_at
  from pines_encargado pe
  join trabajadores t on t.id = pe.trabajador_id
  where pe.activo and pe.expira_at > now()
    and pe.org_id = mi_org() and es_admin()
  order by t.nombre
$function$;

-- v2: la original (un solo argumento) tenía dos huecos reales, señalados en
-- AUDITORIA/auditoria-estajos.html:
--   F-03 "Un PIN puede abrir la sesión de otra organización" — con `limit 1`
--        y sin filtro de organización, si dos organizaciones tienen PINes
--        activos que coinciden (9000 combinaciones, nada raro con cientos de
--        encargados), quien entra cae en la cuenta que Postgres devuelva
--        primero. Arreglo del propio informe: en vez de elegir, fallar.
--   F-04 "La tabla de freno a la fuerza bruta no se usa" — intentos_pin
--        existe (huella, exito, creado_at) pero nadie escribía ni leía ahí.
--        Se cuentan los fallos de los últimos 15 minutos por huella (la
--        pasa la Edge Function campo-login, normalmente la IP) y se corta
--        a partir de 5, tal cual recomienda el informe.
drop function if exists verificar_pin(text);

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

  trabajador_id := v_trabajador;
  org_id        := v_org;
  user_id       := v_user;
  return next;
end $function$;

create or replace function generar_pin(p_trabajador uuid)
 returns text
 language plpgsql
 security definer
 set search_path to 'public', 'extensions'
as $function$
declare
  v_org    uuid;
  v_pin    text;
  v_user   uuid;
  v_correo text;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede generar PINs';
  end if;

  select org_id into v_org from trabajadores
  where id = p_trabajador and org_id = mi_org() and activo;

  if v_org is null then
    raise exception 'El trabajador no existe o no esta activo';
  end if;

  -- --- Alta de la identidad, solo la primera vez ----------------------
  select user_id into v_user from perfiles where trabajador_id = p_trabajador;

  if v_user is null then
    v_user   := gen_random_uuid();
    v_correo := 'encargado.' || p_trabajador::text || '@estajos.local';

    -- Las columnas de token van a cadena vacia a proposito: GoTrue las
    -- lee como texto plano y un NULL rompe la lectura de la fila entera,
    -- lo que hace fallar a getUserById con un error que no menciona ni
    -- la columna ni la tabla.
    insert into auth.users (
      id, instance_id, aud, role, email,
      encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data,
      confirmation_token, recovery_token,
      email_change, email_change_token_new,
      created_at, updated_at
    ) values (
      v_user, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
      v_correo, null, now(),
      '{"provider":"email","providers":["email"]}',
      jsonb_build_object('nombre', (select nombre || coalesce(' ' || apellido, '')
                                    from trabajadores where id = p_trabajador)),
      '', '',
      '', '',
      now(), now()
    );

    insert into auth.identities (
      id, user_id, provider_id, identity_data, provider, created_at, updated_at
    ) values (
      gen_random_uuid(), v_user, v_user::text,
      jsonb_build_object('sub', v_user::text, 'email', v_correo),
      'email', now(), now()
    );

    insert into perfiles (user_id, org_id, rol, trabajador_id)
    values (v_user, v_org, 'encargado', p_trabajador);

    insert into auditoria (org_id, user_id, accion, entidad, entidad_id)
    values (v_org, auth.uid(), 'encargado.alta', 'trabajador', p_trabajador);
  else
    -- Reactivar a quien fue encargado antes y vuelve a serlo.
    update perfiles set activo = true where user_id = v_user and not activo;
  end if;

  update trabajadores set es_encargado = true
  where id = p_trabajador and not es_encargado;

  -- --- PIN -----------------------------------------------------------
  v_pin := lpad((floor(random() * 9000) + 1000)::int::text, 4, '0');

  update pines_encargado set activo = false
  where trabajador_id = p_trabajador and activo;

  insert into pines_encargado (org_id, trabajador_id, pin_hash, pin_ultimos)
  values (v_org, p_trabajador, crypt(v_pin, gen_salt('bf', 10)), right(v_pin, 2));

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id)
  values (v_org, auth.uid(), 'pin.generado', 'trabajador', p_trabajador);

  return v_pin;
end $function$;

create or replace function revocar_pin(p_trabajador uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if not es_admin() then raise exception 'No autorizado'; end if;
  update pines_encargado set activo = false
  where trabajador_id = p_trabajador and org_id = mi_org() and activo;
  insert into auditoria (org_id, user_id, accion, entidad, entidad_id)
  values (mi_org(), auth.uid(), 'pin.revocado', 'trabajador', p_trabajador);
end $function$;

-- --- Administración de la organización -------------------------------------

create or replace function anadir_admin(p_correo text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_user uuid;
  v_org  uuid := mi_org();
begin
  if not es_admin() then raise exception 'No autorizado'; end if;

  select id into v_user from auth.users where lower(email) = lower(p_correo);
  if v_user is null then
    raise exception 'No existe ningun usuario con el correo %', p_correo;
  end if;

  insert into perfiles (user_id, org_id, rol) values (v_user, v_org, 'admin')
  on conflict (user_id) do update set org_id = v_org, rol = 'admin', activo = true;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id)
  values (v_org, auth.uid(), 'admin.anadido', 'usuario', v_user);
end $function$;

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

  insert into ajustes (org_id, tarifa_chofer, tarifa_temporal)
  values (v_org, p_tarifa_chofer, p_tarifa_temporal);

  insert into perfiles (user_id, org_id, rol) values (v_user, v_org, 'admin');

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, v_user, 'org.creada', 'organizacion', v_org,
          jsonb_build_object('nombre', p_nombre, 'admin', p_correo_admin));

  return v_org;
end $function$;

create or replace function dar_baja_trabajador(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if not es_admin() then raise exception 'No autorizado'; end if;
  update trabajadores set activo = false, baja_at = now()
  where id = p_id and org_id = mi_org();
  update pines_encargado set activo = false where trabajador_id = p_id;
  update perfiles set activo = false where trabajador_id = p_id;
  insert into auditoria (org_id, user_id, accion, entidad, entidad_id)
  values (mi_org(), auth.uid(), 'trabajador.baja', 'trabajador', p_id);
end $function$;

create or replace function dar_baja_vehiculo(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if not es_admin() then raise exception 'No autorizado'; end if;
  update vehiculos set activo = false, baja_at = now()
  where id = p_id and org_id = mi_org();
  insert into auditoria (org_id, user_id, accion, entidad, entidad_id)
  values (mi_org(), auth.uid(), 'vehiculo.baja', 'vehiculo', p_id);
end $function$;

create or replace function editar_plazas_dia(p_id uuid, p_plazas integer)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if not es_admin() then raise exception 'No autorizado'; end if;
  update plazas_vehiculo
  set plazas = greatest(p_plazas, 0), editada_manual = true
  where id = p_id and org_id = mi_org() and pago_id is null;
  if not found then
    raise exception 'El dia no existe o ya esta liquidado';
  end if;
end $function$;

-- --- Partes de campo / Central ----------------------------------------------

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
  if p_fecha > current_date then
    raise exception 'No se puede registrar un parte con fecha futura';
  end if;
  if p_chofer is null then
    raise exception 'Falta asignar un chofer';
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
      case when (r->>'rol') = 'chofer' then v_tarifa_ch else t.tarifa_hora end,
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

create or replace function registrar_horas_central(p_trabajador uuid, p_fecha date, p_horas numeric, p_destajo numeric default 0)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org    uuid := mi_org();
  v_parte  uuid;
  v_tarifa numeric(12,2);
  v_jorn   uuid;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede apuntar horas desde Central';
  end if;
  if p_fecha > current_date then
    raise exception 'No se pueden apuntar horas con fecha futura';
  end if;

  select tarifa_hora into v_tarifa from trabajadores
  where id = p_trabajador and org_id = v_org and activo;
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

-- --- Liquidaciones y listas de pago -----------------------------------------

create or replace function liquidar_trabajador(p_trabajador uuid, p_lista uuid default null::uuid, p_estricto boolean default true)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org   uuid := mi_org();
  v_ciclo ciclo_pago;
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

  select coalesce(sum(total), 0) into v_dev
  from v_jornadas_detalle where trabajador_id = p_trabajador and pago_id is null;

  select coalesce(sum(monto), 0) into v_ade
  from adelantos where trabajador_id = p_trabajador and pago_id is null;

  if v_dev = 0 and v_ade = 0 then
    if p_estricto then
      raise exception 'No hay nada pendiente de liquidar';
    end if;
    return null;
  end if;

  insert into pagos (org_id, trabajador_id, ciclo, periodo_inicio, periodo_fin,
                     total_devengado, total_adelantos, neto, lista_id, pagado_por)
  values (v_org, p_trabajador, v_ciclo,
          periodo_inicio(current_date, v_ciclo), periodo_fin(current_date, v_ciclo),
          v_dev, v_ade, round(v_dev - v_ade, 2), p_lista, auth.uid())
  returning id into v_pago;

  update jornadas  set pago_id = v_pago where trabajador_id = p_trabajador and pago_id is null;
  update adelantos set pago_id = v_pago where trabajador_id = p_trabajador and pago_id is null;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'pago.trabajador', 'trabajador', p_trabajador,
          jsonb_build_object('neto', round(v_dev - v_ade, 2)));

  return v_pago;
end $function$;

create or replace function liquidar_vehiculo(p_vehiculo uuid, p_lista uuid default null::uuid, p_estricto boolean default true)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org  uuid := mi_org();
  v_dev  numeric(12,2);
  v_ade  numeric(12,2);
  v_pago uuid;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede liquidar';
  end if;

  select coalesce(sum(pv.plazas * pv.tarifa_aplicada), 0) into v_dev
  from plazas_vehiculo pv
  where pv.vehiculo_id = p_vehiculo and pv.org_id = v_org and pv.pago_id is null;

  select coalesce(sum(monto), 0) into v_ade
  from adelantos where vehiculo_id = p_vehiculo and org_id = v_org and pago_id is null;

  if v_dev = 0 and v_ade = 0 then
    if p_estricto then
      raise exception 'No hay nada pendiente de liquidar';
    end if;
    return null;
  end if;

  insert into pagos (org_id, vehiculo_id, ciclo, periodo_inicio, periodo_fin,
                     total_devengado, total_adelantos, neto, lista_id, pagado_por)
  values (v_org, p_vehiculo, 'quincenal',
          periodo_inicio(current_date, 'quincenal'), periodo_fin(current_date, 'quincenal'),
          v_dev, v_ade, round(v_dev - v_ade, 2), p_lista, auth.uid())
  returning id into v_pago;

  update plazas_vehiculo set pago_id = v_pago where vehiculo_id = p_vehiculo and pago_id is null;
  update adelantos       set pago_id = v_pago where vehiculo_id = p_vehiculo and pago_id is null;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'pago.vehiculo', 'vehiculo', p_vehiculo,
          jsonb_build_object('neto', round(v_dev - v_ade, 2)));

  return v_pago;
end $function$;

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

  insert into listas_pago (org_id, tipo, ciclo, periodo_inicio, periodo_fin, encargado, creado_por)
  values (v_org, p_tipo, p_ciclo,
          periodo_inicio(current_date, p_ciclo), periodo_fin(current_date, p_ciclo),
          p_encargado, auth.uid())
  returning id into v_lista;

  foreach v_id in array p_ids loop
    if p_tipo = 'empleado' then
      select neto into v_monto from v_saldo_trabajador where trabajador_id = v_id;
      select nombre || ' ' || apellido into v_nombre from trabajadores where id = v_id;
      v_pago := liquidar_trabajador(v_id, v_lista, false);
    else
      select neto into v_monto from v_saldo_vehiculo where vehiculo_id = v_id;
      select nombre into v_nombre from vehiculos where id = v_id;
      v_pago := liquidar_vehiculo(v_id, v_lista, false);
    end if;

    -- Sin pago no hay nada que repartir: esa persona no entra en la lista.
    if v_pago is not null then
      insert into listas_pago_items (lista_id, trabajador_id, vehiculo_id, nombre, monto, pago_id)
      values (v_lista,
              case when p_tipo = 'empleado' then v_id end,
              case when p_tipo = 'furgoneta' then v_id end,
              coalesce(v_nombre, '—'), coalesce(v_monto, 0), v_pago);
      v_total := v_total + coalesce(v_monto, 0);
    end if;
  end loop;

  update listas_pago set total = v_total, estado = 'pagada' where id = v_lista;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'lista.generada', 'lista', v_lista,
          jsonb_build_object('tipo', p_tipo, 'total', v_total));

  return v_lista;
end $function$;

create or replace function cancelar_lista(p_lista uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org uuid := mi_org();
begin
  if not es_admin() then raise exception 'No autorizado'; end if;

  if not exists (select 1 from listas_pago where id = p_lista and org_id = v_org) then
    raise exception 'Lista no encontrada';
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

create or replace function anular_pago(p_pago uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_org uuid := mi_org();
begin
  if not es_admin() then raise exception 'No autorizado'; end if;
  if not exists (select 1 from pagos where id = p_pago and org_id = v_org) then
    raise exception 'Pago no encontrado';
  end if;

  update jornadas        set pago_id = null where pago_id = p_pago;
  update adelantos       set pago_id = null where pago_id = p_pago;
  update plazas_vehiculo set pago_id = null where pago_id = p_pago;
  delete from pagos where id = p_pago;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id)
  values (v_org, auth.uid(), 'pago.anulado', 'pago', p_pago);
end $function$;
