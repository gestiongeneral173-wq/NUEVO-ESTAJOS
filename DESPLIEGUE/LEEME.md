# DESPLIEGUE

Lo que se pega en el **SQL Editor de Supabase** para pasar el esquema de local a
online. Los dos ficheros `.sql` los genera `generar.sh` concatenando
`BACKEND/supabase/migrations/` en orden — **no se editan a mano**.

## Cuál de los dos

| Fichero | Cuándo |
|---|---|
| `estajos-pendiente.sql` | Contiene `0015`–`0021`. Es el caso normal ahora mismo: `0001`–`0014` ya están puestas en producción. Se puede volver a aplicar para recoger correcciones. |
| `estajos-completo.sql` | Proyecto **vacío**, desde cero. Falla si las tablas ya existen. |

## Si el despliegue se hizo con `estajos-completo.sql` y el admin a mano

Es lo que pasó en este proyecto. `crear_organizacion()` no sólo crea la fila de
`organizaciones`: también siembra el candado de ciclos, las tarifas y la
contraseña del corte de emergencia. Creando el usuario a mano desde
Authentication → Users, la base queda de pie pero coja — sin `ajustes`, sin
punteros de ciclo y con el administrador fuera de su propia organización.

Se arregla pasando **`BACKEND/scripts/reparar-despliegue.sql`** en el SQL
Editor (hay que editar una línea, el correo). Mira primero y arregla después,
sólo lo que falte, y se puede pasar las veces que haga falta. Lleva además el
diagnóstico del PIN y la lista de tarifas heredadas a 0.

## El PIN de campo no es SQL

El teclado de campo **no** valida el PIN contra la base desde el navegador: va
por la Edge Function `campo-login`, la única pieza que ve la `SERVICE_ROLE_KEY`.
Un proyecto de Supabase recién creado **no tiene ninguna Edge Function**, así
que hasta desplegarla el teclado rechaza cualquier PIN aunque la base esté
perfecta:

```
supabase link --project-ref <tu-ref>
supabase functions deploy campo-login
supabase secrets set ORIGEN_PERMITIDO=https://tu-dominio   # opcional
```

Si no sabes en cuál estás, pega `BACKEND/scripts/comprobar-migraciones.sql`: si
devuelve filas, el proyecto ya tiene esquema y va el pendiente.

## Volver a aplicar es seguro

De `0007` en adelante todas las migraciones son re-aplicables — comprobado
pasándolas dos veces seguidas sobre la misma base. Sólo `0001`–`0006`, las del
esquema original, fallan la segunda vez (`relation already exists`), y ésas ya
están puestas.

Eso importa porque **un fichero puede cambiar después de haberlo aplicado**. Si
se corrige un fallo en `0012` o en `0014`, la forma de llevarlo a producción es
volver a pasar el mismo fichero. `comprobar-migraciones.sql` tiene filas que
detectan las dos correcciones que ya ha habido:

- `0014 · el corte alcanza a PUBLIC` — si dice `DESACTUALIZADA`, el botón de
  pánico **parece funcionar y no corta**. Vuelve a pasar `0014_panico.sql`.
- `0012 · crear_organizacion siembra el candado` — si dice `DESACTUALIZADA`,
  vuelve a pasar `0012_ciclos.sql`.

Volver a aplicarlo **no pisa datos**: la contraseña de pánico sólo se pone si
está vacía, y el candado de ciclos se rellena con `coalesce`, así que conserva
lo que ya hubiera.

## Antes de aplicar

1. **Database → Backups**, copia de seguridad.
2. **Database → Extensions**, activar **`pg_cron`**. Lo pide `0013` para la
   purga a 60 días. (El borrado nocturno de temporales lo desprogramó `0019`:
   los temporales duran los 60 días como todo lo demás.) Sin la extensión la
   función queda escrita pero **sin programar**, y el fichero no falla — lo
   avisa la comprobación del final.

## Después de aplicar

El fichero termina con `comprobar-migraciones.sql`: **todas las filas deben
salir `OK`**. Cinco merecen mirada:

- `las dos tareas nocturnas programadas` — si dice `SIN pg_cron`, actívalo y
  vuelve a pasar el fichero.
- `la aplicacion tiene acceso` — si dice `PANICO ACTIVO`, el corte de emergencia
  está puesto; se levanta con `BACKEND/scripts/restablecer-acceso.sql`.
- `el corte alcanza a PUBLIC`, `crear_organizacion siembra el candado`, `el
  quincenal paga siempre 14 dias` y `el mensual corta el penultimo dia` — si
  alguna dice `DESACTUALIZADA`, vuelve a pasar esa migración (ver arriba).
- `tarifas a 0 heredadas` — si dice `REVISAR`, hay fichas creadas antes de
  `0015` con tarifa 0. No rompen nada, pero no se podrán guardar sin ponerles
  tarifa. La lista sale en `reparar-despliegue.sql`.

Y **cambia la contraseña del corte de emergencia** desde Configuración: arranca
en `another_brick`, que está escrito en este repositorio.

## Regenerar y probar

```
DESPLIEGUE/generar.sh              # rehace los dos ficheros
DESPLIEGUE/generar.sh --comprobar  # sólo dice si están al día
DESPLIEGUE/probar.sh completo      # los aplica sobre un Postgres limpio
DESPLIEGUE/probar.sh pendiente     #   y corre las pruebas de BACKEND/tests/
```

`probar.sh pendiente` aplica el fichero **dos veces**: se anuncia como
re-aplicable y así es como se sube un lote aquí. Pasarlo una sola vez dejaba
escapar `42P16: cannot drop columns from view` — `0017` rehacía la vista que
`0019` ya había ampliado. Corregido en `0017`, que ahora pasa de largo si la
vista ya está.

`BACKEND/scripts/db-test.sh` llama a `--comprobar` al final, así que si añades
una migración y no regeneras, la suite falla en vez de dejarte subir a Supabase
algo distinto de lo que acabas de probar.

Al subir un lote, mueve `PRIMERA_PENDIENTE` en `generar.sh` al siguiente número
sin aplicar y regenera.
