#!/usr/bin/env bash
# Aplica las migraciones de BACKEND/supabase/migrations sobre un Postgres limpio y
# corre las pruebas de BACKEND/tests. No toca Supabase para nada: todo pasa
# en un contenedor efímero.
#
#   BACKEND/scripts/db-test.sh
#
# Necesita podman o docker.
set -euo pipefail

cd "$(dirname "$0")/.."   # -> BACKEND/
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
  -v "$PWD:/sb:z" "$IMAGEN" >/dev/null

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

# Lo justo de Supabase para que las migraciones se apliquen tal cual: el
# esquema auth con las columnas que usan las funciones, y auth.uid() leyendo
# de una variable de sesión en vez de un JWT real.
psql_ -f /sb/scripts/entorno-supabase.sql

for f in supabase/migrations/*.sql; do
  echo "aplicando $(basename "$f")"
  psql_ -f "/sb/supabase/migrations/$(basename "$f")"
done

# El comprobador es lo que se pega en produccion para saber si el despliegue
# quedo bien, y no lo probaba nadie: una sonda que mira un texto que ya cambio
# canta FALTA sobre una base perfecta, y un `union all` de mas lo rompe entero.
# Sobre esta base recien migrada no puede fallar ninguna fila.
echo "--- comprobador de migraciones ---"
COMPROBACION=$($RUNTIME exec -i "$NOMBRE" psql -U postgres -d estajos -t -A -v ON_ERROR_STOP=1 \
  -f /sb/scripts/comprobar-migraciones.sql)
# `pg_cron` no existe en un Postgres pelado: esa fila avisa aqui siempre y no
# es un fallo del despliegue. Cualquier otra que no diga OK, si lo es.
PENDIENTES=$(echo "$COMPROBACION" | grep -v '|OK$' | grep -v 'SIN pg_cron' || true)
if [ -n "$PENDIENTES" ]; then
  echo "$PENDIENTES" >&2
  echo "FALLO: el comprobador no da OK sobre una base al dia" >&2
  exit 1
fi
echo "comprobador OK (menos pg_cron, que no esta en el contenedor)"

echo "--- API que usa el front ---"
$RUNTIME exec -i "$NOMBRE" psql -U postgres -d estajos -t -A -v ON_ERROR_STOP=1 \
  -f /sb/tests/api-front.sql | grep -v '^$' | tail -1

echo "--- reglas de ciclo de pago ---"
$RUNTIME exec -i "$NOMBRE" psql -U postgres -d estajos -t -A -v ON_ERROR_STOP=1 \
  -f /sb/tests/ciclos.sql | grep -v '^$' | tail -1

echo "--- aislamiento entre organizaciones ---"
$RUNTIME exec -i "$NOMBRE" psql -U postgres -d estajos -t -A -v ON_ERROR_STOP=1 \
  -f /sb/tests/rls.sql | grep -v '^$' | tail -1

# El panico va el ULTIMO: deja la base sin permisos para anon/authenticated, asi
# que cualquier prueba posterior fallaria por eso y no por lo suyo. Despues se
# comprueba que el script de vuelta la deja como estaba.
echo "--- boton de panico ---"
$RUNTIME exec -i "$NOMBRE" psql -U postgres -d estajos -t -A -v ON_ERROR_STOP=1 \
  -f /sb/tests/panico.sql | grep -v '^$' | tail -1

echo "--- restablecer el acceso ---"
$RUNTIME exec -i "$NOMBRE" psql -U postgres -d estajos -t -A -v ON_ERROR_STOP=1 \
  -f /sb/scripts/restablecer-acceso.sql | grep -v '^$' | tail -1

psql_ <<'FIN'
do $$
begin
  if not has_schema_privilege('authenticated', 'public', 'usage') then
    raise exception 'FALLO: restablecer-acceso.sql no devolvio usage a authenticated';
  end if;
  if not has_table_privilege('authenticated', 'trabajadores', 'select') then
    raise exception 'FALLO: restablecer-acceso.sql no devolvio el acceso a las tablas';
  end if;
  if has_function_privilege('anon', 'public.verificar_pin(text,text)', 'execute') then
    raise exception 'FALLO: restablecer-acceso.sql reabrio verificar_pin a anon';
  end if;
end $$;
FIN
echo "restablecido OK"

# Si alguien añade una migración y no regenera el paquete de despliegue, lo que
# se pegue en Supabase no será lo que se acaba de probar aquí.
../DESPLIEGUE/generar.sh --comprobar 2>&1 || {
  echo "AVISO: DESPLIEGUE/ está desfasado respecto a las migraciones." >&2
  exit 1
}

echo "OK: migraciones aplicadas y pruebas superadas."
