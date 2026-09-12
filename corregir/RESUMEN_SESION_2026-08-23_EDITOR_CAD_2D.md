# Resumen de Sesión — Editor CAD 2D (aluminio y vidrio), fase 1

## Proyecto
- Workspace: `corregir`
- Fecha: 2026-08-23
- Contexto: continuación de `RESUMEN_SESION_2026-08-22_PAGOS_RUTA_REMETRO_DISENO.md`.
  Esa sesión había dejado un editor de diseño 2D basado en un árbol binario
  simple (un nodo = un panel). Esta sesión arrancó con un pedido de
  refactor grande ("Master Prompt V3": sistema CAD 2D paramétrico con
  cortes a 45°/90°, sistemas corredizos/batientes/fijos combinables, y
  optimización de materiales) y terminó construyendo el motor geométrico
  nuevo, conectándolo al flujo real de producción, y corrigiendo varios
  bugs de diseño reportados sobre la marcha por el usuario (aluminio
  duplicado, ruta de entrega, imagen de referencia).

---

## 1. Pedido original y alcance acordado

El usuario pidió un "Editor CAD 2D Paramétrico" completo: grafo de
contenedores (Marco > Zonas > Hojas), cortes a 45°/90° con kerf, sistemas
combinables (corrediza/batiente/fijo), y motor de optimización propio en
TypeScript.

Dado el tamaño del pedido (semanas de trabajo real) se acordó con el
usuario, vía preguntas explícitas antes de empezar:

- **Optimización**: reimplementar en TypeScript (no reusar el backend
  Python `backend-optimizacion` para esto — decisión explícita del
  usuario). **Pendiente para una fase 2**, no se tocó en esta sesión.
- **Integración**: nuevo módulo dentro de la app existente
  (`frontend/Reac/mi-proyecto`), no un proyecto aparte.
- **Alcance de esta sesión**: fase 1 — modelo geométrico core
  (`ContainerGraph`/`DeductionEngine`/`AngleCalculator`) + editor visual
  básico funcionando de punta a punta. `AluminumOpt1D.ts`/`GlassOpt2D.ts`/
  `CutVisualizer.tsx` quedaron explícitamente fuera de esta fase.

Es la primera vez que el proyecto usa TypeScript — se agregó
`tsconfig.json` (solo para autocompletado/chequeo de tipos en el editor;
Vite ya compila `.ts`/`.tsx` de fábrica, sin plugins nuevos).

---

## 2. Motor geométrico nuevo

`frontend/Reac/mi-proyecto/src/engine/geometry/`:

- **`ContainerGraph.ts`** — modelo de datos: un grafo plano (mapa
  `id -> nodo`, no un árbol anidado) de Zonas. Cada Zona es un hueco que
  puede: quedar vacía, dividirse en dos Zonas hijas (`splitZone`), o
  recibir un Sistema (`insertSystem`) que ya trae sus paños y perfiles
  calculados. Expone `listAllPanels`/`listAllProfileBars`/`summarizeGraph`
  para que cualquier consumidor (editor, optimizador) lea el diseño
  completo sin conocer la implementación interna.
- **`DeductionEngine.ts`** — fórmulas de holguras/traslapes por tipo de
  sistema (ver sección 9 para el rediseño que sufrió a mitad de sesión).
  A propósito no trae tablas de descuento por catálogo de fabricante
  (Cuprum, Miyasato, etc.) — esos valores los pasa el operador como
  configuración.
- **`AngleCalculator.ts`** — matemática de cortes a inglete 45° (punta
  larga/punta corta) y corte recto 90°, más funciones de kerf para el
  futuro optimizador.

---

## 3. Editor visual

`frontend/Reac/mi-proyecto/src/components/editor/`:

- **`Workspace2D.tsx`** — canvas SVG interactivo: click para seleccionar
  una zona, dividirla (vertical/horizontal, medida exacta en cm — no
  arrastre, mismo criterio de precisión de fabricación que la sesión
  anterior), o insertar un sistema. Acepta `initialWidth`/`initialHeight`/
  `initialProfileWidth`/`title`/`onChange` para poder embeberse en otros
  componentes (usado por `DisenoServicio.jsx`, ver sección 6) sin dejar de
  funcionar standalone.
- **`Toolbox.tsx`** — panel de herramientas: dividir zona, insertar
  sistema con su configuración (perfil, hojas, traslape).
- **`PropertiesPanel.tsx`** — inspector de la zona seleccionada: tipo de
  sistema, paños, lista de perfiles con largo y ángulo.

Ruta de prueba dedicada: **`/dev/cad`** (Workspace2D standalone, sin
depender del backend).

Verificado con Playwright en varias vueltas de la sesión: split, insertar
sistema, deshacer, diseños compuestos de hasta 4 sistemas mixtos en un
mismo vano — sin overlaps, sin errores de consola.

---

## 4. Cotas y etiquetas en el plano (pedido del usuario)

El editor no mostraba medidas alrededor del diseño ni qué tipo de sistema
era cada panel (había que hacer click en cada uno). Se agregó:

- Cotas con flechas de ANCHO/ALTO total alrededor de todo el diseño (igual
  estilo que el visualizador de cortes del optimizador).
- Rótulo centrado en cada zona con el tipo (`FIJO`/`CORREDIZA NH`/
  `BATIENTE`/`VIDRIO`) + su medida — mismo estilo que usa el optimizador
  para etiquetar cada pieza cortada.
- En zonas muy angostas (<52px renderizados) se omite el rótulo para no
  desbordar texto fuera de la zona; el detalle completo sigue en
  `PropertiesPanel` al seleccionarla.

---

## 5. Fix: la vista 3D (`ServicioRender.jsx`) no mostraba nada

Bug pre-existente, no relacionado al editor nuevo. Causa: los SVG
isométricos usaban `width:'100%', height:'100%'` solo por CSS, sin
atributos `width`/`height` propios. Dentro de `.ds-svg-wrap`, que usa
`align-items:center` (no `stretch`), el SVG no tenía una altura de
referencia contra la cual resolver ese `100%` y podía colapsar a alto 0.

**Fix:** `svgDimsFromViewBox()` calcula un tamaño intrínseco fijo en px a
partir del `viewBox` (mismo patrón que ya usaba la vista 2D, que sí
funcionaba). De paso se completaron `FONTS.mono` y `COLORS.textMid` en
`colors.js`, referenciados por ese componente pero inexistentes.

---

## 6. Integración al tab DISEÑO real

El editor nuevo vivía solo en `/dev/cad`. El tab **DISEÑO** de
`OBRAS/Servicio.jsx` seguía usando el `DisenoServicio.jsx` viejo (árbol
simple, un solo panel). Se reescribió `DisenoServicio.jsx` para usar
`Workspace2D` + el motor nuevo:

- "Optimizar cortes" arma los productos de vidrio/aluminio a partir de
  `listAllPanels`/`listAllProfileBars` del grafo (sigue llamando al mismo
  backend Python `/api/optimizacion-cortes/calcular`, sin backend nuevo).
  Esto corrigió de paso que antes el marco exterior del vano nunca entraba
  al cálculo de aluminio, solo los divisores internos.
- El contrato de `onGuardarSuccess` cambió de forma (`arbolDiseno` →
  `diseno`, ahora el `ContainerGraph` completo) — verificado que nada lo
  consumía todavía, cambio seguro.
- Se agregó una tarjeta con la **imagen de referencia** del servicio
  (`imagen_url`, que el backend ya devolvía pero no se mostraba en ningún
  lado) al costado del editor, para que el staff tenga la foto que mandó
  el cliente a la vista mientras diseña. Responsive: en pantallas angostas
  pasa arriba del editor.

---

## 7. Incidente: el deploy se rompió (repo divergente)

A mitad de sesión el usuario reportó que el build fallaba en GitHub
Actions (`Could not resolve "../../engine/geometry/ContainerGraph"`).
Investigando se encontró:

- `frontend/Reac/mi-proyecto` es un repo git aparte
  (`github.com/jces-2020/FRONTEND`) que **deploya directo a producción**
  (`vidriobras.com`) por SSH en cada push a `main` — sin staging.
- El código de esta sesión ya estaba en `origin/main`, pero llegado ahí
  por otra vía (no por esta sesión) y mal ubicado: `ContainerGraph.ts` y
  `AngleCalculator.ts` en `src/geometry/` en vez de `src/engine/geometry/`,
  `DeductionEngine.ts` faltaba por completo, y había una copia extraviada
  `src/geometry/Workspace2D.ts` (JSX en un archivo `.ts`, rompía aparte).
- Encima, `origin/main` y la rama local habían divergido: local 18/19
  commits adelante, remoto 44 commits adelante (todo el trabajo real de la
  sesión del 22 — Yape, Ruta de Entrega, Remetro — que nunca se había
  pusheado desde esta máquina).

**Resolución:** se hizo `git merge origin/main` (5 conflictos, todos el
mismo archivo con distinto salto de línea CRLF/LF, sin diferencia real de
contenido), se borraron los archivos extraviados de `src/geometry/`, se
corrió `npm run build` local para confirmar antes de tocar nada más, y
recién ahí se hizo push. **Lección para el futuro: siempre correr el build
local antes de pushear a este repo, porque un push acá es un deploy real e
inmediato.**

---

## 8. Fix: Ruta de Entrega se mostraba sola en el tab Diseño

`OBRAS/Servicio.jsx` renderizaba `<RutaEntrega carritoId={...} />` fuera
de los tabs (visible en todas las pantallas), pero le pasaba `carritoId`
en vez de `presupuestoId`. El gate interno de `RutaEntrega` (mapa detrás
de un botón "Mostrar ruta de entrega") solo se activa con `presupuestoId`
— con `carritoId` cae a la regla de pedidos de producto (auto-mostrar si
supera S/1000), por eso aparecía sin botón.

**Fix:** se agregó un fetch propio en `Servicio.jsx` (mismo patrón que ya
usa `Remetro.jsx`) para resolver `presupuestoId` + monto total, y se le
pasa eso a `RutaEntrega`. A pedido explícito del usuario quedó visible en
**todas** las pestañas (no solo Remetreo como estaba documentado en la
sesión anterior), pero ahora sí detrás del botón. Verificado con
Playwright + mocks: el botón aparece, el mapa no se auto-abre.

---

## 9. Bug de fondo: aluminio contado dos veces

El usuario notó que insertar 2 "Paño Fijo" lado a lado contaba 3
perfiles (1 divisor + 4 del paño A + 4 del paño B) para lo que en la
realidad es 1 solo perfil compartido. Causa raíz: cada Zona ya queda
delimitada por aluminio real (el marco exterior del vano, o el divisor
creado al dividir), pero `deduceFixedPanel` y la jamba de
`deduceHingedDoor` le agregaban **otro marco completo de 4 barras**
encima de ese mismo borde — doble conteo. Mismo problema, más leve, en el
riel lateral de las corredizas.

**Fix en `DeductionEngine.ts`:**
- `deduceFixedPanel`: ya no genera perfiles. Solo el vidrio, con la
  holgura de junquillo (garra liviana, no barra estructural).
- `deduceHingedDoor`: la jamba deja de generar perfiles; solo la hoja
  móvil (con bisagras) sigue contando aluminio nuevo de verdad.
- `deduceSlidingSystem`: el riel deja de tener lados izquierdo/derecho
  (ahí la hoja ya apoya contra el marco/divisor existente) — se queda solo
  con riel-superior/riel-inferior, que sí son un perfil real y distinto
  (el canal de deslizamiento).
- `MIN_ZONE_CM` bajó de 10 a 3cm — no representaba una separación con la
  pared (el hueco interior ya arranca justo después del marco exterior,
  sin holgura extra) sino solo el mínimo práctico para no crear una franja
  demasiado angosta al dividir; con 10 bloqueaba divisiones legítimas
  cerca de un borde.

Verificado con un diseño compuesto de 4 sistemas mixtos (300×250cm):
perfiles bajó de 35 a 21, aluminio de 56.33m a 35.49m.

---

## 10. Sistema nuevo: "Vidrio" (sin aluminio)

Pedido del usuario: quería una opción de vidrio puro, 0cm de holgura, para
cuando él mismo arma el aluminio a mano dividiendo zonas y no quiere que
el motor le agregue ninguna garra encima (a diferencia de "Paño Fijo", que
sigue con su pequeña holgura de captura de junquillo).

`deduceGlassOnly()`: un solo panel del tamaño exacto de la zona, sin
perfiles. En el Toolbox el campo "Perfil (cm)" se oculta para este tipo
porque no se usa; en `PropertiesPanel`/`Workspace2D` también se ocultan el
rótulo de perfil y el fondo de "aluminio" (que no aplica).

Verificado: zona de 95×141cm con Vidrio queda con el panel exactamente
95.0×141.0cm — cero recorte, cero perfiles.

---

## 11. Metodología de verificación usada en toda la sesión

Cada cambio de UI/lógica se probó con un servidor `vite dev` real +
Playwright (headless Chromium, instalado en el scratchpad de la sesión,
reusando el navegador ya cacheado por el sistema) — nunca se dio por
buena una implementación solo por compilar. Se mockearon los endpoints del
backend (`/api/presupuestos/...`, `/api/ubicacion/...`,
`/api/optimizacion-cortes/calcular`) con `page.route()` para poder probar
`DisenoServicio.jsx`/`Servicio.jsx` de punta a punta sin depender del
backend Flask corriendo. Rutas de prueba temporales (`_TempTest*.jsx`) se
crearon y borraron en cada vuelta, nunca quedaron commiteadas.

---

## 12. Pendiente / Fase 2 (no se tocó en esta sesión)

- `AluminumOpt1D.ts` / `GlassOpt2D.ts` — reimplementación en TypeScript
  del optimizador (hoy `DisenoServicio.jsx` sigue llamando al backend
  Python existente, que es maduro y probado).
- `CutVisualizer.tsx` dedicado para el resultado (hoy se reusan las
  tarjetas de `DisenoServicio.jsx`).
- Junquillo como accesorio liviano aparte (hoy el Paño Fijo no genera
  ningún perfil ni siquiera el junquillo; podría trackearse como ítem
  separado, no estructural).
- Plantillas de sistemas con medidas de catálogo real (Cuprum/Miyasato) en
  vez de tipear "Perfil (cm)" cada vez.
- Validación de combinaciones inviables (ej. corrediza en zona demasiado
  angosta) con mensajes más específicos.
- Conectar la vista 3D (`ServicioRender`) al mismo `ContainerGraph`, hoy es
  un render aproximado aparte que no lee el diseño real.
- Indicador visual de apertura para Puerta Batiente (hoy se dibuja igual
  que un paño fijo, el cálculo es correcto pero no hay arco de apertura).
- El usuario mencionó el software "Ingenio de Grupo 77" como referencia de
  cómo debería comportarse el motor — no se tiene acceso a ese software;
  si el usuario comparte capturas/manual, ajustar el motor contra eso en
  vez de contra criterio propio.

---

## 13. Checklist de despliegue

- [x] Todo lo de esta sesión ya está pusheado a `origin/main`
      (`FRONTEND` repo) — commits desde `5a0052f` hasta `152b388`.
- [ ] Confirmar en GitHub Actions que el deploy corrió bien después del
      incidente de la sección 7.
- [ ] Probar en producción real: tab DISEÑO con un servicio real (no
      mockeado), Optimizar cortes con datos reales, botón de ruta de
      entrega en cada tab.
- [ ] Pedirle al usuario capturas/medidas reales de perfiles de catálogo
      si quiere que el motor calce más de cerca con su fabricante.
