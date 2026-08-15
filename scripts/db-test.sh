#!/usr/bin/env bash
# Aplica las migraciones sobre un Postgres limpio y ejecuta la prueba de RLS.
#
#   npm run db:test
#
# Necesita podman o docker. Levanta un contenedor efimero, monta lo justo
# de Supabase (esquema auth, roles, auth.uid()) y lo tira al terminar.
set -euo pipefail

cd "$(dirname "$0")/.."
RUNTIME="${CONTAINER_RUNTIME:-}"
if [ -z "$RUNTIME" ]; then
  if command -v podman >/dev/null 2>&1; then RUNTIME=podman
  elif command -v docker >/dev/null 2>&1; then RUNTIME=docker
  else echo "Hace falta podman o docker" >&2; exit 1
  fi
fi

NOMBRE=estajos-db-test
IMAGEN=docker.io/library/postgres:16-alpine

limpiar() { $RUNTIME rm -f "$NOMBRE" >/dev/null 2>&1 || true; }
trap limpiar EXIT
limpiar

$RUNTIME run --rm -d --name "$NOMBRE" \
  -e POSTGRES_PASSWORD=x -e POSTGRES_DB=estajos \
  -v "$PWD/supabase:/sb:z" "$IMAGEN" >/dev/null

printf 'esperando a postgres'
for _ in $(seq 1 60); do
  if $RUNTIME exec "$NOMBRE" psql -U postgres -d estajos -c 'select 1' >/dev/null 2>&1; then
    echo " listo"
    break
  fi
  printf '.'
  sleep 1
done

psql_() { $RUNTIME exec -i "$NOMBRE" psql -U postgres -d estajos -q -v ON_ERROR_STOP=1 "$@"; }

# Lo justo de Supabase para que las migraciones se apliquen tal cual.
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
-- En Supabase auth.uid() sale del JWT; aqui, de una variable de sesion.
create or replace function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;
grant usage on schema auth to anon, authenticated, service_role;
SQL

for f in supabase/migrations/*.sql; do
  echo "aplicando $(basename "$f")"
  psql_ -f "/sb/migrations/$(basename "$f")"
done

echo "--- API que usa el front ---"
$RUNTIME exec -i "$NOMBRE" psql -U postgres -d estajos -t -A -v ON_ERROR_STOP=1 \
  -f /sb/tests/api-front.sql | grep -v '^$' | tail -1

echo "--- aislamiento ---"
$RUNTIME exec -i "$NOMBRE" psql -U postgres -d estajos -t -A -v ON_ERROR_STOP=1 -f /sb/tests/rls.sql \
  | grep -v '^$' | tail -1
