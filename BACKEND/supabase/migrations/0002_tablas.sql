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
