#!/usr/bin/env bash
# Aplica los ficheros de despliegue sobre un Postgres limpio y corre las mismas
# pruebas que db-test.sh. Comprueba lo que de verdad importa: que el fichero que
# se va a pegar en Supabase funciona de una sola pasada.
#
#   DESPLIEGUE/probar.sh completo    # 0001–0014 sobre una base vacía
#   DESPLIEGUE/probar.sh pendiente   # lo ya aplicado y luego el pendiente, DOS veces
set -euo pipefail

cd "$(dirname "$0")/.."
CUAL="${1:-completo}"

RUNTIME="${CONTAINER_RUNTIME:-}"
if [ -z "$RUNTIME" ]; then
  if command -v podman >/dev/null 2>&1; then RUNTIME=podman
  elif command -v docker >/dev/null 2>&1; then RUNTIME=docker
  else echo "Hace falta podman o docker" >&2; exit 1
  fi
fi

NOMBRE=estajos-despliegue-test
limpiar() { $RUNTIME rm -f "$NOMBRE" >/dev/null 2>&1 || true; }
trap limpiar EXIT
limpiar

$RUNTIME run --rm -d --name "$NOMBRE" \
  -e POSTGRES_PASSWORD=x -e POSTGRES_DB=estajos \
  -v "$PWD:/repo:z" docker.io/library/postgres:16-alpine >/dev/null

printf 'esperando a postgres'
for _ in $(seq 1 60); do
  if $RUNTIME exec "$NOMBRE" psql -U postgres -d estajos -c 'select 1' >/dev/null 2>&1; then
    echo " listo"; break
  fi
  printf '.'; sleep 1
done

psql_() { $RUNTIME exec -i "$NOMBRE" psql -U postgres -d estajos -q -v ON_ERROR_STOP=1 "$@"; }

# El mínimo de Supabase, igual que en db-test.sh.
psql_ -f /repo/BACKEND/scripts/entorno-supabase.sql

if [ "$CUAL" = "pendiente" ]; then
  # El corte es el mismo que usa generar.sh, no un número escrito a mano: si se
  # mueve PRIMERA_PENDIENTE y aquí se queda fijo, se prueba otra cosa.
  CORTE=$(sed -n 's/^PRIMERA_PENDIENTE=//p' DESPLIEGUE/generar.sh)
  echo "--- estado previo: lo que ya está aplicado online (< $CORTE) ---"
  # El glob se expande contra el repo (ruta del anfitrión) y se traduce a la
  # ruta de dentro del contenedor al pasársela a psql.
  for f in BACKEND/supabase/migrations/*.sql; do
    n=$(basename "$f"); n=${n%%_*}
    if [ "$n" \< "$CORTE" ]; then
      psql_ -f "/repo/$f"
    fi
  done
  # Dos veces a propósito. El fichero se anuncia como re-aplicable y así es
  # como se sube un lote aquí: se vuelve a pegar entero para recoger las
  # correcciones. Pasarlo una sola vez dejaba escapar `cannot drop columns from
  # view` — 0017 rehacía la vista que 0019 ya había ampliado.
  for vez in 1 2; do
    echo "--- aplicando DESPLIEGUE/estajos-pendiente.sql (pasada $vez) ---"
    $RUNTIME exec -i "$NOMBRE" psql -U postgres -d estajos -v ON_ERROR_STOP=1 \
      -f /repo/DESPLIEGUE/estajos-pendiente.sql | tail -30
  done
else
  echo "--- aplicando DESPLIEGUE/estajos-completo.sql sobre una base vacía ---"
  $RUNTIME exec -i "$NOMBRE" psql -U postgres -d estajos -v ON_ERROR_STOP=1 \
    -f /repo/DESPLIEGUE/estajos-completo.sql | tail -30
fi

echo "--- las mismas pruebas que db-test.sh ---"
for t in api-front ciclos rls; do
  $RUNTIME exec -i "$NOMBRE" psql -U postgres -d estajos -t -A -v ON_ERROR_STOP=1 \
    -f "/repo/BACKEND/tests/$t.sql" | grep -v '^$' | tail -1
done

echo "OK: $CUAL aplica limpio y pasa las pruebas."
