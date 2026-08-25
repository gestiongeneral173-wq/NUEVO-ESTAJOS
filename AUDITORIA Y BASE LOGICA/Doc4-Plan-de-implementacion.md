# ESTAJOS — Plan de implementación gráfica
## Documento 4 — Qué falta para cumplir los Docs 1, 2 y 3

Contraste entre lo que los tres documentos de diseño describen y lo que hay hoy en
`FRONTEND/src`. Verificado sobre el código, no sobre la maqueta.

---

## A. Estado real de cobertura

| Métrica | Valor real hoy |
|---|---|
| Clases `lg:` en toda la app | **4** (`grid-cols-3`, `max-w-4xl`, `max-w-5xl`, una más) |
| Clases `sm:` en toda la app | ~13 (anchos de modal, radios, `mt-16`) |
| Estados `hover:` con token del tema | **0** (los 22 que hay usan grises fijos de Tailwind) |
| Contenedores de Central con crecimiento responsivo | **0 de 11** |
| Escala tipográfica en px del Doc1 §2.2 | Convive con 111 usos de la escala por defecto de Tailwind |

Conclusión: de los 8 puntos del checklist del Doc3 §13, **0 están hechos**. Y los tres
documentos describen sólo Campo; Central —la superficie que de verdad se usa en
monitor— no está cubierta por ningún documento.

---

## B. Huecos, por impacto

### B1. Central no tiene sistema responsivo (no documentado)
Los 11 contenedores de contenido de Central son `max-w-md` fijo (448 px), sin `sm:` ni
`lg:`, mientras la barra de pestañas (`CentralApp.jsx:96`) crece hasta `lg:max-w-5xl`
(1024 px). En un monitor, Central es una columna estrecha bajo una barra del doble de
ancho.

Archivos: `central/tabs/*.jsx` (7), `central/FichaTrabajador.jsx`, `central/FichaVehiculo.jsx`,
`central/CentralApp.jsx:170`.

Esto es más grave que la inconsistencia del Doc2 §3.1 (que describe Campo, donde el
contenido sí llega a `lg:max-w-4xl`).

### B2. Bugs gráficos reales, no listados en los documentos
| Sitio | Problema |
|---|---|
| `components/ui/primitives.jsx:52` | `<n …/>` en vez del componente `icon` → **AvatarIcon no pinta ningún icono** |
| `components/ui/primitives.jsx:240` | `<e …/>` en vez del componente `icon` → **IconBubble no pinta ningún icono** |
| `App.jsx:161` | `subtitle="Transparente sobre Inicio"` — texto de desarrollo visible en producción |
| `index.css:52` y `:96` | `:focus-visible` se define verde y se pisa con azul en el mismo archivo |

Los dos primeros afectan a 5 puntos de la interfaz: `PersonaPicker.jsx:53`,
`EscanearTab.jsx:56` y `:112`, `VehiculosTab.jsx:13`. Son bugs de renombrado
(una variable de un carácter sustituyó al nombre del componente).

### B3. El foco verde son 3 casos, no 1
El Doc1 §1.3 reporta uno. Hay tres: `primitives.jsx:174` (`focus:border-emerald-600`),
`PersonaPicker.jsx:27` y `EscanearTab.jsx:67` (`focus:ring-emerald-400`).

### B4. La escala tipográfica no está unificada
El Doc1 §2.2 describe una escala en px "deliberada". Real: 79 `text-[11px]` y 20
`text-[13px]` conviven con 75 `text-xs`, 27 `text-sm`, 4 `text-lg`, 2 `text-xl`,
2 `text-2xl`, 1 `text-base`. Hacerla responsiva con `sm:`/`lg:` en ~230 puntos de
llamada es inviable de mantener.

### B5. Los documentos prometen temas intercambiables que no existen
Los tres docs hablan del "tema desbloqueado con el PIN 7890" y de leer "el objeto del
tema activo". En el código, `theme.js` exporta **una** constante `colors`; no hay
conmutador ni PIN 7890. El sistema de estilos en línea paga el coste (verbosidad,
imposible usar `hover:`/`sm:` sobre esos colores) sin dar el beneficio.

---

## C. Decisiones tomadas (2026-08-22)

1. **Central entra en el sistema de diseño.** Venía del proyecto anterior sin tocar; se
   adapta a los colores y tipografía de Campo.
2. **Radios unificados** entre las dos superficies.
3. **Pizarra es el tema único**, el azul del Doc1 §1.1. No hay conmutador ni PIN 7890;
   los documentos que lo describían quedan corregidos.

---

## D. Lo que se hizo

### Paleta (`tailwind.config.js`)
`src/theme.js` pasa a ser la fuente única: el config lo importa y expone los nueve
tokens como colores de Tailwind (`primary`, `navy`, `line`, `muted`, `danger`, `appBg`).
La escala `gray` deja de ser la cálida heredada y pasa a ser la del tema
(`gray-200` = `line`, `gray-500` = `muted`, `gray-700` = `navyMedium`,
`gray-900` = `navyDark`), con lo que las 242 clases `gray-*` de Central adoptan la
paleta de Campo sin editarlas. `green` y `red` se enfrían para acompañarlas. El fondo
del `body` y el `theme-color` del `index.html` pasan de #F6F6F4 a `appBg` #EEF1F4.

Las fuentes ya eran comunes: `index.html` carga Instrument Sans e IBM Plex Mono y
`index.css` las aplica al `body`, así que Central ya las heredaba.

### Bugs
- `primitives.jsx`: `<n/>` y `<e/>` → el componente `icon`. **AvatarIcon e IconBubble
  volvieron a pintar iconos** en sus 5 puntos de uso.
- `App.jsx`: fuera el `subtitle="Transparente sobre Inicio"`.
- Foco verde en los 3 sitios → `primary`; y el `:focus-visible` de `index.css`, que se
  definía verde y se pisaba a sí mismo con azul, queda declarado una sola vez.
- `active:scale-97` → `active:scale-95`.

### Estructura
Cabecera, barra de pestañas y contenido comparten contenedor
(`max-w-md sm:max-w-2xl lg:max-w-4xl`) en Campo y en Central: 12 contenedores de
Central migrados, la barra de pestañas bajada de `lg:max-w-5xl`, y las dos cabeceras
—que iban a ancho completo— envueltas en el mismo contenedor. Relleno
`px-4 sm:px-6 lg:px-8`, `pt` creciente y `gap-3 sm:gap-4 lg:gap-5` en la cuadrícula,
según Doc2 §3.2 y §4.

### Radios
Los valores secos (`lg` 0.3rem, `xl` 0.4rem, `2xl`/`3xl` 0.5rem) se mudan de override
de clase en `index.css` a `borderRadius` en el config. Eso arregla de paso un fallo que
nadie había visto: las variantes responsivas (`sm:rounded-xl` de los modales) se
saltaban el override y volvían al radio grande de Tailwind en tablet. Los 3 campos de
texto de Central que iban a `rounded-xl` pasaron a `rounded-lg`.

### Tipografía responsiva
En `index.css`, dos media queries que pisan las utilidades ya generadas
(`.text-\[13px\]`, `.text-xs`, `.eyebrow`…) con los valores del Doc1 §2.2. Cero
ediciones en componentes. Excepción: los dos logotipos llevan 15px en línea, que gana
a la media query.

*ponytail: depende de los nombres de clase exactos. Si algún día se unifica la
tipografía en clases semánticas (`.t-body`, `.t-title`…), ese bloque se sustituye.*

### Estados de puntero
`@media (hover: hover) and (pointer: fine)`: `brightness(.96)` en botones no
deshabilitados, fondo `line` en pestañas inactivas, sombra suave en
`.card-interactiva` (que `Card` se pone sola cuando recibe `onClick`, más `WorkerRow`).
Van en CSS porque el color de fondo de esos elementos llega en `style={{}}` en línea,
que gana a cualquier clase de Tailwind.

### La prueba que faltaba
El smoke test ya buscaba "etiquetas desconocidas", pero con una lista fija de nombres
de dos letras que no incluía `n` ni `e` — por eso los iconos invisibles pasaron. Ahora
comprueba que **toda** etiqueta de 1-2 letras sea HTML real. Verificado a la inversa:
reintroduciendo `<n/>` a mano, el test falla.

Estado: `npm run build`, `npm test` y `npm run smoke` (17 pantallas) en verde.

---

## E. Instalable (PWA)

No existía **nada**: ni `public/`, ni manifiesto, ni service worker, ni un solo
icono — tampoco favicon. Se montó entero.

### Iconos (`FRONTEND/public/`)
Una **E** de cuatro barras sobre `navyDark`, con la barra central en `primary`.
Doble lectura buscada: la inicial, y las líneas de un parte. Dibujada como
rectángulos y no con tipografía, porque un icono que depende de una fuente se
rompe donde esa fuente no está, y estos se rasterizan fuera del navegador.

| Fichero | Tamaños | Para |
|---|---|---|
| `favicon.svg` | vectorial | Pestaña del navegador |
| `favicon.ico` | 16 · 32 · 48 | Navegadores antiguos, accesos directos |
| `iconos/icono-192.png`, `icono-512.png` | 192 · 512 | Los dos que exige el manifiesto |
| `iconos/icono-recortable-192/512.png` | 192 · 512 | *Maskable*: Android recorta con la silueta del sistema y sólo garantiza el 80% central |
| `iconos/apple-touch-icon.png` | 180 | iOS. Cuadrado y opaco: el sistema pone la esquina |
| `iconos/marca.svg`, `marca-recortable.svg` | fuente | De donde salen los PNG |

### Manifiesto y service worker
`manifest.webmanifest` con `display: standalone`, `theme_color` #FFFFFF (la
cabecera de la aplicación es blanca, así no hay costura en la barra de estado) y
`background_color` `appBg` para la pantalla de arranque. `index.html` añade las
metaetiquetas de iOS, que no lee el manifiesto.

`sw.js` son ~40 líneas escritas a mano, sin `vite-plugin-pwa`: navegación con red
primero y respaldo en el último `index.html`, assets con caché primero (los
nombres de Vite llevan hash, así que nunca quedan obsoletos), y **todo lo que va
a Supabase se deja pasar sin tocar**. Un parte servido desde caché sería peor que
un error honesto. Se registra sólo en producción.

Verificado sirviendo `dist/`: los siete recursos responden 200 con su tipo MIME
correcto, y el manifiesto pasa los requisitos de instalación (nombre, `start_url`,
`display`, iconos de 192 y 512, variante *maskable*).

**Pendiente conocido:** el service worker cachea sobre la marcha, no precarga.
La primera visita sin cobertura no abre. Resolverlo pide precargar el manifiesto
de assets de Vite, y ahí sí compensaría `vite-plugin-pwa`.

---

## F. Documento consolidado

`DOCUMENTOS IMPORTANTES/estajos-design.html` — «Estajos en pantalla», en la misma
casa que `estajos-por-dentro.html` y `estajos-en-postgres.html`. Dieciséis
secciones: la regla del tema único, dónde vive cada valor, paleta, tipografía y
escala, quiebres y contenedores, espaciado, radios, elevación, componentes,
interacción, marca, PWA, once reglas de oro, y lo que queda abierto.

---

## G. Aplazado a propósito

- Tercer punto de quiebre `xl:` para monitores muy grandes. `lg:max-w-4xl` centrado se
  sostiene a 1920px; se añade cuando haya una queja real.
- Botones más pequeños en escritorio (Doc3 §8.1) y área de clic reducida en los
  icono-botón (§11): riesgo de accesibilidad a cambio de nada visible, y la aplicación
  se usa también en tablet táctil.
- Unificar la tipografía en clases semánticas. Hoy la escala responsiva funciona sin
  ello; se hace si algún día estorba.
