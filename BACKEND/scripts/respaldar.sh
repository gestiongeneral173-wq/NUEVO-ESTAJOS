#!/usr/bin/env bash
# Copia de seguridad de los DATOS de Supabase. El plan gratis no hace ninguna:
# ni diaria ni punto-en-el-tiempo, eso empieza en Pro.
#
#   SUPABASE_URL_DB='postgresql://...' BACKEND/scripts/respaldar.sh [destino]
#
# La cadena de conexion sale de: Supabase → Project Settings → Database →
# Connection string → URI. Coge la del **Session pooler**: la conexion directa
# del plan gratis solo responde por IPv6 y desde casa normalmente no hay.
#
# Solo los datos, no el esquema: el esquema se rehace entero pasando
# DESPLIEGUE/estajos-completo.sql sobre un proyecto vacio. Restaurar es eso y
# luego este fichero, y no hay pelea de dueños ni de permisos.
#
# Se dumpean `public` (todo lo de la aplicacion) y `auth` (las cuentas que
# entran a Central; sin ellas nadie puede iniciar sesion tras el desastre).
#
# No hace falta instalar nada: pg_dump va en un contenedor de la MISMA version
# que el servidor (17). Un pg_dump mas viejo que el servidor se niega a correr.
set -euo pipefail

: "${SUPABASE_URL_DB:?Falta SUPABASE_URL_DB (Connection string → URI, Session pooler)}"

DESTINO="${1:-$HOME/respaldos-estajos}"
DIAS_A_GUARDAR="${DIAS_A_GUARDAR:-30}"
IMAGEN=docker.io/library/postgres:17-alpine

RUNTIME="${CONTAINER_RUNTIME:-}"
if [ -z "$RUNTIME" ]; then
  if command -v podman >/dev/null 2>&1; then RUNTIME=podman
  elif command -v docker >/dev/null 2>&1; then RUNTIME=docker
  else echo "Hace falta podman o docker" >&2; exit 1
  fi
fi

mkdir -p "$DESTINO"
FICHERO="$DESTINO/estajos-$(date +%Y%m%d-%H%M).sql.gz"

# A un temporal y renombrar al final: un corte de red a mitad no deja un
# fichero a medias con pinta de respaldo bueno.
$RUNTIME run --rm -i "$IMAGEN" \
  pg_dump "$SUPABASE_URL_DB" \
    --data-only --no-owner --no-privileges \
    --schema=public --schema=auth \
  | gzip > "$FICHERO.parcial"
mv "$FICHERO.parcial" "$FICHERO"

# Que no esté vacío: pg_dump puede fallar y dejar un .gz de 20 bytes.
if [ "$(stat -c%s "$FICHERO")" -lt 1024 ]; then
  echo "FALLO: el respaldo salio vacio, revisa la cadena de conexion" >&2
  rm -f "$FICHERO"
  exit 1
fi

find "$DESTINO" -name 'estajos-*.sql.gz' -mtime "+$DIAS_A_GUARDAR" -delete

echo "OK: $FICHERO ($(du -h "$FICHERO" | cut -f1))"
echo
echo "Para restaurar sobre un proyecto NUEVO y vacio:"
echo "  1. pega DESPLIEGUE/estajos-completo.sql en el SQL Editor"
echo "  2. gunzip -c '$FICHERO' | psql \"\$SUPABASE_URL_DB\""
