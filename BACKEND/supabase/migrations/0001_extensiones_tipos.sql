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
