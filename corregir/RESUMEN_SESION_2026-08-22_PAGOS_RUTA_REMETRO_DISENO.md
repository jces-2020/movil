# Resumen de Sesión — Yape/Caja, Ruta de Entrega, Remetro (fecha+ubicación), Editor de Diseño 2D

## Proyecto
- Workspace: `corregir`
- Fecha: 2026-08-22 / 2026-08-23
- Contexto: continuación de `RESUMEN_SESION_2026-08-18_BARRA_CAJA_DASHBOARD_ETL.md`.
  Esta sesión arrancó revisando un bug de método de pago (Yape guardándose
  como "por tarjeta") y terminó agregando dos features grandes nuevas: ruta
  de entrega en el mapa (con seguimiento GPS en vivo) y un editor interactivo
  de diseño 2D para servicios, conectado al motor de optimización de cortes
  que ya existía.

---

## 1. Bug: pagos no-tarjeta se guardaban como "por tarjeta"

**Causa raíz:** `/api/pagos/procesar_pago` nunca devolvía `payment_method_id`
en la respuesta JSON (ni para Yape ni para tarjeta). El frontend
(`Carrito.jsx::resolverMetodoPago`) no tenía forma de detectar Yape y caía
siempre al `else` final → `"por tarjeta"`. Con tarjeta "funcionaba" solo
porque ese es justo el valor por defecto (coincidencia).

**Confirmado con datos reales:** las 7 ventas de un cliente de prueba que
efectivamente pagó por Yape estaban TODAS guardadas como `metodo: "por
tarjeta"` en la tabla `venta`.

**Fix:** `backend/app/controllers/pagos_mercado_pago_controller.py` —
la respuesta de `/api/pagos/procesar_pago` ahora incluye
`"payment_method_id": payment_method_id` (el mismo valor que decide si la
request va por la rama Yape o tarjeta, no depende de lo que devuelva
Mercado Pago).

**Bug relacionado (mismo síntoma, otra pantalla):** en
`ADMINISTRACIÓN/Cliente.jsx` la columna "Método" de la tabla "Boletas y
Facturas" siempre mostraba "-" porque leía `v.metodo_pago?.descripcion`
(campo que nunca existió) en vez de `v.metodo` (el string plano que sí
manda el backend). Corregido.

### 1.1 Investigado y descartado
- Se sospechó de un doble-disparo de `onPaymentSuccess` en
  `MercadoPagoCardForm.jsx` (auto-timeout de 2.4s + botón "Continuar" del
  modal de éxito) — **se implementó un fix y luego se revirtió a pedido
  explícito del usuario** ("no edites nada de mi método de pago, eso ya
  está funcionando correctamente"). El archivo quedó sin cambios netos.
- Se investigó por qué "Cuadre de Caja" parecía mostrar "solo 1 pago" — no
  era un bug: los pagos de prueba estaban repartidos en distintos días
  (08-18, 08-19 ×3, 08-20 ×1) y Cuadre filtra por el día activo. Comportamiento
  correcto.

---

## 2. Bug: "Comprobantes" duplicados en Cuadre de Caja

**Causa raíz:** `caja_cuadre_controller.py::obtener_payload_cuadre_caja()`
armaba la lista de `comprobantes` iterando **por cada fila de `venta`** (una
por producto/línea), no por cada `registro_pago` real. Un pedido con varios
productos comparte un solo `registro_pago_id` (un solo PDF), pero se
mostraba como varias filas duplicadas en la tabla.

**Fix:** se agregó un `set()` de `registro_pago_id` ya vistos — los totales
por método/tipo (arriba en Cuadre) siguen sumando cada línea de venta
(correcto), pero la lista de "Comprobantes" ahora muestra **una sola fila
por comprobante real**, usando el `total` de `registro_pago`.

Archivo: `backend/app/controllers/caja_cuadre_controller.py`.

---

## 3. Modo prueba de pagos y comprobantes

A pedido del usuario, se revirtió a modo prueba (contrario a la sesión
anterior, que lo había puesto en producción):
- `backend/app/services/mercado_pago_service.py` → `MODO_PRUEBA = True`
- `backend/app/services/facturacion_service.py` → `MODO_PRUEBA = True`

Con esto, pagos y comprobantes quedan simulados (no se cobra ni se emite
nada real en el proveedor externo) mientras se sigue probando.

---

## 4. Ruta de entrega en el mapa (nuevo — `RutaEntrega.jsx`)

### 4.1 Diseño
Componente reutilizable `frontend/.../OBRAS/RutaEntrega.jsx`:
- Traza la ruta desde la tienda (`ORIGEN_TIENDA`, coordenadas exactas
  confirmadas por el usuario: `-12.066397, -75.200070`, Jr. Los Comuneros
  1286, Huancayo) hasta la ubicación guardada del cliente, usando
  `google.maps.DirectionsService`/`DirectionsRenderer` (Maps JavaScript API,
  ya cargada en el proyecto vía `VITE_GOOGLE_MAPS_API_KEY`).
- Considera tráfico en tiempo real (`drivingOptions` con `departureTime`).
- **Pedidos de producto** (`carritoId`, usado en `Entrega.jsx`): la ruta se
  muestra automáticamente si el pedido supera S/ 1000; si no, aparece un
  botón "Mostrar ruta de entrega".
- **Servicios** (`presupuestoId`, usado en `Remetro.jsx`/`Servicio.jsx`):
  siempre queda detrás del botón "Mostrar ruta de entrega" (el mapa ocupa
  mucho espacio y se ve en todos los tabs de Servicio, no solo Remetro) —
  decisión final tras iterar con el usuario.
- **Seguimiento GPS en vivo** (opcional, botón "Iniciar seguimiento GPS"):
  usa `navigator.geolocation.watchPosition` para mover un punto azul sobre
  el mapa en tiempo real (sin volver a llamar la Directions API en cada
  movimiento, para no gastar cuota). Muestra "En camino — faltan X m/km".
  A ≤60 metros del destino: el punto pasa a verde y aparece
  "✅ Has llegado al destino", deteniendo el GPS automáticamente.

### 4.2 Vinculación ubicación ↔ pedido específico (bug de diseño encontrado)
Un mismo cliente puede tener **varias direcciones guardadas** (una por cada
vez que emitió comprobante — se ve en la tabla `ubicacion`, sin límite de
filas por cliente). El primer diseño tomaba "la más reciente del cliente",
lo cual es incorrecto si el cliente hizo pedidos con direcciones distintas.

**Fix (con aprobación del usuario, verificado que no genera bucle en el
esquema):**
- `ubicacion.carrito_id` (nueva columna, sin FK a propósito — `carrito_compras`
  borra filas ~60s después de completar una entrega, y no se quiere acoplar
  ese borrado ni perder el historial de ubicación).
- `ubicacion.presupuesto_id` (nueva columna, mismo criterio) — para
  servicios, que no tienen `carrito_id` hasta más adelante en el flujo.
- El endpoint `GET /api/ubicacion/ruta/<carrito_id>` prueba primero el
  `carrito_id` exacto, y solo si no hay match cae al respaldo "más reciente
  del cliente" (para pedidos de antes de este cambio).
- Nuevo endpoint `GET /api/ubicacion/ruta/presupuesto/<presupuesto_id>` para
  servicios (Remetro), que aún no tienen carrito real.
- Se hiló el `carrito_id` **real** (el que genera `confirmar_compra`, antes
  se descartaba) por: `Carrito.jsx` → `ComprobantePago.jsx` → `ModalFacturacion.jsx`
  → payload de `ubicacion` → `facturacion_controller.py`.
- `Servicio.jsx` (VENTA, cotización) también manda `carrito_id`/`presupuesto_id`
  al guardar su propio comprobante.

Archivos: `RutaEntrega.jsx` (nuevo), `Entrega.jsx`, `Servicio.jsx` (OBRAS),
`Carrito.jsx`, `ComprobantePago.jsx`, `ModalFacturacion.jsx`,
`ubicacion_controller.py`, `facturacion_controller.py`.

**Pendiente:** ninguno — coordenadas de la tienda ya confirmadas exactas.

---

## 5. Remetro: fecha + hora + ubicación de la visita (nuevo)

Pedido del usuario: al ingresar la cotización de un servicio, capturar
**cuándo y dónde** se va a ir a tomar las medidas exactas (remetro).

### 5.1 Captura (staff, `VENTA/Servicio.jsx` — pantalla "Panel de Ventas → SERVICIO")
Nueva tarjeta "Remetro — visita para tomar medidas exactas":
- Input `datetime-local` (fecha **y hora**, no solo fecha).
- Dirección + mapa (reusa `MapaUbicacion.jsx`, el mismo componente de
  facturación — pin arrastrable, autocompletado, GPS).
- Al guardar (`/api/presupuesto_guardar`), se persiste `fecha_remetro`
  (ahora `timestamp`, no `date`) en cada presupuesto del lote, y se crea
  **una** fila en `ubicacion` ligada al primer presupuesto del lote (todo el
  lote comparte una sola visita).

### 5.2 Mostrado (trabajador, `OBRAS/Remetro.jsx`)
- Muestra "Visita para tomar medidas: 25 de agosto de 2026 a las 1:44 a. m."
  arriba del panel de optimización.
- Debajo, `<RutaEntrega presupuestoId=... monto=... />` (ruta hacia esa
  ubicación, botón "Mostrar ruta de entrega").
- El campo "FECHA PARA REALIZAR EL SERVICIO" (fecha de instalación, la que
  el trabajador agenda después de medir) también pasó de `date` a
  `datetime-local`.

### 5.3 Mostrado (cliente, `PanelCliente.jsx`)
Debajo de cada barra "Seguimiento de Servicio": **"El servicio se instalará
el día 25 de agosto de 2026 a las 1:44 a. m."** (fecha/hora en español, con
buena ortografía).

**Bug de enlace encontrado y corregido (importante):** la fecha de
instalación vive en `notificacion.descripcion.remetro.fecha_servicio`, de
la notificación **original** de la cotización (ligada a una venta
"ficticia" sin `carrito_id`). El primer intento de resolverla buscaba vía
`venta.carrito_id → venta.id_venta → notificacion.venta_id`, que nunca
coincide (esa venta ficticia no es la del carrito real). Se corrigió el
puente para ir por `presupuesto_id`: `venta(carrito_id=X).presupuesto_id`
aparece en `notificacion.descripcion.presupuesto_ids` de la notificación
original — de ahí se saca `remetro.fecha_servicio`. Verificado contra datos
reales antes de dar por cerrado.

Archivos: `VENTA/Servicio.jsx`, `OBRAS/Remetro.jsx`, `PanelCliente.jsx`,
`presupuesto_cliente_controller.py`, `presupuesto_cliente_service.py`,
`presupuestos_controller.py`, `barra_progreso_api_controller.py`.

---

## 6. Migraciones SQL de esta sesión (correr en Supabase si no se hizo ya)

```sql
-- 1) Ruta de entrega ligada al pedido exacto (no solo al cliente)
ALTER TABLE public.ubicacion
  ADD COLUMN IF NOT EXISTS carrito_id uuid NULL;

-- 2) Remetro: fecha agendada + ubicación de la visita
ALTER TABLE public.presupuesto
  ADD COLUMN IF NOT EXISTS fecha_remetro date NULL;

ALTER TABLE public.ubicacion
  ADD COLUMN IF NOT EXISTS presupuesto_id uuid NULL;

-- 3) fecha_remetro debe guardar también la hora, no solo el día
ALTER TABLE public.presupuesto
  ALTER COLUMN fecha_remetro TYPE timestamp without time zone
  USING fecha_remetro::timestamp without time zone;
```

Ninguna de las columnas nuevas tiene FK a propósito: tanto `carrito_compras`
como los flujos de entrega/servicio borran o reciclan filas, y no se quiere
acoplar ese ciclo de vida al histórico de ubicaciones.

---

## 7. Editor de Diseño 2D interactivo (nuevo — `DisenoServicio.jsx`)

### 7.1 Pedido original
El usuario pidió un "motor de diseño CAD 2D" completo: marco reactivo a la
cotización, división interactiva en paños de vidrio/aluminio, y que el
optimizador de cortes recién corra **después** de terminar el diseño manual.

### 7.2 Investigación previa (evitó reinventar la rueda)
Ya existía un motor de optimización de cortes **maduro y probado**
(`backend-optimizacion`, FastAPI, puerto 5003 — documentado en
`OPTIMIZACION_CORTES.md`): guillotina 2D para vidrio + First-Fit-Decreasing
1D para aluminio, ya usado por la pantalla "Corte de Vidrio Optimizado" de
`Entrega.jsx`/`Productos.jsx`. **No hacía falta construirlo de nuevo.**

Lo que sí faltaba: `DisenoServicio.jsx` ya tomaba el ancho/alto real de la
cotización (eso no estaba roto), pero las divisiones internas las generaba
un endpoint separado y más simple (`/api/opt/diseno`) que **adivina** el
tipo de servicio por el nombre — no había edición manual.

### 7.3 Implementación
`DisenoServicio.jsx` reescrito con un editor interactivo:
- Modelo de datos: árbol de paneles (`{id, x, y, w, h, tipo, hijos, direccion}`),
  raíz = un solo panel de vidrio del tamaño exacto de la cotización.
- Click en un panel del plano SVG lo selecciona. Con un panel seleccionado:
  botón **"+ División vertical"** o **"+ División horizontal"** + campo
  numérico en **cm exactos** (no arrastre de mouse — decisión tomada con el
  usuario, prioriza precisión de fabricación sobre lo visual). Cada panel
  resultante se marca como Vidrio o Sólido. Botón "Deshacer última división"
  (historial tipo pila).
- Perfil de aluminio configurable (input, default 4.5cm) — **no se
  inventaron tablas de descuento por catálogo de fabricante** (Cuprum,
  Miyasato, etc.); esos valores reales deben salir de los manuales técnicos
  del usuario, no fabricarse.
- Botón "Optimizar cortes": agrupa los paneles de vidrio por medida y el
  aluminio (marco perimetral + cada divisor) por largo, y llama al motor
  **ya existente** (`POST /api/optimizacion-cortes/calcular`, sin backend
  nuevo) — mismo endpoint que usa Entrega. Muestra barras/planchas
  necesarias, eficiencia global y detalle por barra/plancha con los nombres
  de campo reales que devuelve ese motor (`total_barras`, `total_planchas`,
  `eficiencia_global`, `barras[]`, `planchas[]`).
- Se verificó la geometría del árbol con un test aislado en Node (fuera del
  proyecto): se encontró y corrigió un bug real — el ancho visual del
  divisor se calculaba mal (tomaba hasta el borde del panel padre completo
  en vez de solo el hueco entre los dos hijos). Confirmado sin huecos ni
  superposiciones tras el fix.
- Se confirmó que `disenoData` (el resultado que arma este componente) no
  lo consume ningún otro componente todavía, así que el cambio de forma de
  los datos devueltos es seguro.

Archivo: `frontend/.../OBRAS/DisenoServicio.jsx` (reescrito completo). Sin
cambios de backend — reutiliza `/api/optimizacion-cortes/calcular`.

---

## 8. Checklist de despliegue pendiente

- [ ] Backend principal (`backend/`): restart del servicio (todos los
      controllers/services listados en las secciones 1-6).
- [ ] Frontend: `npm run build` + deploy (todos los `.jsx` listados).
- [ ] Correr en Supabase las 3 migraciones SQL de la sección 6, si no se
      corrieron ya durante la sesión.
- [ ] Probar de punta a punta: un pago con Yape nuevo debe guardarse como
      "por yape" (no "por tarjeta"); Cuadre de Caja no debe duplicar
      comprobantes de pedidos multi-producto.
- [ ] Probar la ruta de entrega con un cliente real (botón "Mostrar ruta de
      entrega" en Entrega/Servicio) y el seguimiento GPS en un celular real
      (requiere permiso de ubicación del navegador).
- [ ] Probar el flujo completo de Remetro: cotizar con fecha/hora + mapa →
      ver la fecha y la ruta en el panel de Obras → confirmar que el cliente
      ve el mensaje "El servicio se instalará el día..." en su panel.
- [ ] Probar el editor de Diseño 2D con un servicio real: dividir, marcar
      vidrio/sólido, optimizar, y comparar contra un cálculo manual para
      validar que los resultados del optimizador tengan sentido.
