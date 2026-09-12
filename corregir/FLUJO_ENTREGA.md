# Flujo de Entrega — de la compra a la notificación, optimización y cortes

Documento de referencia del recorrido completo de una **entrega** (pedido de
productos, no servicio): dónde se genera cada dato, en qué tabla queda y qué
endpoint lo lee. Todo gira alrededor de `venta` como tabla central; `carrito_id`
solo agrupa una compra puntual (una barra de progreso).

## 0. Tablas involucradas (esquema actual)

- `carrito_compras(id_carrito, estado)` — **solo** eso. Ya no tiene `nombre` ni
  `cliente_id`. Se crea uno nuevo por cada compra ("una barra de progreso por
  compra"). El dueño se resuelve siempre a través de `venta.cliente_id`.
- `venta(id_venta, monto, fecha_venta, metodo, cliente_id, producto_id,
  carrito_id, cantidad, registro_pago_id, tipo_venta_id, presupuesto_id)` —
  fuente de verdad de cada línea comprada (plancha o corte).
- `cortes(id_corte, ancho_cm, alto_cm, cantidad, estado, fecha_registro,
  normbre, venta_id)` — **solo** se relaciona por `venta_id`. Ya no tiene
  `carrito_id` ni `producto_id` propios; el producto se obtiene vía
  `venta.producto_id`.
- `notificacion(id_notificacion, nombre, descripcion, estado_notificacion_id,
  tipo, fecha, venta_id, tipo_notificacion_id)` — **no** tiene `id_cliente`;
  el cliente se resuelve vía `venta.cliente_id`. `descripcion` guarda un JSON
  (o texto con `(Carrito: <uuid>)`) con metadatos: `carrito_id`, `cantidad`,
  `en_proceso_por_id`, `en_proceso_por_nombre`, `en_proceso_at`.
- `detalle_producto(id, producto_id UNIQUE, forma, serie, uso_servicio,
  rebaje_mm, cara_visible_mm, canal_ancho_mm, barra_largo_cm, tolerancia_mm,
  espesor_mm, plancha_ancho_cm, plancha_alto_cm, medidas jsonb)` — **por
  producto**, no por categoría. Reemplazó a la tabla legado `categoria_detalle`
  (que ya no existe). Acá vive la medida real de plancha (vidrio) o largo de
  barra (aluminio) que usa la optimización — antes estaba hardcodeada en
  300×300 en el frontend.
- `merma(id_merma, id_categoria, ancho_cm, alto_cm, lugar, nombre, cantidad,
  descripción, area, fecha_registro)` — retazos de inventario disponibles
  para reutilizar en un corte nuevo (tab RETAZOS).

## 1. Compra → se generan carrito, venta, cortes y notificación

Dos entradas posibles, mismo resultado:

### 1a. Pago online del cliente
`POST /api/pagos/confirmar_compra` — `backend/app/controllers/pagos_mercado_pago_controller.py::confirmar_compra`

1. Crea un `carrito_compras` nuevo (`{"estado": "inicio"}`).
2. Productos tipo *plancha* → se insertan directo en `venta` (agrupados por
   `producto_id`, con `carrito_id`, `cliente_id`, `tipo_venta_id`).
3. Productos tipo *corte* → **por cada corte**: primero se crea su propia fila
   en `venta` (mismo `carrito_id`/`cliente_id`), y recién con ese `id_venta`
   se inserta la fila en `cortes` (`venta_id`, `ancho_cm`, `alto_cm`,
   `cantidad`, `estado: "pendiente"`).
4. Se descuenta stock de `productos`.
5. Se crea la `notificacion` (`tipo: "entrega"`, `estado_notificacion_id`
   = PENDIENTE, `venta_id` = la primera venta creada, `descripcion` =
   `"Pago {payment_id} - items: N (Carrito: {carrito_id})"`).

### 1b. Venta manual del admin (mostrador)
`POST /api/compra/realizar` — `backend/app/services/compra_service.py::guardar_flujo_compra`

Mismo patrón que 1a: crea carrito, guarda planchas vía
`_guardar_lineas_venta`, guarda cortes vía `_guardar_cortes_como_venta`
(crea venta por corte y recién ahí el registro en `cortes` con `venta_id`),
y crea la notificación (`descripcion` = nombres de productos + `(Carrito: id)`).

> Antes ambas rutas insertaban en `cortes` usando `carrito_id`/`producto_id`
> directos (columnas que ya no existen) — se corrigió para que todo pase por
> `venta_id`.

### Nota — comprobante (boleta/factura)
`POST /api/registro-pago/guardar-comprobante` (`registro_pago_comprobante_service.py`)
**no** crea cortes ni notificación nueva; solo genera el PDF y registra el
pago en `registro_pago`. Antes también insertaba una segunda notificación
duplicada — se eliminó, la única notificación de entrega es la del paso 1.

## 2. La notificación aparece en el Panel de Obras

`GET /api/admin/notificaciones?tipo=ENTREGA` —
`backend/app/controllers/pedidos_detalle_controller.py::listar_notificaciones_admin`

- Lee todas las filas de `notificacion`, parsea `descripcion` para sacar
  `carrito_id` y demás metadatos.
- Resuelve el estado del carrito (`carrito_compras.estado`) en lote.
- **Autolimpieza en cada listado:**
  - Notificación **huérfana** (su `carrito_id` ya no existe en
    `carrito_compras`) → se borra sola y no se devuelve.
  - Notificación **duplicada** (mismo `carrito_id` que otra más reciente,
    remanente del bug del comprobante) → se borra la más vieja, queda solo
    la última.
- El frontend (`GestionObras.jsx`) pinta una tarjeta por notificación con
  nombre, fecha, badge de estado y el chip de cantidad de productos.
- El chip de cantidad usa `GET /api/admin/pedidos/cantidades?carrito_ids=...`
  (una sola consulta en lote a `venta`+`cortes`, no el detalle completo) y
  solo se pide para las tarjetas ya paginadas/visibles (carga progresiva al
  hacer scroll).

## 3. Abrir la entrega ("Realizar") → cortes + optimización

Al hacer click en **Realizar** se marca la notificación `EN_PROCESO`
(`PATCH/POST /api/admin/notificaciones/<id>/estado`, con lock por
trabajador) y se abre `OBRAS/Entrega.jsx`.

### 3a. Traer los cortes del pedido
`GET /api/cortes/notificacion/<notificacion_id>` —
`backend/app/controllers/cortes_produccion_controller.py::get_cortes_por_notificacion`

1. Lee `notificacion.descripcion` y `venta_id`.
2. Saca el `carrito_id` del JSON/texto de `descripcion`.
3. Llama a `obtener_cortes_agrupados_por_producto(carrito_id)` →
   `cortes_produccion_service.py::obtener_cortes_por_carrito`:
   - `venta` por `carrito_id` → mapa `id_venta → producto_id`.
   - `cortes` por `venta_id in (...)`.
   - `productos` por esos `producto_id` (nombre, código, categoría, ubicación
     en almacén).
   - Arma cada corte con `ancho_cm`/`alto_cm`/`cantidad` reales y el nombre
     del producto (o `corte.normbre` o `"Corte personalizado"` si no hay
     producto vinculado — nunca queda en blanco).
4. El frontend arma la tabla de cortes (columna MEDIDAS) y las estadísticas
   de plancha con esos datos.

### 3b. Optimizar el corte (guillotina vidrio + FFD aluminio)
`POST /api/optimizacion-cortes/calcular` (alias `/api/opt/calcular`) —
`backend/app/controllers/optimizacion_cortes_controller.py` →
`optimizacion_cortes_service.py` (gateway) → **microservicio separado**
`backend-optimizacion` (FastAPI, puerto 5003).

- Es una llamada **servidor-a-servidor** (`requests.post` desde el backend
  principal a `OPTIMIZATION_BACKEND_URL`, default `http://localhost:5003`).
  El navegador nunca le habla directo a ese servicio — por eso un fallo acá
  no es CORS, es que la petición no llega (URL/puerto mal configurado o
  servicio caído). Timeout del gateway: 120s (antes 30s, insuficiente para
  lotes grandes de cortes → se resolvía en el microservicio pero el gateway
  ya había cortado la conexión y devuelto 500).
- El microservicio **no toca la base de datos**: recibe las piezas
  (`{ancho, alto, cantidad}` para vidrio, `{largo, cantidad}` para aluminio)
  y devuelve el layout + eficiencia.
  - Vidrio: `guillotine_service.py` (nesting 2D). `guillotine_engine.py` es
    código muerto, no se usa.
  - Aluminio: `bar_packing_service.py` (First-Fit Decreasing, 1D). Estaba
    **deshabilitado** — el endpoint `POST /aluminio` no existía en
    `optimization_routes.py`, por eso el botón ALUMINIO tiraba
    `404 {"detail":"Not Found"}`. Se agregó la ruta y el modelo
    `OptAluminioRequest`.
- **Medida real de plancha/barra**: `Productos.jsx` (panel DISEÑO VISUAL)
  consulta `GET /api/productos/por-nombre/<nombre>` (que ahora embebe
  `detalle_producto(*)`) para el producto seleccionado y arma
  `plancha_ancho_cm`/`plancha_alto_cm` desde ahí — 300×300 solo si el
  producto no tiene su propio `detalle_producto`. Para aluminio no hay "un"
  producto seleccionado (se optimizan todos los productos aluminio del
  pedido a la vez): se corre **una optimización por producto**, cada una con
  su propio `barra_largo_cm`, y se concatenan las barras resultantes para
  mostrarlas juntas.
- **Solo VIDRIO/ALUMINIO entran a nesting.** `separarPorCategoria` filtraba
  antes por "si no dice ALUMIN, es vidrio" — eso metía productos de
  categoría ACCESORIOS al nesting de vidrio (ej. un producto "JHG" que era
  un accesorio aparecía como pestaña de corte de vidrio). Ahora exige
  match explícito de categoría; otras categorías no se cortan.
- **Loop infinito corregido**: `dimsVidrio` se armaba como objeto literal
  nuevo en cada render; al ser dependencia de `optimizarVidrio`
  (`useCallback`) disparaba su propio `useEffect` en cada actualización de
  estado, generando un flood de `POST /calcular` sin parar hasta saturar el
  microservicio (500s en cadena). Ahora `dimsVidrio` está memoizado
  (`useMemo`) por los valores numéricos, no por referencia de objeto.
- **Estado vacío real**: si la entrega no tiene ningún corte de vidrio,
  antes se quedaba en "Calculando layout…" para siempre (loader infinito).
  Ahora, si `vidriosUnicos.length === 0`, se muestra "No hay cortes de
  vidrio en esta entrega." en su lugar.
- El backend principal corre con `app.run(..., threaded=True)` — antes era
  single-threaded (servidor de desarrollo Flask), así que una optimización
  larga bloqueaba **todas** las demás peticiones (polling de notificación,
  merma, etc.) hasta terminar, apareciendo como 500s intermitentes en
  llamadas sin relación aparente.

### 3c. Productos comprados (tab PRODUCTOS, `Materiales.jsx`)
`GET /api/entrega/productos/notificacion/<id>` —
`entrega_productos_controller.py` → `entrega_productos_service.py` →
`venta_detalle_service.py::obtener_detalle_venta_por_carrito`.

- Arma el detalle desde `venta` (fuente primaria): una `venta` **sin**
  cortes asociados = línea de **plancha completa**; una `venta` **con**
  cortes = línea de **corte personalizado**.
- El mismo producto puede aparecer **dos veces**: una fila como plancha
  comprada (con su cantidad real) y otra fila agrupada como "corte" (todas
  las piezas cortadas de ese producto colapsadas en una sola fila,
  cantidad = 1 — el detalle pieza por pieza vive en el tab CORTES, no acá).
- Bug corregido: el `select` a `productos` pedía columnas `fila`/`columna`
  directas, que no existen ahí (están en `almacen`, vía `almacen_id`) —
  rompía la consulta completa y dejaba **todos** los productos en blanco
  (nombre "Cortes personalizados", categoría/stock/precio en 0). Se
  corrigió el `select` para usar `almacen(fila,columna)` +
  `categoria(descripcion)`.
- Bug corregido: `entrega_productos_service.py` leía `p.get("producto_id")`
  cuando la clave real era `id_producto` — rompía el agrupamiento y forzaba
  `origen="plancha"` en todo (incluidos los cortes).
- La UI ya no muestra columna **Stock** ni el aviso "Solo cortes" (confundía
  cuando la entrega también tenía productos por entregar).

### 3d. Retazos disponibles (tab RETAZOS, `Retazo.jsx`)
Matching 100% en frontend: por cada corte del pedido, busca en `merma`
(`GET /api/merma/categoria/<id_categoria>`) candidatos donde el retazo sea
de la **misma categoría** y **igual o hasta 30 cm más grande** en cada
dimensión (`MAX_DIM_GAP = 30`, no se puede cortar una pieza de un retazo
más chico). Ordena por similitud de nombre y distancia de medida.

- Antes se mostraba una tarjeta por **cada** corte, incluso sin ninguna
  merma candidata ("No hay mermas con medidas compatibles" repetido). Ahora
  solo se listan los cortes que sí tienen al menos una merma candidata; si
  ninguno tiene, se muestra un mensaje único distinto de "sin cortes
  registrados".

## 4. Finalizar la entrega

`POST /api/entrega/finalizar` — `entrega_finalizacion_controller.py` →
`entrega_finalizacion_service.py::finalizar_entrega_completa`

1. Resuelve `venta_id`s del carrito (`venta.eq(carrito_id)`).
2. Borra los `cortes` de esos `venta_id` (ya no por `carrito_id`).
3. Marca `carrito_compras.estado = "entregado"`.
4. Borra la `notificacion`.

> El detalle de la venta (monto, producto, cliente) **nunca se borra** — es
> el historial. Solo se limpian `cortes` (ya cortados/entregados) y la
> notificación/carrito (que solo son marcadores de progreso).

## 5. Eliminar un pedido manualmente (botón 🗑 en el panel)

`DELETE /api/admin/pedidos/<carrito_id>?notif_id=<id>` — `pedidos_detalle_controller.py::eliminar_pedido_admin`

1. Chequea que nadie más lo tenga `EN_PROCESO` (lock in-memory + BD).
2. **Desvincula** `venta.carrito_id = NULL` para ese carrito (la venta se
   conserva, solo pierde la referencia — necesario porque `venta.carrito_id`
   tiene FK hacia `carrito_compras` y si no se hace esto el DELETE del
   carrito falla en silencio por violación de integridad referencial).
3. Borra `carrito_compras`.
4. Borra la(s) notificación(es): por `notif_id` (clave primaria, siempre
   confiable) + por búsqueda de texto `%carrito_id%` en `descripcion` (por si
   quedó algún duplicado/legado). Verifica filas realmente afectadas antes de
   contar el borrado como exitoso (antes se daba por hecho sin comprobar).

Al desvincularse la venta y borrarse el carrito, la barra de progreso del
cliente (`GET /api/barra_progreso/<cliente_id>`, que arma la lista recorriendo
`venta.cliente_id → carrito_id → carrito_compras`) deja de encontrar esa
compra automáticamente — no hace falta ningún paso extra para que desaparezca
del panel del cliente.

## Resumen visual

```
COMPRA (online o mostrador)
  └─ carrito_compras (nuevo, estado=inicio)
  └─ venta (1 fila por plancha o por corte, con carrito_id + cliente_id)
       └─ cortes (1 fila por corte, venta_id -> esa venta)
  └─ notificacion (tipo=entrega, venta_id=primera venta, estado=PENDIENTE)
           │
           ▼
PANEL DE OBRAS (GestionObras.jsx)
  GET /api/admin/notificaciones?tipo=ENTREGA   (autolimpia huérfanas/duplicadas)
  GET /api/admin/pedidos/cantidades            (chip de cantidad, en lote)
           │  click "Realizar"
           ▼
ENTREGA.jsx (3 tabs: RETAZOS · PRODUCTOS · CORTES)
  GET /api/cortes/notificacion/<id>              (venta_id -> cortes reales)
  GET /api/entrega/productos/notificacion/<id>   (tab PRODUCTOS: plancha vs corte por producto)
  GET /api/merma/categoria/<id_categoria>         (tab RETAZOS: matching por categoría+medida)
  GET /api/productos/por-nombre/<nombre>          (trae detalle_producto: plancha/barra real)
  POST /api/optimizacion-cortes/calcular          (gateway -> backend-optimizacion:5003, 1 call
                                                    por producto vidrio seleccionado / por producto aluminio)
           │  click "Finalizar"
           ▼
  POST /api/entrega/finalizar
    borra cortes (por venta_id) · carrito_compras=entregado · borra notificacion
```
