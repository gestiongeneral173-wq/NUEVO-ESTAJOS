/**
 * Junta en UN solo fichero todo lo que hay que pegar en el editor SQL de
 * Supabase cuando la base ya tiene aplicadas las migraciones de `otrosupa/`.
 *
 *   npm run sql:actualizacion
 *
 * Se genera en vez de mantenerse a mano para que no se desvíe de las
 * migraciones. Si cambia alguna, se vuelve a generar.
 */
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const raiz = join(dirname(fileURLToPath(import.meta.url)), "..");
const leer = (p) => readFileSync(join(raiz, p), "utf8");

// El orden importa: primero los cambios de tablas y políticas, luego las
// funciones (que se recrean), luego los permisos (0002 borra y recrea las
// vistas, y eso se lleva por delante sus grants) y por último el arranque.
const PARTES = [
  ["Cambios de tablas y políticas", "supabase/adaptar-desde-otrosupa.sql"],
  ["Funciones, vistas y disparadores", "supabase/migrations/0002_funciones.sql"],
  ["Permisos de tabla", "supabase/migrations/0004_grants.sql"],
  ["Puesta en marcha", "supabase/migrations/0005_bootstrap.sql"],
];

// La transacción la abre y la cierra el fichero combinado, no cada parte.
const sinTransaccion = (sql) =>
  sql
    .split("\n")
    .filter((l) => !/^\s*(begin|commit)\s*;\s*$/i.test(l))
    .join("\n");

const bloques = PARTES.map(([titulo, ruta], i) => {
  const barra = "-".repeat(69);
  return [
    `-- ${barra}`,
    `-- ${i + 1}/${PARTES.length} · ${titulo}`,
    `-- fuente: ${ruta}`,
    `-- ${barra}`,
    "",
    sinTransaccion(leer(ruta)).trim(),
    "",
  ].join("\n");
});

const salida = `-- =====================================================================
-- ESTAJOS · actualización de una base que ya tiene otrosupa/ aplicado
-- =====================================================================
-- GENERADO por scripts/gen-actualizacion.mjs — no editar a mano.
--
-- Pégalo ENTERO en el editor SQL de Supabase y ejecútalo de una vez.
-- Va dentro de una única transacción: o entra todo, o no entra nada.
--
-- Antes: Database → Backups, y haz una copia.
--
-- No borra ningún dato. Conserva padrón, partes, jornadas, adelantos,
-- pagos, PINs y usuarios de auth.
--
-- Se puede ejecutar dos veces sin romper nada.
-- =====================================================================

begin;

${bloques.join("\n")}
commit;

-- ---------------------------------------------------------------------
-- Refresco de la caché de PostgREST
-- ---------------------------------------------------------------------
-- Sin esto la API sigue sirviendo el catálogo viejo y la aplicación falla
-- con "Could not find the function public.periodos_activos without
-- parameters in the schema cache", aunque la función ya exista.
notify pgrst, 'reload schema';
`;

writeFileSync(join(raiz, "supabase/ACTUALIZAR-supabase-existente.sql"), salida);
console.log(
  `supabase/ACTUALIZAR-supabase-existente.sql escrito (${salida.split("\n").length} líneas)`,
);
