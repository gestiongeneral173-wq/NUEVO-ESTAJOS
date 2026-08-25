# ESTAJOS — cómo se hacen los cambios aquí

Léelo antes de tocar nada. No es una guía de estilo: es el procedimiento que
mantiene íntegro el proyecto. Saltarse un paso deja la base, la aplicación y la
documentación diciendo cosas distintas, y eso se paga en dinero mal calculado.

Un cambio puede ser de back, de front, o de los dos. Haz **el bloque entero**
del tipo que toque, no la mitad.

## Si el cambio es de BACKEND

1. **Migración nueva** en `BACKEND/supabase/migrations/`, con el número
   siguiente y nombre descriptivo: `00NN_lo_que_cierra.sql`.
   Nunca se edita una migración ya escrita: se escribe otra encima. Cada una
   empieza con una cabecera que explica **qué cambia y por qué**, en el idioma y
   el tono de las que ya están. Las funciones se redeclaran enteras con
   `create or replace`, aunque sólo cambie una línea, y todo debe poder pasarse
   dos veces seguidas sin romper.
2. **Prueba en local**, que es obligatorio y no opcional:
   ```
   BACKEND/scripts/db-test.sh
   ```
   Levanta un Postgres efímero, aplica las migraciones en orden y corre el
   comprobador más las baterías de `BACKEND/tests/`. Tiene que terminar en
   `OK: migraciones aplicadas y pruebas superadas.`
3. **Deja una prueba detrás.** Si el cambio toca dinero, permisos o un recuento,
   añade el caso a `BACKEND/tests/api-front.sql` (o al fichero que le
   corresponda) y una sonda a `BACKEND/scripts/comprobar-migraciones.sql`, que
   es lo que se pega en producción para saber si el despliegue quedó bien.
4. **Regenera el paquete de despliegue:**
   ```
   DESPLIEGUE/generar.sh
   ```
   `DESPLIEGUE/estajos-pendiente.sql` y `estajos-completo.sql` **no se editan a
   mano**: son la concatenación de las migraciones y se rehacen con ese script.
   Editar el resultado en vez del origen se pierde en la siguiente regeneración.
   `db-test.sh` falla a propósito si el paquete quedó desfasado.

## Si el cambio es de FRONTEND

1. El código en `FRONTEND/`. La aritmética de dinero vive en
   `src/lib/calculos.js` y en ningún otro sitio; si una fórmula tiene gemela en
   SQL, las dos cambian juntas.
2. **Comprueba** — las dos cosas, no una:
   ```
   cd FRONTEND && npm test && npm run smoke
   ```
   `npm test` corre `scripts/test-calculos.mjs`, que además compara las fórmulas
   de JavaScript contra las de las migraciones. `npm run smoke` renderiza las
   pantallas de verdad y exige que en cada una salga lo que tiene que salir: si
   añades algo visible, **añade su comprobación a `scripts/smoke.jsx`**.
3. Formato con `npx prettier --write` sobre lo que hayas tocado, nada más.
4. Sólo se sube la carpeta `FRONTEND/` a GitHub; el hosting compila desde ahí.
   `dist/` no va al repositorio.

## Siempre, sea del tipo que sea: los documentos

Los cinco HTML de `DOCUMENTOS IMPORTANTES/` son la explicación viva del
proyecto, y están publicados como artefactos. **Cada cambio que altere lo que
describen los actualiza en el mismo trabajo, no después.** Un documento que
miente es peor que no tenerlo.

| Documento | Qué describe | Actualízalo cuando cambie |
|---|---|---|
| `esquema-supabase.html` | Para qué sirve cada tabla | Una tabla, una columna o el significado de una regla |
| `estajos-en-postgres.html` | Catálogo: columnas, funciones, disparadores, políticas, conteos | Cualquier cosa del back — y revisa los conteos de la cabecera |
| `estajos-por-dentro.html` | Qué llama cada pantalla y qué hace la base | Un flujo, una pantalla, o una migración nueva (va a su tabla de migraciones) |
| `diseno-contra-codigo.html` | Diseño original contra lo construido | Se construye algo que el diseño pedía, o se decide apartarse de él |
| `estajos-design.html` | Sistema visual: color, tipografía, componentes | Cambia un token, un componente o una regla de composición |

Al terminar, **republica el que hayas tocado pasando su `url`**, para conservar
el mismo enlace en vez de crear uno nuevo. El fuente vive en el repositorio, no
en un directorio temporal.

## Lo que no se toca sin decirlo

- Lo que ya lleva `pago_id` es historia: no se reescribe. Para deshacer un pago
  están `anular_pago()` y `cancelar_lista()`.
- Las tarifas se **copian** a la fila el día que se registra, nunca se
  consultan al vuelo. Cambiar una tarifa hoy no puede reescribir lo de ayer.
- Campo no ve dinero. Si un `select` de `FRONTEND/src/campo/` empieza a pedir
  tarifas, saldos o adelantos, algo se ha hecho mal.
- Un cambio que altera lo que se paga —a una persona o a una furgoneta—
  se avisa antes de hacerlo, y se dice explícitamente si recalcula datos ya
  registrados.
