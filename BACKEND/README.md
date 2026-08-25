# BACKEND

Esquema de Postgres de Estajos, reconstruido en `supabase/migrations/` a partir de
`AUDITORIA/AUDITORIA SUPABASE RESPONSE.md` (introspección del proyecto de
Supabase en producción, 2026-08-16). Es la fuente de verdad del back: se
edita aquí, se prueba en local, y sólo entonces se aplica a Supabase.

## Probar en local

Requiere podman o docker.

```
BACKEND/scripts/db-test.sh
```

Levanta un Postgres efímero, aplica todas las migraciones en orden y corre
`tests/api-front.sql` (el camino que usa `FRONTEND/`: enviar_parte →
liquidar_trabajador → pagos), `tests/ciclos.sql` (bloques, candado global,
arrastre, baja y periodicidad diferida) y `tests/rls.sql` (aislamiento entre
organizaciones). El contenedor se destruye al terminar, pase lo que pase.

## Levantar el stack completo (Postgres + PostgREST + GoTrue + Edge Functions + Studio)

Esto es lo que necesita `FRONTEND/` para funcionar de verdad, no solo para
probar el schema. Requiere Docker (el CLI usa el comando `docker`, no vale
solo con podman).

```
cd BACKEND
npm install     # una vez: instala el Supabase CLI
npm run start   # levanta todo, aplica supabase/migrations/ + supabase/seed.sql
```

`FRONTEND/.env` ya apunta a `http://127.0.0.1:54321` por defecto. Con eso y
`cd FRONTEND && npm run dev` la app entera funciona en local, incluida la
Edge Function `campo-login` (login por PIN de Campo — ver más abajo).

Admin de prueba (de `supabase/seed.sql`): `admin@estajos.local` / `estajos123`.

Studio (equivalente local al dashboard de Supabase): http://127.0.0.1:54323

Otros comandos en `BACKEND/`: `npm run reset` (recrea la base desde cero),
`npm run stop`, `npm run status` (reimprime URLs/keys).

### Edge Function `campo-login`

`supabase/functions/campo-login/` no venía en la auditoría (las Edge
Functions no salen en una introspección de Postgres) — se reconstruyó desde
cero a partir del contrato que ya esperaba `FRONTEND/src/auth/AuthProvider.jsx`
y de lo que documenta `AUDITORIA/auditoria-estajos.html`. Es la única pieza
que ve la `SERVICE_ROLE_KEY`: valida el PIN contra `verificar_pin()`,
genera un enlace mágico de un solo uso y se lo pasa al front para que lo
canjee por una sesión real.

Si tras añadir o editar una función en `supabase/functions/` no se recoge
sola, `docker restart supabase_edge_runtime_estajos` (o `npm run stop` +
`npm run start`) la recarga.

De paso se cerraron dos huecos reales que señalaba la propia auditoría en
`verificar_pin()` (antes solo se llamaba con el PIN, sin más):

- **F-03** — con `limit 1` y sin filtrar por organización, un PIN que por
  azar coincidiera entre dos organizaciones abría la sesión de cualquiera de
  las dos. Ahora, si hay más de una coincidencia, falla en vez de elegir.
- **F-04** — la tabla `intentos_pin` existía pero nadie escribía ni leía
  ahí. Ahora `verificar_pin()` cuenta los fallos de los últimos 15 minutos
  por huella (la IP, que pasa `campo-login`) y corta a partir de 5.

**Pendiente, no lo hice sin preguntar:** la auditoría también recomienda
subir el PIN de 4 a 6 dígitos (9 000 → 1 000 000 combinaciones). No lo
apliqué porque toca `generar_pin()` *y* el teclado de
`FRONTEND/src/campo/PinLogin.jsx` (tiene `pin.length !== 4` a mano) — es un
cambio de UX, no solo de backend. Si lo quieres, es una sola sesión.

Para producción, `ORIGEN_PERMITIDO` restringe qué origen puede llamar a la
función (en local no hace falta, sin él la función no restringe origen):

```
npx supabase secrets set ORIGEN_PERMITIDO=https://tu-dominio-real
```

## `0008_correcciones.sql`

Dos cosas que fallaban en producción y no se ven leyendo el front:

- **`set_tarifas(p_chofer, p_temporal)`** — guardar la tarifa de chofer o de
  temporales se hacía con un `UPDATE` sobre `ajustes`. Si la organización no
  tenía fila ahí (las creadas antes de `crear_organizacion()`), el `UPDATE` no
  tocaba ninguna fila, PostgREST devolvía `204` y la pantalla seguía enseñando
  `0,00` sin un solo aviso. La función hace upsert y falla en voz alta si quien
  llama no es admin.
- **`verificar_pin()`** ya no deja bloqueado a quien acaba de recibir un PIN.
  Contaba los fallos por huella de los últimos 15 minutos y no los limpiaba
  nunca: al encargado se le da un PIN nuevo justamente porque no conseguía
  entrar con el viejo, así que llegaba con 5 fallos encima y el PIN nuevo
  tampoco entraba. Ahora un acierto borra los fallos de esa huella; el freno a
  la fuerza bruta sigue igual para quien falla.

## `0011_cierre_dia.sql` y `0012_ciclos.sql`

Los ciclos de pago, que antes no existían: `liquidar_trabajador()` barría todo
lo que tuviera `pago_id is null` sin filtro de fecha y estampaba como etiqueta
el período natural del día en que se pulsaba el botón.

**`0011` — el día se cierra a medianoche.** `hoy_local()` mide el día en
`Europe/Madrid` en vez de en UTC, y un parte ya enviado de un día anterior no se
puede reescribir desde campo. Sin eso, un asistente abierto a las 23:50 y
enviado a las 00:10 machacaba el parte del día anterior con la gente de hoy. No
hay proceso nocturno: «cerrado» es la comparación `fecha < hoy_local()`. De paso,
la tarifa de chofer pasa a ser un **suelo** (`greatest`) y no un reemplazo —
antes, quien cobrase más que la tarifa de chofer perdía dinero por conducir.

**`0012` — el modelo de ciclos.**

- Bloques anclados al mes: quincenal `1–14` (se paga el 15) y `15–28` (se paga
  el 29); los días 29, 30 y 31 no tienen bloque propio y se arrastran al `1–14`
  del mes siguiente. Mensual: mes natural, se paga el día 1 del siguiente.
- Candado global: `ajustes.ultimo_ciclo_q_cerrado` / `_m_cerrado` guardan el
  inicio del último ciclo confirmado; el vigente es el siguiente. Llegar a saldo
  cero no lo mueve, hace falta `confirmar_ciclo()`.
- `liquidar_*` liquidan por rango, con el inicio ensanchado hacia atrás hasta la
  fecha real más antigua pendiente de esa entidad.
- `dar_baja_*` liquidan todo antes de desactivar (antes la deuda desaparecía de
  las pantallas sin pagarse).
- El cambio de periodicidad espera al próximo pago, vía trigger.

`ponytail:` el mensual se toma como mes natural. Si tiene que imitar al
quincenal (`1–28` pagado el 29, con cola), son las ramas `'mensual'` de
`periodo_inicio`, `periodo_fin` y `siguiente_periodo`.

## `0013_huecos_diseno.sql`

Los huecos que quedaban de *Explicacion del diseño.md*:

- **CHECK conjunto**: una jornada (y un temporal) tiene que valer algo — o horas
  o destajo, nunca los dos a cero. `enviar_parte` lo comprueba antes con un
  mensaje legible en vez de dejar salir el error del CHECK.
- **`plazas > 0 and plazas < 100`**. Poner un día a cero plazas ya no guarda un
  día que vale 0,00 €: `editar_plazas_dia` borra la fila.
- **Corrección retroactiva del destajo diferido**: desde campo se puede volver a
  un día pasado, pero sólo para rellenar horas o destajo **que sigan en cero**.
  Sustituye al rechazo plano de `0011` y sigue cerrando el fallo de la
  medianoche — no borra, no da de alta a nadie y no pisa ningún valor.
- **Purga a 60 días** (`purgar_liquidados`) y **borrado nocturno de temporales**
  (`borrar_temporales_pasados`), programadas con `pg_cron` si está disponible.
  **`pagos` no se toca nunca**: se purgan las líneas de detalle que ya están
  resumidas dentro de su pago. El efecto aceptado es que el desglose día a día
  de un pago viejo deja de poder consultarse.
- **La baja de una furgoneta** se niega si quedan jornadas de empleados sin
  liquidar en sus partes, salvo `p_forzar`.
- **`dia_corte_mensual` retirado**: existía sin que lo leyera nadie, y con el
  ciclo mensual como mes natural un día de corte configurable contradice el
  modelo en vez de completarlo.
- **El neto negativo ya no borra la deuda**: si los adelantos superan lo
  devengado, el pago queda en cero y el sobrante vuelve como adelanto vivo del
  ciclo siguiente.

`pg_cron` no existe en un Postgres pelado, así que `db-test.sh` avisa y sigue.
En Supabase hay que activarlo (Database → Extensions) **antes** de pasar `0013`,
o volver a pasarlo después; `comprobar-migraciones.sql` lo detecta.

## `0014_panico.sql` · el corte de emergencia

Un administrador puede desconectar la aplicación de la base al instante desde
Configuración, con contraseña. **No se hace con una bandera**: una bandera no
corta nada, porque la clave `anon` viaja dentro del JavaScript y cualquiera con
sesión puede seguir llamando a PostgREST con `curl`. `activar_panico()` retira
los permisos de verdad:

```
revoke all   on all tables/sequences/functions in schema public from anon, authenticated
revoke usage on schema public                                    from anon, authenticated
revoke usage on schema public                                    from public
revoke execute on all functions in schema public                 from public
```

Lo de `public` importa: Postgres concede USAGE del esquema y EXECUTE de las
funciones al pseudo-rol PUBLIC por defecto, así que quitárselo sólo a `anon` y
`authenticated` no les quita nada. `service_role` y `postgres` se conservan
intactos — son la vía de vuelta.

**Restablecer**: `BACKEND/scripts/restablecer-acceso.sql` en el SQL Editor de
Supabase. Desde la aplicación no se puede, que es justo el punto.

La contraseña se guarda con el mismo bcrypt que los PINes
(`ajustes.panico_hash`), arranca en `another_brick` y se cambia desde
Configuración. No es un secreto criptográfico: sirve para que nadie corte el
acceso de un clic accidental o con una sesión robada.

## Cambiar el esquema

1. Añade una migración nueva en `supabase/migrations/` (numerada, después de la
   última). No edites las que ya se aplicaron a Supabase.
2. `BACKEND/scripts/db-test.sh` hasta que pase.
3. Pega el contenido del fichero nuevo en el SQL Editor de Supabase y
   ejecútalo. Antes: Database → Backups, copia de seguridad.
4. Si tocaste funciones o vistas: `notify pgrst, 'reload schema';` al final,
   o la API seguirá sirviendo el catálogo viejo.

## Qué falta por confirmar contra el proyecto real

Dos cosas de la auditoría venían incompletas o no se pidieron; están
marcadas con `ponytail:` en el fichero correspondiente:

- **Valores de los enums** (`0001_extensiones_tipos.sql`): se dedujeron del
  código, no de `pg_enum`. Puede haber valores no usados que falten.
- **Grants de tabla** (`0007_grants.sql`): la consulta de la auditoría vino
  cortada a 100 filas y no llegó a `public`. Lo que hay son los grants por
  defecto de un proyecto Supabase nuevo, no una copia del real.

## Qué se dejó fuera a propósito

`otrosupa/` y el flujo de "actualizar una base ya migrada a mano"
(`scripts/gen-actualizacion.mjs`, `scripts/db-test-upgrade.sh` en el
histórico del proyecto) no se trajeron: dependían de una carpeta que ya no
existe y resolvían un problema de una migración anterior, no éste. Si hace
falta ese camino, se recupera de `git log` antes de la reestructuración.
