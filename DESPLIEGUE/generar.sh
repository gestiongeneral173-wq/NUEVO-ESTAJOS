#!/usr/bin/env bash
# Arma los ficheros de despliegue a partir de BACKEND/supabase/migrations/.
#
#   DESPLIEGUE/generar.sh              # regenera los dos ficheros
#   DESPLIEGUE/generar.sh --comprobar  # sólo dice si están al día (para CI)
#
# No se editan a mano: son una concatenación de las migraciones en orden, que es
# exactamente lo que aplica `BACKEND/scripts/db-test.sh`. Si se edita el
# resultado en vez del origen, la próxima vez que alguien regenere se pierde.
set -euo pipefail

cd "$(dirname "$0")/.."
ORIGEN=BACKEND/supabase/migrations
SALIDA=DESPLIEGUE

# La primera migración del lote que se está moviendo a producción. De 0007 en
# adelante todas son re-aplicables (comprobado pasándolas dos veces sobre la
# misma base), así que volver a pasar el lote es seguro y es lo que hay que
# hacer para recoger correcciones posteriores a la primera vez que se aplicó.
#
# 0001-0014 ya están en producción: se aplicaron de una vez con
# `estajos-completo.sql` sobre un proyecto vacío.
PRIMERA_PENDIENTE=0015

armar() {
  local destino="$1" titulo="$2"; shift 2
  local ficheros=("$@")

  {
    echo "-- ============================================================"
    echo "--  ESTAJOS · $titulo"
    echo "--  Generado por DESPLIEGUE/generar.sh — no editar a mano."
    echo "--  Origen: $ORIGEN/"
    echo "-- ============================================================"
    echo "--"
    echo "--  Contiene, en orden:"
    for f in "${ficheros[@]}"; do echo "--    $(basename "$f")"; done
    echo "--"
    echo "--  Se aplica entero de una vez en el SQL Editor de Supabase."
    echo "--  Antes: Database → Backups, copia de seguridad."
    echo "--  Antes también: Database → Extensions, activar pg_cron (lo pide"
    echo "--  0013 para la purga a 60 dias)."
    echo "-- ============================================================"
    echo

    for f in "${ficheros[@]}"; do
      echo
      echo "-- ─────────────────────────────────────────────────────────────"
      echo "-- $(basename "$f")"
      echo "-- ─────────────────────────────────────────────────────────────"
      echo
      cat "$f"
      echo
    done

    echo
    echo "-- ─────────────────────────────────────────────────────────────"
    echo "-- Comprobación final: todo debe salir OK."
    echo "-- ─────────────────────────────────────────────────────────────"
    echo
    cat BACKEND/scripts/comprobar-migraciones.sql
  } > "$destino"
}

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

TODAS=("$ORIGEN"/*.sql)
PENDIENTES=()
for f in "${TODAS[@]}"; do
  n=$(basename "$f"); n=${n%%_*}
  if [ "$n" \> "$PRIMERA_PENDIENTE" ] || [ "$n" = "$PRIMERA_PENDIENTE" ]; then
    PENDIENTES+=("$f")
  fi
done

armar "$TMP/estajos-completo.sql"  "esquema completo, para un proyecto vacio" "${TODAS[@]}"
armar "$TMP/estajos-pendiente.sql" "el lote actual, re-aplicable"            "${PENDIENTES[@]}"

if [ "${1:-}" = "--comprobar" ]; then
  for f in estajos-completo.sql estajos-pendiente.sql; do
    if ! diff -q "$TMP/$f" "$SALIDA/$f" >/dev/null 2>&1; then
      echo "DESFASADO: $SALIDA/$f no corresponde a las migraciones. Pasa DESPLIEGUE/generar.sh" >&2
      exit 1
    fi
  done
  echo "despliegue al día"
  exit 0
fi

cp "$TMP/estajos-completo.sql" "$TMP/estajos-pendiente.sql" "$SALIDA/"
wc -l "$SALIDA"/estajos-*.sql
