# Barra de progreso por compra (pedidos) — cambios y flujo

## Problema detectado
Todas las compras de todos los clientes reutilizaban un único `carrito_compras`
fijo (`DEFAULT_CARRITO_ID = "bf95672d-cf61-460c-b826-1ee86e513141"`). Cada
compra nueva solo reescribía el `estado` de esa misma fila, por lo que el
cliente nunca podía tener más de una barra de "pedido" visible aunque tuviera
varias compras activas.

El lado de lectura (`GET /api/barra_progreso/<cliente_id>`) ya soportaba
múltiples barras (agrupa por `carrito_id` distinto asociado al cliente vía
`venta`), y el frontend (`PanelCliente.jsx`) ya renderiza una barra por cada
item de la lista. El problema era 100% de escritura: nunca se generaban
carritos distintos.

## Cambios aplicados
1. `backend/app/services/compra_service.py` → `guardar_flujo_compra()`,
   rama "cliente con cuenta": ahora hace `INSERT` de un `carrito_compras`
   nuevo (sin id fijo) en cada compra, igual que ya hacía la rama de cuenta
   temporal (invitado).
2. `backend/app/controllers/pagos_mercado_pago_controller.py` → función de
   confirmación de compra (`/api/pagos/confirmar_compra`, alrededor de la
   línea 930): se quitó la reutilización de `DEFAULT_CARRITO_ID`; ahora
   inserta un `carrito_compras` nuevo por cada compra confirmada y usa ese
   `id_carrito` para las líneas de `venta` (planchas y cortes).
3. Se eliminó el uso de `DEFAULT_CARRITO_ID` en `compra_service.py` (constante
   quedó sin uso ahí). En `pagos_mercado_pago_controller.py` la constante se
   dejó declarada aunque ya no se usa en este flujo (a pedido explícito, no
   se borró).

## Pendiente / no tocado en este cambio — barra de SERVICIO

Mismo problema que el de pedidos (un solo `carrito_compras` reciclado en vez
de uno por solicitud/servicio), pero acá hay **dos mecanismos distintos** que
alimentan la barra de servicio y los dos habría que corregir:

### A) Flujo "real" de seguimiento de servicio (Remetro/Servicio)
- `frontend/.../OBRAS/Remetro.jsx:225` → `POST /api/barra_progreso/servicio/iniciar`
- `frontend/.../OBRAS/Servicio.jsx:297` → `POST /api/barra_progreso/servicio/estado`
- Ambos endpoints están en `barra_progreso_api_controller.py`:
  - `iniciar_progreso_servicio` (líneas 118-180): busca un `carrito_compras`
    existente con `cliente_id = X AND nombre = 'servicio'`. Si existe, lo
    **reutiliza** (`UPDATE estado='inicio'`, línea 149-152); si no existe, recién
    ahí crea uno nuevo (línea 162-166).
  - `actualizar_estado_servicio` (líneas 183-233): actualiza el `carrito_compras`
    que esté en estado `'inicio'` para ese cliente con `nombre ilike '%servicio%'`.
  - **Consecuencia:** un mismo cliente solo puede tener UN servicio en
    seguimiento a la vez — si pide un segundo servicio mientras el primero
    sigue activo, se reutiliza la misma fila y se pierde/mezcla el
    seguimiento del primero.
  - **Fix esperado (mismo patrón que pedidos):** en `iniciar_progreso_servicio`,
    dejar de buscar/reutilizar por `cliente_id + nombre='servicio'` y en su
    lugar insertar siempre un `carrito_compras` nuevo (`estado='inicio',
    nombre='servicio'`) por cada servicio solicitado. `actualizar_estado_servicio`
    tendría que recibir el `carrito_id` puntual a actualizar (no "el que esté
    en inicio para ese cliente") para no tocar el carrito equivocado cuando
    haya varios servicios simultáneos.

### B) Flujo de presupuestos (cotizaciones)
- `backend/app/controllers/presupuesto_cliente_controller.py` →
  `backend/app/services/presupuesto_cliente_service.py:guardar_multiples_presupuestos`
  (línea ~131-173).
- Línea 163: cada presupuesto guardado inserta una `venta` "ficticia"
  (`tipo_venta_id = DEFAULT_TIPO_VENTA_ID_SERVICIO`) con
  `carrito_id: DEFAULT_CARRITO_ID` **fijo para todos los clientes**, sin
  siquiera crear/tocar la fila `carrito_compras` correspondiente (asume que
  ya existe por el flujo de pedidos, algo que ya no es cierto tras el cambio
  de este documento).
  - **Consecuencia:** todas las cotizaciones de todos los clientes quedan
    asociadas al mismo `carrito_id` fijo — si ese `carrito_compras` no existe
    o su estado no es uno de los "activos" para servicio, ninguna cotización
    mostrará barra; si existe, la barra de servicio de un cliente podría
    mezclarse con la de otro.
  - **Fix esperado:** antes de insertar la `venta` del presupuesto, crear (o
    reutilizar el `carrito_id` recién creado en el mismo lote si son varios
    presupuestos de una sola cotización) un `carrito_compras` nuevo con
    `estado='inicio', nombre='servicio'` para ese cliente, igual que en A),
    y usar ese `id_carrito` en vez de `DEFAULT_CARRITO_ID`.

### Lectura (no requiere cambios)
`GET /api/barra_progreso/servicio/<cliente_id>` (`barra_progreso_api_controller.py:319-396`)
ya arma `items[]` agrupando por `carrito_id` distinto (vía `venta.cliente_id`
+ `tipo_venta_id != producto`), igual que el endpoint de pedidos. Una vez que
A) y B) dejen de reciclar un carrito fijo/único, este endpoint debería
empezar a devolver una barra por cada servicio/presupuesto activo sin tocar
nada acá. Tampoco requiere cambios el frontend (`PanelCliente.jsx:1518-1532`
ya mapea `progresoServicioLista` a N barras).

## Flujo completo de una barra de "pedido" (post-cambio)

```
Cliente confirma compra (checkout normal o Mercado Pago)
        │
        ▼
INSERT carrito_compras (estado = 'inicio')  ← una fila NUEVA por compra
        │
        ├─ id_carrito nuevo
        ▼
INSERT venta (una fila por línea de producto/corte)
   - cliente_id   = cliente que compra
   - carrito_id   = id_carrito recién creado
   - tipo_venta_id = DEFAULT_TIPO_VENTA_ID_PRODUCTO (constante fija)
        │
        ▼
GET /api/barra_progreso/<cliente_id>   (barra_progreso_api_controller.py:428)
   1. SELECT venta WHERE cliente_id = X
   2. Filtra filas con tipo_venta_id == DEFAULT_TIPO_VENTA_ID_PRODUCTO
   3. Deduplica carrito_id -> lista de carritos "de pedido" del cliente
   4. SELECT carrito_compras WHERE id_carrito IN (...)
   5. Filtra estado in ['inicio','en proceso','listo','entregado']
   6. Devuelve items[]: [{carrito_id, estado, progreso, mostrar_barra}, ...]
        │
        ▼
Frontend PanelCliente.jsx (línea ~1502)
   progresoPedidoLista.map(item => <BarraProgreso .../>)
   → una barra por cada carrito_id activo del cliente
```

Reglas de mapeo de estado → progreso (`_map_estado_pedido`,
`barra_progreso_api_controller.py:20-28`):
- `inicio` → "Inicio", 33%
- `en proceso` → "En proceso", 66%
- `listo` / `entregado` → "Entregado", 100%

## Verificación de la asociación venta ↔ carrito_compras
- `venta.carrito_id` referencia `carrito_compras.id_carrito` (FK declarada en
  el esquema).
- Cada línea de `venta` insertada en el flujo de compra ahora usa el
  `id_carrito` recién creado en ese mismo request (no uno reciclado), tanto
  para productos "plancha" como para "cortes" (mercado pago) y para
  productos agrupados (`compra_service.py` / flujo directo).
- El único punto de verdad del **estado** de la barra sigue siendo
  `carrito_compras.estado`; `venta` solo sirve para saber qué carritos
  pertenecen a qué cliente (`cliente_id`) y de qué tipo son
  (`tipo_venta_id`: producto vs. servicio).
- No se detectaron inconsistencias en esta asociación para el flujo de
  pedidos después del cambio: 1 compra → 1 carrito_compras → N líneas de
  venta con el mismo carrito_id → 1 barra en el panel del cliente.

## Auto-eliminación de pedidos entregados
`PanelCliente.jsx` (línea ~104, `eliminarPedidoEntregado`) borra el carrito
60s después de que su barra llega a "Entregado"
(`PEDIDO_DELETE_DELIVERED_MS`). Esto sigue funcionando igual con múltiples
carritos: cada uno se borra de forma independiente cuando su propio estado
llega a "entregado", sin afectar a las demás barras del cliente.
