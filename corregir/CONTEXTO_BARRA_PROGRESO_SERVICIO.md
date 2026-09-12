# Contexto: barra de progreso del servicio no se crea al pagar

## Objetivo
Cuando un cliente paga un servicio (flujo REMETRO → método de pago), la
"Seguimiento de Servicio" (`BarraProgresoServicio.jsx`, visible en
`PanelCliente.jsx`) debe mostrarse **de inmediato** en estado "Inicio" —
no recién al finalizar la instalación.

## Estado actual
Después de varias correcciones (detalladas abajo), el usuario reporta que
**la barra todavía no se crea al pagar**. Última prueba no trajo logs del
servidor útiles (solo consola del navegador con un warning de Google Maps y
un 404 de `/api/clientes/temp-access/...` que no tiene relación).

**No confirmado todavía si el usuario:**
1. Subió los archivos backend modificados al VPS y reinició el servicio.
2. Corrió `npm run build` y copió `dist/` al VPS con el cambio de `Remetro.jsx`.
3. Corrió las 3 sentencias SQL pendientes en Supabase (ver abajo).

## Arquitectura del flujo (como debería funcionar)

```
Remetro.jsx (OBRAS, staff) — usuario elige método de pago
  └─ handleGuardarConMetodo()
       1. POST /api/barra_progreso/servicio/iniciar
          → crea (o reutiliza) fila en carrito_compras con estado='inicio'
          → vincula ese carrito_id a notificacion.descripcion (JSON)
          → devuelve carrito_id
       2. POST /api/servicio/remetro/guardar   (con carrito_id incluido)
          → resuelve cliente_id vía notificacion.venta_id → venta.cliente_id
          → registrar_venta(total, metodo, cliente_id, tipo_venta_id=servicio, carrito_id)
          → inserta fila en 'venta' con esos 3 campos poblados
       3. onPagoConfirmado() → abre comprobante, marca tracking local

PanelCliente.jsx (cliente final)
  └─ recargarBarraProgresoServicio(clienteId)
       → GET /api/barra_progreso/servicio/<cliente_id>
            filtra venta WHERE cliente_id = X AND tipo_venta_id != producto
            AND carrito_id IS NOT NULL
            → si encuentra carrito_ids, lee carrito_compras.estado
            → responde { mostrar_barra: true, estado: 'inicio', progreso: 33 }
       → <BarraProgresoServicio estado mostrar progreso />
```

**El bug raíz encontrado:** ni la venta creada al guardar el presupuesto
(`presupuesto_cliente_service.py`) ni la venta creada al pagar
(`venta_service.py::registrar_venta`) llenaban `cliente_id` +
`tipo_venta_id` + `carrito_id` simultáneamente, así que el filtro de
`GET /api/barra_progreso/servicio/<cliente_id>` nunca encontraba nada hasta
que otro código (en la etapa de instalación) resolvía el carrito por
búsqueda de nombre, sin pasar por ese filtro.

## Cambios ya aplicados esta sesión (pendientes de verificar deploy)

### Backend
- **`backend/app/services/venta_service.py`**
  `registrar_venta()` ahora acepta `cliente_id`, `tipo_venta_id`,
  `carrito_id` opcionales y los incluye en el insert a `venta` si vienen.

- **`backend/app/controllers/servicio_trabajo_controller.py`**
  - Nueva constante `DEFAULT_TIPO_VENTA_ID_SERVICIO = "8bd1ccec-bca7-46f9-bbcf-810cf8d1a929"`.
  - Nueva función `_resolver_cliente_id_de_notificacion(notificacion_id)`:
    resuelve `notificacion.venta_id → venta.cliente_id`.
  - `guardar_remetro()`: ahora lee `carrito_id` del body, resuelve
    `cliente_id`, y pasa ambos + `tipo_venta_id` a `registrar_venta(...)`.
  - **Bug aparte corregido en el mismo archivo:** el guardado de REMETRO
    (ancho/alto/descripción/fecha) nunca persistía porque el código
    revisaba `resultado.error` cuando en realidad `supabase-py` lanza
    `postgrest.exceptions.APIError` (no devuelve `.error`). Reescrito con
    try/except real y fallback a mezclar los datos dentro de
    `notificacion.descripcion` (JSON) cuando las columnas `remetro_*` no
    existen (no existen — confirmado en logs).

- **`backend/app/controllers/pedidos_detalle_controller.py`**
  `actualizar_estado_notificacion_admin`: escribía `descripcion` como dict
  crudo de Python en una columna `varchar(255)` (no JSONB), corrompiendo el
  JSON guardado. Ahora siempre usa `json.dumps(meta, ensure_ascii=False)`.
  Esto causaba el bug del texto JSON crudo mostrándose en pantalla DISEÑO.

- **`backend/app/controllers/presupuestos_controller.py`**
  `obtener_servicios_de_notificacion`: ahora resuelve el cliente real vía
  `notificacion.venta_id → venta.cliente_id → cliente` y lo devuelve en
  `data.cliente` (antes usaba `notificacion.id_cliente`, columna que no
  existe → siempre null). Esto arregló el DNI/RUC faltante en el
  comprobante del servicio.

- **`backend/app/services/pago_balance_service.py`**
  Apuntaba a una tabla `pago` que no existe. La tabla real es
  `monto_empresa` y es un **libro de movimientos**
  (id_movimiento, monto, fecha, origen, referencia_id), no una fila única
  actualizable. Reescrito para insertar un movimiento por llamada en vez de
  buscar-y-actualizar.

### Frontend
- **`frontend/Reac/mi-proyecto/src/components/OBRAS/Remetro.jsx`**
  - `fechaHoy` calculado con fecha local (`getFullYear/Month/Date`) en vez
    de `new Date().toISOString()` (UTC) — evitaba que se pudiera seleccionar
    "hoy" en las tardes/noches en Perú (UTC-5).
  - 3 lugares que asignaban `fechaServicio = notificacion.fecha` (timestamp
    completo) directo al `<input type="date">` sin recortar a `yyyy-MM-dd`
    → ahora usan `normalizarFechaServicio(...)`.
  - `handleGuardar()`: se restauró `setModalMetodoPago(true)` (antes había
    un bypass "MODO PRUEBA" que saltaba directo a DISEÑO sin pago ni
    comprobante — código que dejó de usarse cuando el diseño estuvo listo
    pero nunca se revirtió).
  - `handleGuardarConMetodo()`: ahora envía `carrito_id: carritoId` en el
    POST a `/api/servicio/remetro/guardar` (antes lo capturaba pero nunca
    lo mandaba).

- **`frontend/Reac/mi-proyecto/src/components/OBRAS/Servicio.jsx`**
  - `onGuardarSuccess` de `<Remetro>` ahora también marca
    `guardarTracking({ aceptoPedido: true, ... })` (antes solo lo hacía
    `onPagoConfirmado`, causando que el tab rebotara de DISEÑO de vuelta a
    REMETRO por un `useEffect` que fuerza `REMETRO` mientras
    `!tracking.aceptoPedido`).
  - Nuevo `useEffect` que resuelve `clienteResuelto` (nombre/documento/correo
    reales) vía el mismo endpoint de `presupuestos_controller.py`, usado en
    el `clienteActual` que recibe `<ModalFacturacion>`.

- **`frontend/Reac/mi-proyecto/src/components/OBRAS/DisenoServicio.jsx`**
  Quitado el fallback a `notificacion?.descripcion` (JSON crudo) en
  `nombreDisplay` — defensa extra además del fix del backend.

### Backend-optimización (microservicio FastAPI, puerto 5003)
- **`backend-optimizacion/app/routes/optimization_routes.py`**
  Se agregó el endpoint `POST /api/opt/diseno` que antes **no existía**
  (causaba 500 en `/api/diseno-servicio/calcular`). Cálculo básico
  acordado con el usuario: marco de aluminio = perímetro repartido en
  barras de 300cm (reusa `bar_packing_service`), vidrio = 1 panel único
  interior del marco. Ya deployado y confirmado funcionando (screenshot
  del usuario mostró el cálculo correcto).

## SQL pendiente (el usuario debe correrlo en Supabase SQL Editor — no hay
forma de ejecutar DDL desde este entorno)

```sql
-- 1. 'descripcion' en notificacion se usa como blob JSON y ya se satura
--    a 255 chars con presupuesto_ids + en_proceso_* + carrito_id.
ALTER TABLE public.notificacion ALTER COLUMN descripcion TYPE text;

-- 2. Tabla usada por /api/facturacion/emitir para persistir el comprobante
--    (no existía; el insert fallaba silenciosamente, no bloqueaba el flujo).
CREATE TABLE IF NOT EXISTS public.comprobante_electronico (
    id_comprobante uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tipo varchar(20),
    serie varchar(10),
    correlativo varchar(20),
    cliente_documento varchar(20),
    xml_firmado text,
    pdf_base64 text,
    created_at timestamptz DEFAULT now()
);

-- 3. Tabla usada por el mismo endpoint para guardar ubicación (tampoco existía).
CREATE TABLE IF NOT EXISTS public.ubicacion (
    id_ubicacion uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    cliente_id uuid REFERENCES public.cliente(id_cliente),
    direccion text,
    referencia text,
    latitud numeric,
    longitud numeric,
    created_at timestamptz DEFAULT now()
);
```

**No confirmado si el usuario ya corrió esto.** Sin el `ALTER` de
`descripcion`, el link notificación↔carrito sigue fallando por
"value too long for type character varying(255)" cada vez que se intenta
guardar `carrito_id` en la descripción — puede estar bloqueando la barra
de progreso indirectamente si algo más en el flujo depende de leer ese
link (a confirmar con logs).

## Dato de contaminación de datos de prueba
La notificación usada en TODAS las pruebas de esta sesión es
`7fb61f44-1c47-4526-8098-ac8d6698cf5c`. Se ha guardado/pagado/finalizado
decenas de veces con código roto en distintos puntos, así que sus filas
relacionadas (`venta`, `presupuesto`, `carrito_compras`, la propia
`notificacion.descripcion`) pueden tener estado inconsistente heredado de
antes de los fixes. **Recomendado probar con una notificación de servicio
nueva** (presupuesto nuevo desde cero) antes de seguir debuggeando sobre
esta, para no confundir bugs de código con basura de datos vieja.

## Próximos pasos para continuar

1. Confirmar con el usuario que TODO esto está desplegado:
   - Backend: `venta_service.py`, `servicio_trabajo_controller.py`,
     `pedidos_detalle_controller.py`, `presupuestos_controller.py`,
     `pago_balance_service.py` → subidos al VPS (`/root/backend/app/...`)
     y `systemctl restart` del servicio backend (nombre de servicio no
     confirmado en esta sesión, revisar `systemctl list-units | grep -i vidrio`
     o similar).
   - Frontend: `npm run build` en `frontend/Reac/mi-proyecto` y copiar
     `dist/` a `/var/www/vidriobras/frontend/reac/miproyecto/dist`.
   - Backend-optimización: ya confirmado desplegado.
2. Correr las 3 sentencias SQL de arriba si no se hizo.
3. Probar con un presupuesto/notificación de servicio **nueva** (no la
   `7fb61f44-...`).
4. Al pagar, pedir el log del servidor en vivo (journalctl -f o similar)
   filtrando por `[SERVICIO]` — debe verse:
   - `[SERVICIO] Guardando REMETRO para notificación ...`
   - Sin errores de `remetro_alto`/`pago`/`comprobante_electronico` si el
     SQL ya se corrió.
5. Verificar directo en Supabase (tabla `venta`, la fila más reciente):
   ¿tiene `cliente_id`, `tipo_venta_id = 8bd1ccec-bca7-46f9-bbcf-810cf8d1a929`,
   y `carrito_id` poblados? Si alguno quedó null, ahí está el punto exacto
   que sigue fallando (posible causa: `_resolver_cliente_id_de_notificacion`
   no encontró `notificacion.venta_id`, o esa venta original no tiene
   `cliente_id`).
6. Probar directo el endpoint que lee el estado:
   `GET /api/barra_progreso/servicio/<cliente_id>` (con el cliente_id real)
   y ver si `mostrar_barra` da `true`.

## IDs/constantes de referencia
- `tipo_venta_id` servicio: `8bd1ccec-bca7-46f9-bbcf-810cf8d1a929`
- `tipo_venta_id` producto: `1397cefc-c5da-42bc-be75-a3ac36a2266d`
- `tipo_notificacion_id` venta_servicio: `d6ca867a-28e2-4457-9981-889bbe1259d9`
- `estado_notificacion_id` PENDIENTE: `62369650-3a4f-4f99-9968-d4d27ae6de16`
- `estado_notificacion_id` EN PROCESO: `fec7ed0b-d525-4fe8-8c1c-2f751c3ec500`
- SUPABASE_URL: `https://zoafuvjfzawhvdrwnydo.supabase.co`
- MODO_PRUEBA = True en `facturacion_service.py` y `mercado_pago_service.py`
  (no gastar comprobantes/pagos reales durante pruebas) — **mantener así**
  hasta que el usuario diga explícitamente lo contrario.
