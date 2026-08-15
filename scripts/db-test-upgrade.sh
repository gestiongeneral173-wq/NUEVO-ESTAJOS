#!/usr/bin/env bash
# Comprueba la ruta de actualización: aplica las migraciones antiguas
# (otrosupa/), luego `adaptar-desde-otrosupa.sql` y las funciones nuevas, y
# ejecuta encima la misma prueba de RLS que la instalación limpia.
#
#   npm run db:test:upgrade
set -euo pipefail

cd "$(dirname "$0")/.."
RUNTIME="${CONTAINER_RUNTIME:-}"
if [ -z "$RUNTIME" ]; then
  if command -v podman >/dev/null 2>&1; then RUNTIME=podman
  elif command -v docker >/dev/null 2>&1; then RUNTIME=docker
  else echo "Hace falta podman o docker" >&2; exit 1
  fi
fi

if [ ! -d otrosupa/migrations ]; then
  echo "No está otrosupa/migrations: nada que actualizar. Saltando." >&2
  exit 0
fi

NOMBRE=estajos-db-upgrade
IMAGEN=docker.io/library/postgres:16-alpine

limpiar() { $RUNTIME rm -f "$NOMBRE" >/dev/null 2>&1 || true; }
trap limpiar EXIT
limpiar

$RUNTIME run --rm -d --name "$NOMBRE" \
  -e POSTGRES_PASSWORD=x -e POSTGRES_DB=estajos \
  -v "$PWD/supabase:/sb:z" -v "$PWD/otrosupa:/viejo:z" "$IMAGEN" >/dev/null

printf 'esperando a postgres'
for _ in $(seq 1 60); do
  if $RUNTIME exec "$NOMBRE" psql -U postgres -d estajos -c 'select 1' >/dev/null 2>&1; then
    echo " listo"; break
  fi
  printf '.'; sleep 1
done

psql_() { $RUNTIME exec -i "$NOMBRE" psql -U postgres -d estajos -q -v ON_ERROR_STOP=1 "$@"; }

psql_ <<'SQL'
create schema if not exists extensions;
create schema if not exists auth;
do $$ begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then create role anon nologin; end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then create role authenticated nologin; end if;
  if not exists (select 1 from pg_roles where rolname = 'service_role') then create role service_role nologin bypassrls; end if;
end $$;
create table auth.users (
  id uuid primary key, instance_id uuid, aud text, role text, email text unique,
  encrypted_password text, email_confirmed_at timestamptz,
  raw_app_meta_data jsonb, raw_user_meta_data jsonb,
  confirmation_token text, recovery_token text, email_change text, email_change_token_new text,
  created_at timestamptz, updated_at timestamptz
);
create table auth.identities (
  id uuid primary key, user_id uuid references auth.users(id) on delete cascade,
  provider_id text, identity_data jsonb, provider text,
  created_at timestamptz, updated_at timestamptz
);
create or replace function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;
grant usage on schema auth to anon, authenticated, service_role;
SQL

echo "--- migraciones antiguas ---"
for f in otrosupa/migrations/*.sql; do
  echo "  $(basename "$f")"
  psql_ -f "/viejo/migrations/$(basename "$f")"
done

echo "--- histórico sobre la base vieja ---"
psql_ -f /sb/tests/legado-antes.sql

# Se aplica el MISMO fichero único que se pega en el editor SQL, para que
# lo probado sea exactamente lo que se usa.
echo "--- adaptación (fichero único) ---"
node scripts/gen-actualizacion.mjs
psql_ -f /sb/ACTUALIZAR-supabase-existente.sql

# Y otra vez, porque debe poder ejecutarse dos veces sin romper nada.
echo "--- otra vez, para comprobar que es idempotente ---"
psql_ -f /sb/ACTUALIZAR-supabase-existente.sql

echo "--- el histórico tras migrar ---"
$RUNTIME exec -i "$NOMBRE" psql -U postgres -d estajos -t -A -v ON_ERROR_STOP=1 \
  -f /sb/tests/legado-despues.sql | grep -v '^$' | tail -1

echo "--- API que usa el front ---"
$RUNTIME exec -i "$NOMBRE" psql -U postgres -d estajos -t -A -v ON_ERROR_STOP=1 \
  -f /sb/tests/api-front.sql | grep -v '^$' | tail -1

echo "--- aislamiento ---"
$RUNTIME exec -i "$NOMBRE" psql -U postgres -d estajos -t -A -v ON_ERROR_STOP=1 -f /sb/tests/rls.sql \
  | grep -v '^$' | tail -1
