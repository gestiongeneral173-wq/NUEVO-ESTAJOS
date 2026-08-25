-- ============================================================
--  ESTAJOS · esquema completo, para un proyecto vacio
--  Generado por DESPLIEGUE/generar.sh — no editar a mano.
--  Origen: BACKEND/supabase/migrations/
-- ============================================================
--
--  Contiene, en orden:
--    0001_extensiones_tipos.sql
--    0002_tablas.sql
--    0003_vistas.sql
--    0004_funciones.sql
--    0005_triggers.sql
--    0006_rls.sql
--    0007_grants.sql
--    0008_correcciones.sql
--    0009_huecos_rls_e_integridad.sql
--    0010_verificar_pin_solo_service_role.sql
--    0011_cierre_dia.sql
--    0012_ciclos.sql
--    0013_huecos_diseno.sql
--    0014_panico.sql
--    0015_correcciones.sql
--    0016_acompletar_jornada.sql
--    0017_encargado_a_bordo.sql
--    0018_mes_natural_y_ancla.sql
--    0019_horas_central_plus_chofer.sql
--    0020_parte_liberado_y_pin_visible.sql
--    0021_pines_sin_caducidad_y_chofer_configurable.sql
--    0022_temporales_ocupan_plaza.sql
--
--  Se aplica entero de una vez en el SQL Editor de Supabase.
--  Antes: Database → Backups, copia de seguridad.
--  Antes también: Database → Extensions, activar pg_cron (lo pide
--  0013 para la purga a 60 dias).
-- ============================================================


-- ─────────────────────────────────────────────────────────────
-- 0001_extensiones_tipos.sql
-- ─────────────────────────────────────────────────────────────

-- Extensiones y tipos base. Reconstruido desde AUDITORIA/AUDITORIA SUPABASE
-- RESPONSE.md (introspección del proyecto Supabase en producción).
--
-- ponytail: la auditoría no incluyó una consulta a pg_enum, así que los
-- valores de cada enum se dedujeron leyendo dónde se usan en las funciones
-- (BACKEND/migrations/0003) y en el frontend (FRONTEND/src). Si en Supabase
-- existe algún valor de enum que nunca se llegó a usar en código, esta
-- reconstrucción no lo tendrá. Para confirmarlo del todo, en el SQL Editor
-- de Supabase: select enumlabel from pg_enum e join pg_type t on
-- t.oid = e.enumtypid where t.typname = 'rol_en_parte'; (repetir por tipo).

create extension if not exists pgcrypto with schema extensions;

-- pgcrypto.crypt()/gen_salt() se usan sin cualificar en las funciones (PINes),
-- igual que en producción, así que hace falta en el search_path.
-- En Supabase real "extensions" ya está en el search_path por defecto.

do $$ begin
  create type rol_usuario as enum ('admin', 'encargado');
exception when duplicate_object then null; end $$;

do $$ begin
  create type rol_en_parte as enum ('pasajero', 'chofer');
exception when duplicate_object then null; end $$;

do $$ begin
  create type origen_jornada as enum ('campo', 'central');
exception when duplicate_object then null; end $$;

do $$ begin
  create type ciclo_pago as enum ('quincenal', 'mensual');
exception when duplicate_object then null; end $$;

do $$ begin
  create type estado_lista as enum ('abierta', 'pagada', 'cancelada');
exception when duplicate_object then null; end $$;

do $$ begin
  create type tipo_lista as enum ('empleado', 'furgoneta');
exception when duplicate_object then null; end $$;


-- ─────────────────────────────────────────────────────────────
-- 0002_tablas.sql
-- ─────────────────────────────────────────────────────────────

-- Tablas del esquema public. Orden elegido para que ninguna FK apunte hacia
-- adelante (evita ALTER TABLE ... ADD CONSTRAINT diferidos).

create table organizaciones (
  id         uuid primary key default gen_random_uuid(),
  nombre     text not null,
  moneda     text not null default 'EUR',
  creado_at  timestamptz not null default now()
);

create table ajustes (
  org_id             uuid primary key references organizaciones(id) on delete cascade,
  tarifa_temporal    numeric not null default 8.00,
  tarifa_chofer      numeric not null default 10.00,
  dia_corte_mensual  integer not null default 1,
  actualizado_at     timestamptz not null default now()
);

create table trabajadores (
  id              uuid primary key default gen_random_uuid(),
  org_id          uuid not null references organizaciones(id) on delete cascade,
  nombre          text not null,
  apellido        text not null default '',
  telefono        text,
  cuenta          text,
  payment_period  ciclo_pago not null default 'mensual',
  tarifa_hora     numeric not null default 0,
  es_encargado    boolean not null default false,
  activo          boolean not null default true,
  baja_at         timestamptz,
  creado_at       timestamptz not null default now()
);
create index trabajadores_org_idx on trabajadores (org_id) where activo;

create table vehiculos (
  id              uuid primary key default gen_random_uuid(),
  org_id          uuid not null references organizaciones(id) on delete cascade,
  nombre          text not null,
  matricula       text,
  plazas_totales  integer not null default 8,
  tarifa_plaza    numeric not null default 0,
  activo          boolean not null default true,
  baja_at         timestamptz,
  creado_at       timestamptz not null default now(),
  propietario     text not null default ''
);
create index vehiculos_org_idx on vehiculos (org_id) where activo;

create table perfiles (
  user_id        uuid primary key,
  org_id         uuid not null references organizaciones(id) on delete cascade,
  rol            rol_usuario not null,
  trabajador_id  uuid references trabajadores(id) on delete set null,
  activo         boolean not null default true,
  creado_at      timestamptz not null default now()
);
create index perfiles_org_idx on perfiles (org_id);

create table partes (
  id            uuid primary key default gen_random_uuid(),
  org_id        uuid not null references organizaciones(id) on delete cascade,
  fecha         date not null,
  vehiculo_id   uuid references vehiculos(id) on delete restrict,
  encargado_id  uuid references trabajadores(id) on delete set null,
  chofer_id     uuid references trabajadores(id) on delete set null,
  enviado_at    timestamptz,
  creado_por    uuid,
  creado_at     timestamptz not null default now()
);
-- Un parte de furgoneta por vehículo y día; un único parte "central" (sin
-- furgoneta) por día.
create unique index partes_vehiculo_unico on partes (org_id, fecha, vehiculo_id) where vehiculo_id is not null;
create unique index partes_central_unico on partes (org_id, fecha) where vehiculo_id is null;
create index partes_fecha_idx on partes (org_id, fecha desc);

create table listas_pago (
  id               uuid primary key default gen_random_uuid(),
  org_id           uuid not null references organizaciones(id) on delete cascade,
  tipo             tipo_lista not null,
  ciclo            ciclo_pago not null,
  periodo_inicio   date not null,
  periodo_fin      date not null,
  encargado        text not null,
  total            numeric not null default 0,
  estado           estado_lista not null default 'abierta',
  creado_por       uuid,
  creado_at        timestamptz not null default now()
);

create table pagos (
  id                uuid primary key default gen_random_uuid(),
  org_id            uuid not null references organizaciones(id) on delete cascade,
  trabajador_id     uuid references trabajadores(id) on delete restrict,
  vehiculo_id       uuid references vehiculos(id) on delete restrict,
  ciclo             ciclo_pago not null,
  periodo_inicio    date not null,
  periodo_fin       date not null,
  total_devengado   numeric not null default 0,
  total_adelantos   numeric not null default 0,
  neto              numeric not null default 0,
  lista_id          uuid references listas_pago(id) on delete set null,
  pagado_at         timestamptz not null default now(),
  pagado_por        uuid,
  constraint pago_destino_unico check (
    (trabajador_id is not null and vehiculo_id is null) or
    (trabajador_id is null and vehiculo_id is not null)
  )
);
create index pagos_periodo_idx on pagos (org_id, periodo_inicio desc);

create table jornadas (
  id             uuid primary key default gen_random_uuid(),
  org_id         uuid not null references organizaciones(id) on delete cascade,
  parte_id       uuid not null references partes(id) on delete cascade,
  trabajador_id  uuid not null references trabajadores(id) on delete restrict,
  rol            rol_en_parte not null default 'pasajero',
  horas          numeric not null default 0 check (horas >= 0 and horas <= 24),
  destajo        numeric not null default 0 check (destajo >= 0),
  tarifa_hora    numeric not null,
  origen         origen_jornada not null default 'campo',
  pago_id        uuid references pagos(id) on delete set null,
  creado_at      timestamptz not null default now(),
  unique (parte_id, trabajador_id)
);
create index jornadas_trabajador_idx on jornadas (org_id, trabajador_id) where pago_id is null;

create table temporales (
  id           uuid primary key default gen_random_uuid(),
  org_id       uuid not null references organizaciones(id) on delete cascade,
  parte_id     uuid not null references partes(id) on delete cascade,
  nombre       text not null,
  horas        numeric not null default 0 check (horas >= 0),
  destajo      numeric not null default 0 check (destajo >= 0),
  tarifa_hora  numeric not null,
  creado_at    timestamptz not null default now()
);

create table plazas_vehiculo (
  id               uuid primary key default gen_random_uuid(),
  org_id           uuid not null references organizaciones(id) on delete cascade,
  vehiculo_id      uuid not null references vehiculos(id) on delete cascade,
  parte_id         uuid references partes(id) on delete set null,
  fecha            date not null,
  plazas           integer not null default 0 check (plazas >= 0),
  tarifa_aplicada  numeric not null check (tarifa_aplicada >= 0),
  editada_manual   boolean not null default false,
  pago_id          uuid references pagos(id) on delete set null,
  creado_at        timestamptz not null default now(),
  unique (vehiculo_id, fecha)
);
create index plazas_pend_idx on plazas_vehiculo (org_id, vehiculo_id) where pago_id is null;

create table listas_pago_items (
  id             uuid primary key default gen_random_uuid(),
  lista_id       uuid not null references listas_pago(id) on delete cascade,
  trabajador_id  uuid references trabajadores(id) on delete restrict,
  vehiculo_id    uuid references vehiculos(id) on delete restrict,
  monto          numeric not null,
  pago_id        uuid references pagos(id) on delete set null,
  nombre         text not null default ''
);

create table adelantos (
  id             uuid primary key default gen_random_uuid(),
  org_id         uuid not null references organizaciones(id) on delete cascade,
  trabajador_id  uuid references trabajadores(id) on delete cascade,
  vehiculo_id    uuid references vehiculos(id) on delete cascade,
  monto          numeric not null check (monto > 0),
  fecha          date not null default current_date,
  concepto       text,
  pago_id        uuid references pagos(id) on delete set null,
  creado_por     uuid,
  creado_at      timestamptz not null default now(),
  constraint adelanto_destino_unico check (
    (trabajador_id is not null and vehiculo_id is null) or
    (trabajador_id is null and vehiculo_id is not null)
  )
);
create index adelantos_pend_idx on adelantos (org_id, trabajador_id) where pago_id is null;

create table pines_encargado (
  id             uuid primary key default gen_random_uuid(),
  org_id         uuid not null references organizaciones(id) on delete cascade,
  trabajador_id  uuid not null references trabajadores(id) on delete cascade,
  pin_hash       text not null,
  pin_ultimos    text not null,
  activo         boolean not null default true,
  expira_at      timestamptz not null default (now() + interval '30 days'),
  creado_at      timestamptz not null default now()
);
create unique index pines_activo_unico on pines_encargado (trabajador_id) where activo;

create table intentos_pin (
  id         bigserial primary key,
  huella     text not null,
  exito      boolean not null,
  creado_at  timestamptz not null default now()
);
create index intentos_pin_huella_idx on intentos_pin (huella, creado_at desc);

create table auditoria (
  id          bigserial primary key,
  org_id      uuid references organizaciones(id) on delete cascade,
  user_id     uuid,
  accion      text not null,
  entidad     text,
  entidad_id  uuid,
  detalle     jsonb,
  creado_at   timestamptz not null default now()
);
create index auditoria_org_idx on auditoria (org_id, creado_at desc);


-- ─────────────────────────────────────────────────────────────
-- 0003_vistas.sql
-- ─────────────────────────────────────────────────────────────

-- Vistas de sólo lectura. Van antes que las funciones porque
-- liquidar_trabajador/liquidar_vehiculo/generar_lista las usan.

create view v_jornadas_detalle as
select
  j.id, j.org_id, j.parte_id, j.trabajador_id, j.rol, j.horas, j.destajo,
  j.tarifa_hora, j.origen, j.pago_id,
  p.fecha, p.vehiculo_id, p.encargado_id,
  round((j.horas * j.tarifa_hora) + j.destajo, 2) as total
from jornadas j
join partes p on p.id = j.parte_id;

create view v_saldo_trabajador as
select
  t.id as trabajador_id,
  t.org_id,
  t.payment_period as ciclo,
  coalesce(dev.total, 0::numeric) as devengado,
  coalesce(ade.total, 0::numeric) as adelantos,
  round(coalesce(dev.total, 0::numeric) - coalesce(ade.total, 0::numeric), 2) as neto,
  coalesce(dev.dias, 0::bigint) as dias
from trabajadores t
left join lateral (
  select sum(v.total) as total, count(*) as dias
  from v_jornadas_detalle v
  where v.trabajador_id = t.id and v.pago_id is null
) dev on true
left join lateral (
  select sum(a.monto) as total
  from adelantos a
  where a.trabajador_id = t.id and a.pago_id is null
) ade on true
where t.activo;

create view v_saldo_vehiculo as
select
  v.id as vehiculo_id,
  v.org_id,
  coalesce(dev.total, 0::numeric) as devengado,
  coalesce(ade.total, 0::numeric) as adelantos,
  round(coalesce(dev.total, 0::numeric) - coalesce(ade.total, 0::numeric), 2) as neto,
  coalesce(dev.dias, 0::bigint) as dias
from vehiculos v
left join lateral (
  select sum(pv.plazas::numeric * pv.tarifa_aplicada) as total, count(*) as dias
  from plazas_vehiculo pv
  where pv.vehiculo_id = v.id and pv.pago_id is null
) dev on true
left join lateral (
  select sum(a.monto) as total
  from adelantos a
  where a.vehiculo_id = v.id and a.pago_id is null
) ade on true
where v.activo;


-- ─────────────────────────────────────────────────────────────
-- 0004_funciones.sql
-- ─────────────────────────────────────────────────────────────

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


-- ─────────────────────────────────────────────────────────────
-- 0005_triggers.sql
-- ─────────────────────────────────────────────────────────────

-- Triggers de fila. En producción cada tabla tenía el trigger de fijar_org()
-- duplicado (p.ej. adelantos_org y adelantos_org_org): aquí se deja uno solo
-- por tabla, con el mismo efecto.

create trigger trg_fijar_org before insert on adelantos
  for each row execute function fijar_org();
create trigger trg_fijar_org before insert on jornadas
  for each row execute function fijar_org();
create trigger trg_fijar_org before insert on listas_pago
  for each row execute function fijar_org();
create trigger trg_fijar_org before insert on partes
  for each row execute function fijar_org();
create trigger trg_fijar_org before insert on plazas_vehiculo
  for each row execute function fijar_org();
create trigger trg_fijar_org before insert on temporales
  for each row execute function fijar_org();
create trigger trg_fijar_org before insert on trabajadores
  for each row execute function fijar_org();
create trigger trg_fijar_org before insert on vehiculos
  for each row execute function fijar_org();

create trigger trg_sincronizar_encargado after update on trabajadores
  for each row execute function sincronizar_encargado();

-- Red de seguridad: cualquier tabla nueva en public nace con RLS activado.
drop event trigger if exists rls_auto_enable;
create event trigger rls_auto_enable on ddl_command_end
  when tag in ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
  execute function rls_auto_enable();


-- ─────────────────────────────────────────────────────────────
-- 0006_rls.sql
-- ─────────────────────────────────────────────────────────────

-- Row Level Security. Políticas transcritas de AUDITORIA/AUDITORIA SUPABASE
-- RESPONSE.md (sección 10). pines_encargado e intentos_pin no tenían
-- ninguna política ahí: quedan con RLS activo y sin políticas (nadie entra
-- por PostgREST; solo se tocan a través de funciones SECURITY DEFINER).

alter table organizaciones     enable row level security;
alter table ajustes            enable row level security;
alter table trabajadores       enable row level security;
alter table vehiculos          enable row level security;
alter table perfiles           enable row level security;
alter table partes             enable row level security;
alter table listas_pago        enable row level security;
alter table pagos              enable row level security;
alter table jornadas           enable row level security;
alter table temporales         enable row level security;
alter table plazas_vehiculo    enable row level security;
alter table listas_pago_items  enable row level security;
alter table adelantos          enable row level security;
alter table pines_encargado    enable row level security;
alter table intentos_pin       enable row level security;
alter table auditoria          enable row level security;

create policy org_lectura on organizaciones for select to authenticated
  using (id = mi_org());

create policy ajustes_lectura on ajustes for select to authenticated
  using (org_id = mi_org());
create policy ajustes_admin on ajustes for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());

create policy trabajadores_lectura on trabajadores for select to authenticated
  using (org_id = mi_org());
create policy trabajadores_admin on trabajadores for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());

create policy vehiculos_lectura on vehiculos for select to authenticated
  using (org_id = mi_org());
create policy vehiculos_admin on vehiculos for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());

create policy perfil_propio on perfiles for select to authenticated
  using (user_id = auth.uid() or (es_admin() and org_id = mi_org()));
create policy perfil_admin_escribe on perfiles for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());

create policy partes_lectura on partes for select to authenticated
  using (org_id = mi_org());
create policy partes_admin on partes for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());
create policy partes_encargado_inserta on partes for insert to authenticated
  with check (
    org_id = mi_org() and mi_rol() = 'encargado' and
    encargado_id = mi_trabajador() and vehiculo_id is not null and
    fecha <= current_date
  );
create policy partes_encargado_actualiza on partes for update to authenticated
  using (
    org_id = mi_org() and mi_rol() = 'encargado' and
    encargado_id = mi_trabajador() and vehiculo_id is not null
  )
  with check (encargado_id = mi_trabajador() and vehiculo_id is not null);

create policy listas_admin on listas_pago for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());

create policy pagos_admin on pagos for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());

create policy jornadas_lectura on jornadas for select to authenticated
  using (org_id = mi_org());
create policy jornadas_admin on jornadas for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());
create policy jornadas_encargado on jornadas for all to authenticated
  using (
    org_id = mi_org() and mi_rol() = 'encargado' and pago_id is null and
    exists (select 1 from partes p where p.id = jornadas.parte_id and p.encargado_id = mi_trabajador())
  )
  with check (
    org_id = mi_org() and pago_id is null and
    exists (select 1 from partes p where p.id = jornadas.parte_id and p.encargado_id = mi_trabajador())
  );

create policy temporales_lectura on temporales for select to authenticated
  using (org_id = mi_org());
create policy temporales_admin on temporales for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());
create policy temporales_encargado on temporales for all to authenticated
  using (
    org_id = mi_org() and mi_rol() = 'encargado' and
    exists (select 1 from partes p where p.id = temporales.parte_id and p.encargado_id = mi_trabajador())
  )
  with check (
    org_id = mi_org() and
    exists (select 1 from partes p where p.id = temporales.parte_id and p.encargado_id = mi_trabajador())
  );

create policy plazas_admin on plazas_vehiculo for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());

create policy listas_items_admin on listas_pago_items for all to authenticated
  using (exists (select 1 from listas_pago l where l.id = listas_pago_items.lista_id and l.org_id = mi_org() and es_admin()))
  with check (exists (select 1 from listas_pago l where l.id = listas_pago_items.lista_id and l.org_id = mi_org() and es_admin()));

create policy adelantos_admin on adelantos for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());

create policy auditoria_lectura on auditoria for select to authenticated
  using (es_admin() and org_id = mi_org());


-- ─────────────────────────────────────────────────────────────
-- 0007_grants.sql
-- ─────────────────────────────────────────────────────────────

-- Permisos. La auditoría trajo la tabla de grants truncada a 100 filas (todas
-- del esquema auth, alfabéticamente antes que public), así que esto NO viene
-- del dump: son los grants por defecto que Supabase aplica a cualquier
-- proyecto nuevo (RLS es quien de verdad restringe el acceso; esto solo abre
-- la puerta a nivel de tabla para que las políticas puedan evaluarse).
--
-- ponytail: para confirmarlo del todo contra el proyecto real, en el SQL
-- Editor de Supabase: select grantee, table_name, privilege_type from
-- information_schema.role_table_grants where table_schema = 'public' order
-- by table_name;

grant usage on schema public to anon, authenticated, service_role;

grant select, insert, update, delete on all tables in schema public
  to authenticated;
grant select, insert, update, delete on all tables in schema public
  to service_role;
grant usage, select on all sequences in schema public
  to authenticated, service_role;

grant execute on all functions in schema public to anon, authenticated, service_role;

alter default privileges in schema public
  grant select, insert, update, delete on tables to authenticated, service_role;
alter default privileges in schema public
  grant usage, select on sequences to authenticated, service_role;
alter default privileges in schema public
  grant execute on functions to anon, authenticated, service_role;


-- ─────────────────────────────────────────────────────────────
-- 0008_correcciones.sql
-- ─────────────────────────────────────────────────────────────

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


-- ─────────────────────────────────────────────────────────────
-- 0009_huecos_rls_e_integridad.sql
-- ─────────────────────────────────────────────────────────────

-- Dos huecos que salieron al repasar la base contra lo que hace el front.
-- Los dos son de la base: por RLS no se veían, porque RLS no era quien
-- estaba mandando.

-- --- 1. Las vistas se saltaban RLS enteras -------------------------------
--
-- `v_jornadas_detalle`, `v_saldo_trabajador` y `v_saldo_vehiculo` se
-- crearon sin `security_invoker`. En Postgres eso significa que la vista
-- consulta con los permisos de su dueño (postgres), no con los de quien
-- pregunta — o sea que las políticas de `jornadas`, `partes`, `trabajadores`
-- y `vehiculos` no se evaluaban. Cualquier usuario autenticado (un
-- encargado, sin ir más lejos) podía leer por la vista lo que la tabla le
-- negaba, incluidas filas de OTRA organización: importes devengados, netos,
-- tarifas hora y los org_id ajenos.
--
-- Comprobado sobre el stack local: con dos organizaciones, un encargado de
-- la primera veía 11 filas por `v_jornadas_detalle` y 10 por `jornadas`, y
-- se traía el saldo de 792,00 € de la organización rival.
--
-- `security_invoker = on` hace que la vista consulte con los permisos de
-- quien pregunta, que es lo que se esperaba desde el principio. Las
-- funciones SECURITY DEFINER que usan estas vistas (liquidar_trabajador,
-- liquidar_vehiculo, generar_lista) siguen funcionando: dentro de ellas
-- quien consulta es el dueño de la función.

alter view v_jornadas_detalle set (security_invoker = on);
alter view v_saldo_trabajador set (security_invoker = on);
alter view v_saldo_vehiculo   set (security_invoker = on);

-- --- 2. Se podía reescribir lo ya pagado ---------------------------------
--
-- `jornadas_admin` y `adelantos_admin` son políticas `for all` sin mirar
-- `pago_id`, así que un administrador podía cambiar las horas de una jornada
-- ya liquidada o borrar un adelanto ya descontado. El importe de `pagos` no
-- se recalcula: quedaba un pago de 80,00 € cuyo detalle sumaba otra cosa, y
-- ningún sitio donde ver que eso había pasado.
--
-- Lo pendiente se sigue tocando igual que hasta ahora. Para deshacer un pago
-- ya existen `anular_pago()` y `cancelar_lista()`, que devuelven las filas a
-- pendiente antes de dejar tocarlas — ése es el camino bueno.

create or replace function proteger_liquidado()
 returns trigger
 language plpgsql
as $function$
begin
  if tg_op = 'DELETE' then
    if old.pago_id is not null then
      raise exception 'No se puede borrar algo ya liquidado. Anula el pago primero.';
    end if;
    return old;
  end if;

  -- Un UPDATE que sólo mueve `pago_id` es justo lo que hacen liquidar_*,
  -- anular_pago y cancelar_lista: eso sí se deja pasar.
  if old.pago_id is not null and new.pago_id is not distinct from old.pago_id then
    raise exception 'No se puede modificar algo ya liquidado. Anula el pago primero.';
  end if;
  return new;
end $function$;

-- `create or replace` (no `create` a secas) para que volver a pasar esta
-- migracion no reviente con "trigger ... already exists": el resto del
-- fichero ya se podia repetir sin dano y esto lo iguala.
create or replace trigger trg_proteger_liquidado before update or delete on jornadas
  for each row execute function proteger_liquidado();
create or replace trigger trg_proteger_liquidado before update or delete on adelantos
  for each row execute function proteger_liquidado();
create or replace trigger trg_proteger_liquidado before update or delete on plazas_vehiculo
  for each row execute function proteger_liquidado();

notify pgrst, 'reload schema';


-- ─────────────────────────────────────────────────────────────
-- 0010_verificar_pin_solo_service_role.sql
-- ─────────────────────────────────────────────────────────────

-- El agujero más gordo de los que salieron, y es de una línea de permisos.
--
-- `0007_grants.sql` hace `grant execute on all functions in schema public to
-- anon, authenticated, service_role`. Entre esas funciones está
-- `verificar_pin()`, que es justo la que NO debería poder llamar un
-- navegador: todo el diseño del login de Campo se apoya en que el PIN sólo
-- lo comprueba la Edge Function `campo-login` con la clave de servicio
-- (FRONTEND/src/auth/AuthProvider.jsx ni siquiera la conoce).
--
-- Con la clave anon —que es pública, va en el bundle del front— cualquiera
-- podía saltarse la Edge Function y llamar a la RPC directamente:
--
--   POST /rest/v1/rpc/verificar_pin  {"p_pin":"0001","p_huella":"lo-que-sea"}
--
-- Y como la huella la manda quien llama, el freno de 5 intentos por huella
-- no frenaba nada: cambiando la huella en cada intento se recorren los 9 000
-- PINes posibles sin tropezar una sola vez con el límite. Comprobado contra
-- el stack local: 8 llamadas seguidas, 8 respuestas HTTP 200, 8 huellas
-- distintas en `intentos_pin`.
--
-- La función se queda sólo para service_role, que es quien la llama de
-- verdad. `create or replace` conserva estos permisos; si alguna vez se
-- hace `drop` + `create` de esta función, hay que repetir el revoke.

revoke execute on function verificar_pin(text, text) from anon, authenticated, public;
grant  execute on function verificar_pin(text, text) to service_role;

-- Mismo motivo, menos grave: `crear_organizacion()` es una función de
-- puesta en marcha (se corre desde el SQL Editor). No comprueba es_admin()
-- porque cuando se usa todavía no hay administrador, así que con la clave
-- anon se le podía crear una organización a cualquier correo que existiera
-- en auth.users y aún no tuviera perfil.
revoke execute on function crear_organizacion(text, text, numeric, numeric)
  from anon, authenticated, public;
grant  execute on function crear_organizacion(text, text, numeric, numeric) to service_role;

notify pgrst, 'reload schema';


-- ─────────────────────────────────────────────────────────────
-- 0011_cierre_dia.sql
-- ─────────────────────────────────────────────────────────────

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


-- ─────────────────────────────────────────────────────────────
-- 0012_ciclos.sql
-- ─────────────────────────────────────────────────────────────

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


-- ─────────────────────────────────────────────────────────────
-- 0013_huecos_diseno.sql
-- ─────────────────────────────────────────────────────────────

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


-- ─────────────────────────────────────────────────────────────
-- 0014_panico.sql
-- ─────────────────────────────────────────────────────────────

-- Boton de panico: corta el acceso de la aplicacion a la base.
--
-- La idea: si alguien se ha metido en Central y esta sacando datos, un
-- administrador corta por lo sano desde la propia pantalla. Volver a abrir NO
-- se puede hacer desde la aplicacion — hace falta entrar al SQL Editor de
-- Supabase y ejecutar los GRANT a mano (BACKEND/scripts/restablecer-acceso.sql).
--
-- Por que se hace con REVOKE y no con una bandera:
--
--   Una bandera en una tabla, o en el navegador, no corta nada. La clave anon
--   viaja dentro del JavaScript que descarga cualquiera, asi que quien tenga
--   una sesion puede seguir llamando a PostgREST directamente con curl y
--   leerlo todo. Lo unico que de verdad cierra la puerta es quitarle el
--   permiso a los roles `anon` y `authenticated` dentro de Postgres.
--
-- `service_role` y `postgres` NO se tocan: son los que permiten restablecer.

-- --- La contraseña ----------------------------------------------------------
--
-- Se guarda con el mismo bcrypt que los PINes: en la tabla solo queda el hash.

-- Con DEFAULT para que ninguna organizacion nazca sin ella: si `panico_hash`
-- fuese null, el boton de panico existiria en la pantalla y no funcionaria.
-- La de arranque es la misma para todas y se cambia desde Configuracion —
-- sirve para que nadie corte el acceso por un clic accidental o con una sesion
-- robada, no para guardar un secreto.
alter table ajustes add column if not exists panico_hash text
  default extensions.crypt('another_brick', extensions.gen_salt('bf'));

alter table ajustes alter column panico_hash
  set default extensions.crypt('another_brick', extensions.gen_salt('bf'));

update ajustes
set panico_hash = extensions.crypt('another_brick', extensions.gen_salt('bf'))
where panico_hash is null;

create or replace function cambiar_password_panico(p_actual text, p_nueva text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org  uuid := mi_org();
  v_hash text;
begin
  if not es_admin() then raise exception 'No autorizado'; end if;
  if length(coalesce(p_nueva, '')) < 8 then
    raise exception 'La contraseña de panico necesita al menos 8 caracteres';
  end if;

  select panico_hash into v_hash from ajustes where org_id = v_org;
  if v_hash is null then
    raise exception 'Esta organizacion no tiene contraseña de panico configurada';
  end if;
  if extensions.crypt(coalesce(p_actual, ''), v_hash) <> v_hash then
    raise exception 'La contraseña actual no es correcta';
  end if;

  update ajustes
  set panico_hash = extensions.crypt(p_nueva, extensions.gen_salt('bf')),
      actualizado_at = now()
  where org_id = v_org;

  insert into auditoria (org_id, user_id, accion, entidad)
  values (v_org, auth.uid(), 'panico.password', 'sistema');
end $function$;

-- --- El corte ---------------------------------------------------------------

create or replace function activar_panico(p_password text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org  uuid := mi_org();
  v_hash text;
begin
  if not es_admin() then raise exception 'No autorizado'; end if;

  select panico_hash into v_hash from ajustes where org_id = v_org;
  if v_hash is null then
    raise exception 'Esta organizacion no tiene contraseña de panico configurada';
  end if;
  if extensions.crypt(coalesce(p_password, ''), v_hash) <> v_hash then
    raise exception 'Contraseña incorrecta';
  end if;

  -- El rastro se escribe ANTES de cortar. La funcion es SECURITY DEFINER, asi
  -- que el insert corre como su dueño y no le afecta el revoke de abajo, pero
  -- dejarlo escrito primero evita depender de ese detalle.
  insert into auditoria (org_id, user_id, accion, entidad, detalle)
  values (v_org, auth.uid(), 'panico.activado', 'sistema',
          jsonb_build_object('cuando', now()));

  -- A partir de aqui, ni la aplicacion ni nadie con la clave anon puede tocar
  -- nada. `service_role` conserva todo: es la via de vuelta.
  execute 'revoke all on all tables in schema public from anon, authenticated';
  execute 'revoke all on all sequences in schema public from anon, authenticated';
  execute 'revoke all on all functions in schema public from anon, authenticated';
  execute 'revoke usage on schema public from anon, authenticated';

  -- Y a PUBLIC, que es el que de verdad tiene la puerta abierta: Postgres da
  -- USAGE sobre el esquema `public` y EXECUTE sobre las funciones al pseudo-rol
  -- PUBLIC por defecto. Sin esto, quitarselo a `anon` y `authenticated` no
  -- quita nada: lo siguen teniendo por herencia.
  execute 'revoke usage on schema public from public';
  execute 'revoke execute on all functions in schema public from public';

  -- Y que lo que se cree despues tampoco nazca abierto.
  execute 'alter default privileges in schema public revoke all on tables from anon, authenticated';
  execute 'alter default privileges in schema public revoke all on sequences from anon, authenticated';
  execute 'alter default privileges in schema public revoke all on functions from anon, authenticated';
  execute 'alter default privileges in schema public revoke execute on functions from public';
end $function$;

-- Nadie mas que un administrador logueado deberia poder ni intentarlo. Hay que
-- quitarselo tambien a PUBLIC: Postgres concede EXECUTE sobre las funciones
-- nuevas al pseudo-rol PUBLIC, asi que revocarselo solo a `anon` no le quita
-- nada — lo sigue teniendo por herencia.
revoke execute on function activar_panico(text) from public, anon;
revoke execute on function cambiar_password_panico(text, text) from public, anon;
grant execute on function activar_panico(text) to authenticated, service_role;
grant execute on function cambiar_password_panico(text, text) to authenticated, service_role;

notify pgrst, 'reload schema';


-- ─────────────────────────────────────────────────────────────
-- 0015_correcciones.sql
-- ─────────────────────────────────────────────────────────────

-- Correcciones sobre 0001-0014, del repaso de `correcciones.pdf` y de la regla
-- de ciclos tal como quedo fijada. Cuatro cosas independientes:
--
--   1. El quincenal paga SIEMPRE catorce dias: bloques rodantes encadenados.
--   2. El mensual corta el penultimo dia del mes y se paga el ultimo.
--   3. Las tarifas no pueden ser 0 ni negativas.
--   4. Un adelanto no puede fecharse en un ciclo ya cerrado.

-- ============================================================================
-- 1 y 2 · Los limites de un bloque
-- ============================================================================
--
-- Lo que hacia 0012 y estaba mal: partia el mes en 1-14 y 15-28 y mandaba los
-- dias 29, 30 y 31 al bloque 1-14 del mes siguiente. Ese bloque acababa pagando
-- DIECISIETE dias con la etiqueta "del 1 al 14". La regla es que el periodo que
-- se paga son siempre catorce dias.
--
-- Quincenal · bloques de 14 dias encadenados. La base es el 1-14; a partir de
-- ahi la cadena rueda y los limites dejan de caer en dias fijos del calendario:
--
--     1 - 14 sep   (se cobra desde el 15)
--    15 - 28 sep   (desde el 29)
--    29 sep - 12 oct
--    13 - 26 oct
--    27 oct - 9 nov ...
--
-- Ese desplazamiento ES el arrastre. Ningun dia queda fuera de un bloque y
-- ningun bloque paga de mas.
--
-- Mensual · sigue anclado al mes, pero el corte es el PENULTIMO dia y el dia de
-- pago el ultimo:
--
--    mes de 31 dias   acumula 1-30, se paga el 31
--    mes de 30 dias   acumula 1-29, se paga el 30
--    febrero de 28    acumula 1-27, se paga el 28
--
-- El ultimo dia del mes no tiene bloque propio: arrastra al mes siguiente.
--
-- El dia de pago de un bloque queda fuera del bloque por construccion, en los
-- dos ciclos: `liquidar_*` exige `hoy_local() > periodo_fin`.
--
-- No hay que migrar ningun dato: la cadena quincenal la define el puntero del
-- candado (`ultimo_ciclo_q_cerrado`), que ya apunta al inicio de un bloque. El
-- bloque abierto ahora mismo conserva su fecha de inicio. Lo ya pagado no se
-- toca: `pagos` guarda su rango escrito, no lo recalcula.

-- El ancla de la cadena quincenal: el inicio del ciclo vigente, o sea el
-- puntero del candado mas catorce. Como el puntero solo avanza de bloque en
-- bloque (`confirmar_ciclo`), la rejilla que define es estable para siempre y
-- no hace falta guardarla en ninguna columna.
--
-- Sin puntero, o sin sesion (semilla, migraciones), la cadena se ancla en hoy.
create or replace function ancla_quincena()
 returns date
 language sql
 stable
 security definer
 set search_path to 'public'
as $function$
  select coalesce((select ultimo_ciclo_q_cerrado + 14 from ajustes where org_id = mi_org()),
                  hoy_local())
$function$;

-- Donde arranca la cadena de una organizacion nueva: la quincena natural en la
-- que cae `f`, o sea el dia 1 o el dia 15. Asi el primer bloque es "la base"
-- —el 1-14 o el 15-28— y a partir de ahi la cadena rueda de catorce en
-- catorce. Sin esto, una organizacion creada un martes 7 tendria bloques
-- 7-20, 21-3... que no se parecen a nada de lo que la gente espera ver.
create or replace function base_quincena(f date)
 returns date
 language sql
 immutable
as $function$
  select case when extract(day from f) <= 14
              then date_trunc('month', f)::date
              else (date_trunc('month', f) + interval '14 days')::date
         end
$function$;

-- Bloque en el que se cobra el dia `f`.
--
-- `floor` y no la division entera de Postgres, que trunca hacia cero: sin eso
-- una fecha anterior al ancla caeria en el bloque de al lado.
create or replace function periodo_inicio(f date, c ciclo_pago)
 returns date
 language sql
 stable
as $function$
  select case
    when c = 'mensual' then
      case when f = (date_trunc('month', f) + interval '1 month - 1 day')::date
           then (date_trunc('month', f) + interval '1 month')::date
           else  date_trunc('month', f)::date
      end
    else ancla_quincena() + (floor((f - ancla_quincena())::numeric / 14) * 14)::integer
  end
$function$;

create or replace function periodo_fin(f date, c ciclo_pago)
 returns date
 language sql
 stable
as $function$
  select case
    when c = 'mensual' then (periodo_inicio(f, c) + interval '1 month - 2 days')::date
    else periodo_inicio(f, c) + 13
  end
$function$;

-- Encadenado. `p_inicio` es siempre el inicio de un bloque, nunca una fecha
-- suelta, asi que aqui no hace falta el ancla.
create or replace function siguiente_periodo(p_inicio date, c ciclo_pago)
 returns date
 language sql
 immutable
as $function$
  select case when c = 'mensual' then (p_inicio + interval '1 month')::date
              else p_inicio + 14 end
$function$;

create or replace function periodo_anterior(p_inicio date, c ciclo_pago)
 returns date
 language sql
 immutable
as $function$
  select case when c = 'mensual' then (p_inicio - interval '1 month')::date
              else p_inicio - 14 end
$function$;

-- ============================================================================
-- 3 · Las tarifas tienen que ser mayores que cero
-- ============================================================================
--
-- La interfaz dejaba escribir 0 y numeros negativos en la tarifa por plaza, en
-- la tarifa por hora y en la del chofer. Se corrige tambien en las pantallas,
-- pero la comprobacion tiene que estar aqui: `adelantos`, `jornadas` y
-- `plazas_vehiculo` ya tienen su `check` y estas columnas no, y cualquiera con
-- la clave publica puede mandar el UPDATE directo saltandose el formulario.
--
-- `not valid` a proposito: obliga a las filas nuevas y a las que se modifiquen,
-- pero NO revisa las que ya existen. Las tres columnas nacieron con `default 0`
-- en el esquema original, asi que es muy probable que en una base con historia
-- haya filas a cero y un `check` normal haria fallar la migracion entera. Para
-- localizarlas:
--
--   select 'vehiculo' as que, id, nombre, tarifa_plaza from vehiculos where tarifa_plaza <= 0
--   union all
--   select 'trabajador', id, nombre, tarifa_hora from trabajadores where tarifa_hora <= 0;
--
-- Cuando eso salga vacio se pueden cerrar del todo con
-- `alter table ... validate constraint ...`.

alter table vehiculos    drop constraint if exists vehiculos_tarifa_positiva;
alter table vehiculos    add  constraint vehiculos_tarifa_positiva
  check (tarifa_plaza > 0) not valid;

alter table trabajadores drop constraint if exists trabajadores_tarifa_positiva;
alter table trabajadores add  constraint trabajadores_tarifa_positiva
  check (tarifa_hora > 0) not valid;

alter table ajustes      drop constraint if exists ajustes_tarifas_positivas;
alter table ajustes      add  constraint ajustes_tarifas_positivas
  check (tarifa_chofer > 0 and tarifa_temporal > 0) not valid;

-- `set_tarifas` daba por buenos el 0 y los negativos y los escribia. Ahora lo
-- dice con un mensaje que se puede enseñar, en vez de dejar que salte el check
-- con la jerga de Postgres.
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
  if p_chofer   is not null and p_chofer   <= 0 then
    raise exception 'La tarifa de chofer tiene que ser mayor que 0';
  end if;
  if p_temporal is not null and p_temporal <= 0 then
    raise exception 'La tarifa de temporales tiene que ser mayor que 0';
  end if;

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

-- ============================================================================
-- 4 · Un adelanto no se puede fechar en un ciclo ya cerrado
-- ============================================================================
--
-- Poder elegir la fecha es deliberado: un adelanto entregado el dia 28 y
-- anotado el 2 pertenece al ciclo del 28. Lo que no puede es caer en un ciclo
-- que ya se cobro. Ese adelanto no se pierde —el arrastre lo recoge en el pago
-- siguiente— pero se descuenta de un ciclo que no es el suyo y estira hacia
-- atras la etiqueta de ese recibo, con lo que el recibo viejo, ya entregado,
-- deja de cuadrar.
--
-- Va como disparador y no dentro de una funcion porque el adelanto entra por un
-- INSERT directo contra la tabla desde el navegador (`useEstajos.js`), no por
-- ninguna RPC: este es el unico sitio que lo cierra de verdad.
--
-- El criterio es `fecha >= ciclo_vigente(ciclo)`: el vigente es el bloque mas
-- antiguo que un administrador todavia no ha confirmado como cerrado, asi que
-- todo lo anterior es, por definicion, un ciclo terminado. Es el mismo candado
-- que ya gobierna los pagos, no un concepto nuevo.

create or replace function adelanto_en_ciclo_abierto()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_ciclo ciclo_pago;
  v_ini   date;
begin
  -- Sin sesion de usuario no hay ciclo que consultar: es la semilla, una
  -- migracion o `service_role`, igual que en `fijar_org()`.
  if mi_org() is null then return new; end if;

  -- La furgoneta solo tiene ciclo quincenal; el empleado, el de su ficha.
  select coalesce((select payment_period from trabajadores where id = new.trabajador_id),
                  'quincenal')
    into v_ciclo;

  v_ini := ciclo_vigente(v_ciclo);

  if new.fecha < v_ini then
    raise exception 'Ese ciclo ya esta cerrado: el adelanto no puede ser anterior al %', v_ini
      using errcode = 'P0001';
  end if;

  return new;
end $function$;

drop trigger if exists trg_adelanto_ciclo_abierto on adelantos;
create trigger trg_adelanto_ciclo_abierto
  before insert or update of fecha on adelantos
  for each row execute function adelanto_en_ciclo_abierto();

-- La organizacion nueva arranca con la cadena sobre la base 1-14 / 15-28, no
-- sobre el dia suelto en que se creo. Es el unico cambio respecto a 0012.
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

  if p_tarifa_chofer <= 0 or p_tarifa_temporal <= 0 then
    raise exception 'Las tarifas tienen que ser mayores que 0';
  end if;

  insert into organizaciones (nombre) values (p_nombre) returning id into v_org;

  -- El ultimo ciclo cerrado es el anterior al que esta corriendo: se empieza a
  -- cobrar por el bloque en curso, no por el historico.
  insert into ajustes (org_id, tarifa_chofer, tarifa_temporal,
                       ultimo_ciclo_q_cerrado, ultimo_ciclo_m_cerrado)
  values (v_org, p_tarifa_chofer, p_tarifa_temporal,
          periodo_anterior(base_quincena(hoy_local()), 'quincenal'),
          periodo_anterior(periodo_inicio(hoy_local(), 'mensual'), 'mensual'));

  insert into perfiles (user_id, org_id, rol) values (v_user, v_org, 'admin');

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, v_user, 'org.creada', 'organizacion', v_org,
          jsonb_build_object('nombre', p_nombre, 'admin', p_correo_admin));

  return v_org;
end $function$;

grant execute on function base_quincena(date) to anon, authenticated, service_role;
grant execute on function crear_organizacion(text, text, numeric, numeric) to anon, authenticated, service_role;
grant execute on function ancla_quincena() to anon, authenticated, service_role;
grant execute on function periodo_inicio(date, ciclo_pago) to anon, authenticated, service_role;
grant execute on function periodo_fin(date, ciclo_pago) to anon, authenticated, service_role;
grant execute on function siguiente_periodo(date, ciclo_pago) to anon, authenticated, service_role;
grant execute on function periodo_anterior(date, ciclo_pago) to anon, authenticated, service_role;
grant execute on function set_tarifas(numeric, numeric) to anon, authenticated, service_role;

notify pgrst, 'reload schema';


-- ─────────────────────────────────────────────────────────────
-- 0016_acompletar_jornada.sql
-- ─────────────────────────────────────────────────────────────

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


-- ─────────────────────────────────────────────────────────────
-- 0017_encargado_a_bordo.sql
-- ─────────────────────────────────────────────────────────────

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


-- ─────────────────────────────────────────────────────────────
-- 0018_mes_natural_y_ancla.sql
-- ─────────────────────────────────────────────────────────────

-- Dos ajustes de calendario, pedidos tras el despliegue.
--
--   1. El mensual pasa a ser el MES NATURAL COMPLETO. Se acumula del 1 al
--      ultimo dia del mes y se paga el 1 del mes siguiente.
--   2. La cadena quincenal se realinea: el bloque abierto ahora mismo empieza
--      el 17 de agosto de 2026.
--
-- La 1 son dos funciones; la 2 es un dato. Nada mas cambia: `ciclo_vigente`,
-- `confirmar_ciclo`, `periodos_activos`, `liquidar_*` y `crear_organizacion`
-- se apoyan en `periodo_inicio`/`periodo_fin` y siguen a lo suyo.

-- ============================================================================
-- 1 · El mensual es el mes entero
-- ============================================================================
--
-- 0015 cortaba el PENULTIMO dia y pagaba el ultimo, asi que el ultimo dia del
-- mes no tenia bloque propio: arrastraba al mes siguiente. Eso desaparece.
--
--    mes de 31 dias   acumula 1-31, se paga el 1 del mes siguiente
--    mes de 30 dias   acumula 1-30, se paga el 1 del mes siguiente
--    febrero de 28    acumula 1-28, se paga el 1 de marzo
--
-- El dia de pago sigue quedando fuera del bloque por construccion, sin tener
-- que escribirlo en ningun sitio: `liquidar_*` y `confirmar_ciclo` exigen
-- `hoy_local() > periodo_fin`, y el primer dia en que eso se cumple para un
-- bloque que acaba el ultimo dia del mes es justo el 1 del mes siguiente.

create or replace function periodo_inicio(f date, c ciclo_pago)
 returns date
 language sql
 stable
as $function$
  select case
    -- Sin caso especial para el ultimo dia del mes: ya no arrastra, cae en su
    -- propio mes como cualquier otro dia.
    when c = 'mensual' then date_trunc('month', f)::date
    else ancla_quincena() + (floor((f - ancla_quincena())::numeric / 14) * 14)::integer
  end
$function$;

create or replace function periodo_fin(f date, c ciclo_pago)
 returns date
 language sql
 stable
as $function$
  select case
    when c = 'mensual' then (periodo_inicio(f, c) + interval '1 month - 1 day')::date
    else periodo_inicio(f, c) + 13
  end
$function$;

-- ============================================================================
-- 2 · La quincena vigente empieza el 17 de agosto de 2026
-- ============================================================================
--
-- La cadena quincenal no vive en una columna de fechas: la define el puntero
-- del candado. `ancla_quincena()` es `ultimo_ciclo_q_cerrado + 14`, o sea el
-- inicio del bloque abierto. Para que ese bloque empiece el 17 de agosto, el
-- puntero tiene que quedar catorce dias antes: el 3 de agosto.
--
-- A partir de ahi la cadena rueda sola:
--
--    17 - 30 ago   (se cobra desde el 31)
--    31 ago - 13 sep
--    14 - 27 sep
--    28 sep - 11 oct ...
--
-- El `where` es el que hace que volver a pasar esta migracion sea inofensivo:
-- en cuanto se confirme el bloque del 17 el puntero avanzara solo, y entonces
-- esta linea ya no toca nada. Sin el, re-aplicar el fichero reabriria un ciclo
-- que ya se cerro y se podria pagar dos veces.

do $$
declare
  v_inicio date := date '2026-08-17';   -- el unico numero que hay que cambiar
  v_n      int;
begin
  -- `is null or` no es adorno: con la columna nula, `NULL < v_inicio` no es
  -- falso sino nulo, la fila no entra en el where y el puntero se queda sin
  -- sembrar. Y sin puntero, `ancla_quincena()` ancla la cadena en hoy, que es
  -- como el bloque acaba empezando el dia en que uno mira la pantalla.
  update ajustes
     set ultimo_ciclo_q_cerrado = v_inicio - 14
   where ultimo_ciclo_q_cerrado is null
      or ultimo_ciclo_q_cerrado < v_inicio;
  get diagnostics v_n = row_count;

  if v_n > 0 then
    raise notice 'Cadena quincenal realineada: el bloque abierto va del % al %',
      v_inicio, v_inicio + 13;
  else
    raise notice 'Cadena quincenal sin tocar: el puntero ya esta en % o mas alla', v_inicio;
  end if;
end $$;


-- ─────────────────────────────────────────────────────────────
-- 0019_horas_central_plus_chofer.sql
-- ─────────────────────────────────────────────────────────────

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


-- ─────────────────────────────────────────────────────────────
-- 0020_parte_liberado_y_pin_visible.sql
-- ─────────────────────────────────────────────────────────────

-- ============================================================================
-- 0020 · Dos arreglos sueltos
-- ============================================================================
--
--   1. Al borrar en Central todas las jornadas de un dia, la ficha del `parte`
--      sobrevivia con su `enviado_at` puesto. El encargado volvia a esa fecha
--      y seguia viendo la furgoneta "ya enviada", sin poder reenviarla.
--   2. Central ve el PIN entero, no los dos ultimos digitos. Para eso hay que
--      guardarlo en claro: bcrypt no se deshace.

-- ============================================================================
-- 1 · El parte se borra cuando se queda sin nada dentro
-- ============================================================================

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
      -- Un dia sin nadie a bordo no es un dia de cero euros: es que no salio.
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

-- Los partes que ya quedaron atascados antes de este cambio: vacios por
-- dentro y todavia marcados como enviados.
delete from partes p
 where not exists (select 1 from jornadas j where j.parte_id = p.id)
   and not exists (select 1 from temporales t where t.parte_id = p.id)
   and not exists (select 1 from plazas_vehiculo pv where pv.parte_id = p.id);

-- ============================================================================
-- 2 · El PIN entero a la vista en Central
-- ============================================================================
--
-- El hash se queda: es lo que compara `verificar_pin`. Al lado va el PIN en
-- claro, que solo sale por `pines_activos()` — SECURITY DEFINER y con
-- `es_admin()` dentro. Es un PIN de cuatro cifras para entrar a fichar
-- horas, no una contrasena.

alter table pines_encargado add column if not exists pin_claro text;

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

  select p.user_id into v_user from perfiles p
  where p.trabajador_id = p_trabajador and p.org_id = v_org;

  if v_user is null then
    v_user   := gen_random_uuid();
    v_correo := 'encargado.' || p_trabajador::text || '@estajos.local';

    -- Las columnas de token van a cadena vacia a proposito: GoTrue las
    -- lee como texto plano y un NULL rompe la lectura de la fila entera.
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

  insert into pines_encargado (org_id, trabajador_id, pin_hash, pin_ultimos, pin_claro)
  values (v_org, p_trabajador, crypt(v_pin, gen_salt('bf', 10)), right(v_pin, 2), v_pin);

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id)
  values (v_org, auth.uid(), 'pin.generado', 'trabajador', p_trabajador);

  return v_pin;
end $function$;

-- Sale una columna nueva, asi que la firma cambia y hay que tirarla antes.
drop function if exists pines_activos();

create or replace function pines_activos()
 returns table(trabajador_id uuid, nombre text, ultimos text, pin text, expira_at timestamptz)
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select pe.trabajador_id,
         (t.nombre || ' ' || t.apellido) as nombre,
         pe.pin_ultimos,
         pe.pin_claro,
         pe.expira_at
  from pines_encargado pe
  join trabajadores t on t.id = pe.trabajador_id
  where pe.activo and pe.expira_at > now()
    and pe.org_id = mi_org() and es_admin()
  order by t.nombre
$function$;

grant execute on function pines_activos() to anon, authenticated, service_role;


-- ─────────────────────────────────────────────────────────────
-- 0021_pines_sin_caducidad_y_chofer_configurable.sql
-- ─────────────────────────────────────────────────────────────

-- ============================================================================
-- 0021 · Los PINes dejan de caducar y la regla del chofer se toca desde Central
-- ============================================================================
--
--   1. `pines_encargado.expira_at` nacia a 30 dias. Pasado ese plazo el PIN
--      desaparecia de la lista y dejaba de abrir Campo sin que nadie lo
--      borrara. Ahora no caduca: dura hasta que se genera otro o se da de baja
--      al encargado, que son las dos formas de retirarlo a proposito.
--   2. `umbral_chofer` y `plus_chofer` los sembro 0019 y no habia pantalla que
--      los tocara. `set_tarifas` los admite ahora, que es lo que usa Central.
--
-- Los temporales ya dejaron de borrarse cada noche en 0019 (seccion 7). Aqui no
-- se toca: siguen hasta que la purga de 60 dias se los lleva.

-- ============================================================================
-- 1 · El PIN no caduca
-- ============================================================================
--
-- `'infinity'` en vez de quitar la columna o las comprobaciones: `verificar_pin`
-- y `pines_activos()` filtran por `expira_at > now()` y siguen valiendo tal
-- cual. Si algun dia vuelve a hacer falta caducidad, es un UPDATE.

alter table pines_encargado alter column expira_at set default 'infinity'::timestamptz;

-- Los que ya estan puestos, incluidos los que caducaron solos: vuelven a valer.
update pines_encargado set expira_at = 'infinity'::timestamptz
where activo and expira_at <> 'infinity'::timestamptz;

comment on column pines_encargado.expira_at is
  'Desde 0021 nace a infinity: el PIN no caduca. Se retira poniendo activo=false (generar otro, o dar de baja al encargado).';

-- ============================================================================
-- 2 · El umbral y el plus del chofer, editables
-- ============================================================================
--
-- La regla, recordatorio de 0019: quien cobre MENOS de `umbral_chofer` €/h se
-- lleva `plus_chofer` € el dia que conduce. El plus se congela en la jornada al
-- registrarla, asi que cambiar estos numeros no reescribe lo de ayer.
--
-- Se aceptan >= 0: `plus_chofer = 0` es la forma de apagar la regla sin
-- migracion. `tarifa_chofer` sigue sin uso desde 0019.

-- Cambia la firma (dos parametros mas), asi que hay que tirar la vieja.
drop function if exists set_tarifas(numeric, numeric);

create or replace function set_tarifas(
  p_chofer   numeric default null,
  p_temporal numeric default null,
  p_umbral   numeric default null,
  p_plus     numeric default null)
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
  if p_chofer   is not null and p_chofer   <= 0 then
    raise exception 'La tarifa de chofer tiene que ser mayor que 0';
  end if;
  if p_temporal is not null and p_temporal <= 0 then
    raise exception 'La tarifa de temporales tiene que ser mayor que 0';
  end if;
  if p_umbral is not null and p_umbral < 0 then
    raise exception 'El umbral de chofer no puede ser negativo';
  end if;
  if p_plus is not null and p_plus < 0 then
    raise exception 'El plus de chofer no puede ser negativo';
  end if;

  insert into ajustes (org_id, tarifa_chofer, tarifa_temporal, umbral_chofer, plus_chofer)
  values (v_org, coalesce(p_chofer, 10.00), coalesce(p_temporal, 8.00),
                 coalesce(p_umbral, 7.00),  coalesce(p_plus, 6.00))
  on conflict (org_id) do update set
    tarifa_chofer   = coalesce(p_chofer,   ajustes.tarifa_chofer),
    tarifa_temporal = coalesce(p_temporal, ajustes.tarifa_temporal),
    umbral_chofer   = coalesce(p_umbral,   ajustes.umbral_chofer),
    plus_chofer     = coalesce(p_plus,     ajustes.plus_chofer),
    actualizado_at  = now();

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'tarifas.cambiadas', 'ajustes', v_org,
          jsonb_build_object('chofer', p_chofer, 'temporal', p_temporal,
                             'umbral', p_umbral, 'plus', p_plus));
end $function$;

grant execute on function set_tarifas(numeric, numeric, numeric, numeric) to anon, authenticated, service_role;

notify pgrst, 'reload schema';


-- ─────────────────────────────────────────────────────────────
-- 0022_temporales_ocupan_plaza.sql
-- ─────────────────────────────────────────────────────────────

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


-- ─────────────────────────────────────────────────────────────
-- Comprobación final: todo debe salir OK.
-- ─────────────────────────────────────────────────────────────

-- Pega esto en el SQL Editor de Supabase. No cambia nada: solo dice si las
-- migraciones 0008 a 0015 estan puestas. Todo debe salir 'OK'.
select '0008 · set_tarifas existe' as comprobacion,
       case when exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                         where n.nspname = 'public' and p.proname = 'set_tarifas')
            then 'OK' else 'FALTA' end as estado
union all
select '0008 · verificar_pin limpia los fallos',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'verificar_pin') like '%delete from intentos_pin%'
            then 'OK' else 'FALTA' end
union all
select '0009 · las 3 vistas con security_invoker',
       case when (select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
                  where n.nspname = 'public' and c.relkind = 'v'
                    and c.relname in ('v_jornadas_detalle','v_saldo_trabajador','v_saldo_vehiculo')
                    and array_to_string(c.reloptions, ',') like '%security_invoker=%on%') = 3
            then 'OK' else 'FALTA' end
union all
select '0009 · los 3 disparadores de lo liquidado',
       case when (select count(*) from pg_trigger
                  where tgname = 'trg_proteger_liquidado' and not tgisinternal) = 3
            then 'OK' else 'FALTA' end
union all
select '0010 · verificar_pin cerrada a anon',
       case when has_function_privilege('anon', 'public.verificar_pin(text,text)', 'execute')
            then 'FALTA' else 'OK' end
union all
select '0010 · verificar_pin cerrada a authenticated',
       case when has_function_privilege('authenticated', 'public.verificar_pin(text,text)', 'execute')
            then 'FALTA' else 'OK' end
union all
select '0010 · verificar_pin abierta a service_role',
       case when has_function_privilege('service_role', 'public.verificar_pin(text,text)', 'execute')
            then 'OK' else 'ROTO: la Edge Function no podra entrar' end
union all
select '0011 · hoy_local existe',
       case when exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                         where n.nspname = 'public' and p.proname = 'hoy_local')
            then 'OK' else 'FALTA' end
union all
-- La sonda de 0011 buscaba el texto 'cerro a medianoche' dentro de
-- `enviar_parte`. 0016 cambio ese mensaje y la reescribio entera, asi que la
-- sonda daba FALTA sobre una base perfectamente al dia. Lo que comprobaba lo
-- comprueba ahora la fila '0016 · un parte enviado no se rehace desde campo'.
-- 0019 sustituyo la regla de 0011: conducir ya no sube la tarifa por hora, da
-- un plus fijo a quien no llega al umbral. Lo ya registrado con la regla vieja
-- conserva su tarifa congelada y no se toca.
select '0019 · conducir da un plus, no cambia la tarifa',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'enviar_parte') like '%v_umbral then v_plus%'
            then 'OK' else 'DESACTUALIZADA: vuelve a pasar 0019_horas_central_plus_chofer.sql' end
union all
select '0019 · la vista suma lo que añade Central y el plus',
       case when (select pg_get_viewdef('v_jornadas_detalle'::regclass)) like '%horas_central%'
             and (select pg_get_viewdef('v_jornadas_detalle'::regclass)) like '%plus_chofer%'
            then 'OK' else 'ROTO: la nomina no cuenta lo de Central ni el plus' end
union all
select '0020 · borrar_jornadas libera el parte vacio',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'borrar_jornadas') like '%delete from partes%'
            then 'OK' else 'DESACTUALIZADA: vuelve a pasar 0020_parte_liberado_y_pin_visible.sql' end
union all
select '0020 · Central ve el PIN entero',
       case when exists (select 1 from information_schema.columns
                         where table_schema = 'public' and table_name = 'pines_encargado'
                           and column_name = 'pin_claro')
             and (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'pines_activos') like '%pin_claro%'
            then 'OK' else 'FALTA: vuelve a pasar 0020_parte_liberado_y_pin_visible.sql' end
union all
select '0019 · borrar_jornadas y estado_jornada existen',
       case when (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public'
                    and p.proname in ('borrar_jornadas', 'estado_jornada')) = 2
            then 'OK' else 'FALTA' end
union all
select '0012 · los punteros del candado de ciclos',
       case when (select count(*) from information_schema.columns
                  where table_schema = 'public' and table_name = 'ajustes'
                    and column_name in ('ultimo_ciclo_q_cerrado','ultimo_ciclo_m_cerrado')) = 2
            then 'OK' else 'FALTA' end
union all
select '0012 · confirmar_ciclo existe',
       case when exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                         where n.nspname = 'public' and p.proname = 'confirmar_ciclo')
            then 'OK' else 'FALTA' end
union all
select '0012 · liquidar_trabajador liquida por rango',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'liquidar_trabajador') like '%between v_ini and v_fin%'
            then 'OK' else 'ROTO: barre todo lo pendiente y la etiqueta miente' end
union all
select '0012 · la baja liquida antes de desactivar',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'dar_baja_trabajador') like '%liquidar_trabajador%'
            then 'OK' else 'ROTO: la deuda pendiente se esconde al dar de baja' end
union all
select '0012 · el cambio de periodicidad se difiere',
       case when exists (select 1 from pg_trigger
                         where tgname = 'trg_diferir_cambio_periodicidad' and not tgisinternal)
            then 'OK' else 'FALTA' end
union all
-- Ojo con el caso vacio: la primera version preguntaba `not exists (... from
-- ajustes where puntero is null)`, y sobre una tabla `ajustes` SIN FILAS eso es
-- cierto, o sea 'OK'. Una organizacion sin fila de ajustes pasaba la revision
-- con la nomina anclada en el dia en que se mirase la pantalla.
select '0012 · todas las organizaciones con el candado sembrado',
       case when not exists (select 1 from organizaciones) then 'OK'
            when exists (select 1 from organizaciones o
                         where not exists (select 1 from ajustes a where a.org_id = o.id))
              then 'FALTA: hay una organizacion sin fila en ajustes, mira reparar-despliegue.sql'
            when exists (select 1 from ajustes
                         where ultimo_ciclo_q_cerrado is null or ultimo_ciclo_m_cerrado is null)
              then 'FALTA: puntero de ciclo sin sembrar'
            else 'OK' end
union all
select '0013 · una jornada tiene que valer algo',
       case when exists (select 1 from pg_constraint where conname = 'jornadas_algo_que_pagar')
            then 'OK' else 'FALTA' end
union all
select '0013 · un dia de furgoneta lleva entre 1 y 99 plazas',
       case when exists (select 1 from pg_constraint where conname = 'plazas_vehiculo_plazas_rango')
            then 'OK' else 'FALTA' end
union all
select '0013 · dia_corte_mensual retirado',
       case when not exists (select 1 from information_schema.columns
                             where table_schema = 'public' and table_name = 'ajustes'
                               and column_name = 'dia_corte_mensual')
            then 'OK' else 'FALTA' end
union all
select '0013 · purga y borrado de temporales existen',
       case when (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public'
                    and p.proname in ('purgar_liquidados', 'borrar_temporales_pasados')) = 2
            then 'OK' else 'FALTA' end
union all
-- `cron.job` se resuelve al ANALIZAR la consulta, no al ejecutarla, asi que
-- nombrarla directamente rompe el script entero donde no este pg_cron. Con
-- query_to_xml la consulta es una cadena y solo se mira si hace falta.
-- Desde 0019 la tarea nocturna es UNA: `estajos-purga`. La de temporales se
-- desprogramo a proposito — ya no se borran cada noche, duran los 60 dias.
select '0019 · la tarea nocturna de purga programada',
       case when not exists (select 1 from pg_extension where extname = 'pg_cron')
              then 'SIN pg_cron: activalo en Database -> Extensions y vuelve a pasar 0013'
            when (xpath('/row/c/text()',
                  query_to_xml('select count(*) as c from cron.job where jobname = ''estajos-purga''',
                               false, true, '')))[1]::text::int = 1
              then 'OK'
            else 'FALTA: vuelve a pasar 0013 con pg_cron ya activo' end
union all
select '0019 · los temporales ya no se borran cada noche',
       case when not exists (select 1 from pg_extension where extname = 'pg_cron')
              then 'OK'
            when (xpath('/row/c/text()',
                  query_to_xml('select count(*) as c from cron.job where jobname = ''estajos-temporales''',
                               false, true, '')))[1]::text::int = 0
              then 'OK'
            else 'FALTA: sigue programada, vuelve a pasar 0019' end
union all
select '0013 · el sobrante de adelantos no se pierde',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'liquidar_trabajador') like '%Sobrante de adelantos%'
            then 'OK' else 'ROTO: un neto negativo borra la deuda' end
union all
select '0014 · la contraseña de panico esta puesta',
       case when not exists (select 1 from ajustes where panico_hash is null)
            then 'OK' else 'FALTA: alguna organizacion sin contraseña' end
union all
select '0014 · activar_panico cerrada a anon',
       case when has_function_privilege('anon', 'public.activar_panico(text)', 'execute')
            then 'FALTA' else 'OK' end
union all
-- El corte tiene que alcanzar al pseudo-rol PUBLIC: Postgres le concede USAGE
-- del esquema y EXECUTE de las funciones por defecto, asi que quitarselo solo a
-- anon y authenticated NO les quita nada. La primera version de 0014 no lo
-- hacia: el boton parecia funcionar y no cortaba.
select '0014 · el corte alcanza a PUBLIC',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'activar_panico')
                 like '%revoke usage on schema public from public%'
            then 'OK' else 'DESACTUALIZADA: vuelve a pasar 0014_panico.sql, el corte no corta' end
union all
-- Igual para 0012: la primera version no sembraba el candado al crear la
-- organizacion, y el ciclo vigente avanzaba solo al llegar a cero.
select '0012 · crear_organizacion siembra el candado',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'crear_organizacion')
                 like '%ultimo_ciclo_q_cerrado%'
            then 'OK' else 'DESACTUALIZADA: vuelve a pasar 0012_ciclos.sql' end
union all
-- La sonda del corte se lanza SIN sesion, asi que corre como `anon`. Si esta
-- fila falla, la pantalla de login se queda en el logo con la base intacta.
select '0014 · anon puede llamar a hoy_local (sonda del corte)',
       case when has_function_privilege('anon', 'public.hoy_local()', 'execute')
            then 'OK' else 'ROTO: la pantalla de login se quedara bloqueada' end
union all
-- 0015: el quincenal paga siempre 14 dias (bloques rodantes). Si esta fila
-- falla, el bloque 1-14 sigue tragandose los dias 29, 30 y 31 y paga 17.
select '0015 · el quincenal paga siempre 14 dias',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'periodo_inicio') like '%ancla_quincena%'
            then 'OK' else 'DESACTUALIZADA: vuelve a pasar 0015_correcciones.sql' end
union all
-- 0018: el mensual es el mes natural completo y se paga el 1 del siguiente.
-- (0015 lo cortaba el penultimo dia; esa regla ya no vale.)
select '0018 · el mensual es el mes completo',
       case when periodo_fin('2026-03-20', 'mensual') = '2026-03-31'
             and periodo_inicio('2026-03-31', 'mensual') = '2026-03-01'
            then 'OK' else 'DESACTUALIZADA: vuelve a pasar 0018_mes_natural_y_ancla.sql' end
union all
select '0015 · las tarifas no admiten 0 ni negativos',
       case when (select count(*) from pg_constraint
                  where conname in ('vehiculos_tarifa_positiva','trabajadores_tarifa_positiva',
                                    'ajustes_tarifas_positivas')) = 3
            then 'OK' else 'FALTA' end
union all
select '0015 · el adelanto no entra en un ciclo cerrado',
       case when exists (select 1 from pg_trigger
                         where tgname = 'trg_adelanto_ciclo_abierto' and not tgisinternal)
            then 'OK' else 'FALTA' end
union all
-- Informativa, no es un fallo: las filas con tarifa 0 anteriores a 0015 siguen
-- ahi (el check entro como NOT VALID para no romper el despliegue). Mientras
-- haya, esas fichas no se pueden guardar sin ponerles tarifa.
select '0015 · tarifas a 0 heredadas',
       case when (select count(*) from vehiculos where tarifa_plaza <= 0)
               + (select count(*) from trabajadores where tarifa_hora <= 0 and activo) = 0
            then 'OK'
            else 'REVISAR: hay fichas con tarifa 0, mira BACKEND/scripts/reparar-despliegue.sql' end
union all
select '0016 · completar_jornada existe',
       case when exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                         where n.nspname = 'public' and p.proname = 'completar_jornada')
            then 'OK' else 'FALTA' end
union all
-- Si esta fila falla, el parte de una furgoneta se puede volver a registrar
-- encima del que ya habia, borrando las jornadas del dia.
select '0016 · un parte enviado no se rehace desde campo',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'enviar_parte') like '%no se rehace%'
            then 'OK' else 'FALTA: vuelve a pasar 0016_acompletar_jornada.sql' end
union all
select '0016 · el encargado no edita jornadas por su cuenta',
       case when not exists (select 1 from pg_policies
                             where schemaname = 'public' and tablename = 'jornadas'
                               and policyname = 'jornadas_encargado')
            then 'OK' else 'FALTA' end
union all
select '0017 · partes.registrado_por existe',
       case when exists (select 1 from information_schema.columns
                         where table_schema = 'public' and table_name = 'partes'
                           and column_name = 'registrado_por')
            then 'OK' else 'FALTA' end
union all
-- Si esta fila falla, el encargado del parte lo sigue poniendo la sesion del
-- PIN y el interruptor de la pantalla no se guarda en ningun sitio.
select '0017 · el encargado a bordo se marca a mano',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'enviar_parte') like '%es_encargado%'
            then 'OK' else 'FALTA: vuelve a pasar 0017_encargado_a_bordo.sql' end
union all
-- Todo parte de furgoneta tiene que saber de quien es, o su encargado no
-- podra acompletarlo nunca.
select '0017 · ningun parte de furgoneta sin dueño',
       case when not exists (select 1 from partes
                             where vehiculo_id is not null and enviado_at is not null
                               and registrado_por is null)
            then 'OK' else 'REVISAR: hay partes sin registrado_por' end
union all
-- 0021: el PIN ya no caduca a los 30 dias. Si esta fila falla, los PINes que
-- se generen a partir de ahora se apagaran solos al mes.
select '0021 · los PINes no caducan',
       case when (select column_default from information_schema.columns
                  where table_schema = 'public' and table_name = 'pines_encargado'
                    and column_name = 'expira_at') like '%infinity%'
            then 'OK' else 'FALTA: vuelve a pasar 0021_pines_sin_caducidad_y_chofer_configurable.sql' end
union all
select '0021 · ningun PIN activo caducado',
       case when not exists (select 1 from pines_encargado where activo and expira_at <= now())
            then 'OK' else 'REVISAR: hay PINes activos ya caducados, vuelve a pasar 0021' end
union all
-- Si esta fila falla, la pantalla de chofer de Central guarda y no cambia nada.
select '0021 · set_tarifas admite umbral y plus',
       case when exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                         where n.nspname = 'public' and p.proname = 'set_tarifas'
                           and p.pronargs = 4)
            then 'OK' else 'FALTA: vuelve a pasar 0021_pines_sin_caducidad_y_chofer_configurable.sql' end
union all
-- 0022: si esta fila falla, la furgoneta vuelve a cobrar solo por la gente en
-- nomina y los temporales viajan gratis.
select '0022 · el temporal ocupa plaza',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'enviar_parte') like '%v_ocupadas%'
             and exists (select 1 from pg_trigger where tgname = 'trg_recontar_plazas' and not tgisinternal)
            then 'OK' else 'FALTA: vuelve a pasar 0022_temporales_ocupan_plaza.sql' end
union all
-- Si esto sale 'PANICO ACTIVO' es que el corte esta puesto: para volver a
-- abrir, BACKEND/scripts/restablecer-acceso.sql.
select '0014 · la aplicacion tiene acceso (no hay corte activo)',
       case when has_schema_privilege('authenticated', 'public', 'usage')
             and has_table_privilege('authenticated', 'trabajadores', 'select')
            then 'OK' else 'PANICO ACTIVO' end
order by 1;
