# Resumen de Sesión — Barra de Progreso, Caja, Administración, Dashboard ETL

## Proyecto
- Workspace: `corregir`
- Fecha: 2026-08-18 / 2026-08-19
- Contexto: continuación de `CONTEXTO_BARRA_PROGRESO_SERVICIO.md` y
  `RESUMEN_DETALLADO_MIGRACION_VENTA_REGISTRO_PAGO.md`. Esta sesión terminó
  de cerrar el bug de la barra de progreso de servicio, migró su
  actualización a Supabase Realtime real, y de ahí se fue encontrando (y
  corrigiendo) una cadena de bugs derivados del cambio de esquema de base de
  datos en Caja, Administración y el microservicio ETL/Dashboard.

---

## 1. Barra de progreso de SERVICIO — cierre del bug

Continuación de `CONTEXTO_BARRA_PROGRESO_SERVICIO.md`. Causas raíz
encontradas y corregidas en esta sesión:

1. **`/api/barra_progreso/servicio/iniciar` no resolvía el cliente.**
   `Remetro.jsx` mandaba `cliente_id/nombre/correo` desde el objeto
   `notificacion`, que no trae esos campos (la notificación de servicio no
   tiene columna `cliente_id`). Sin cliente resuelto, nunca se creaba el
   `carrito_compras` y todo el resto de la cadena fallaba.
   - Fix frontend: `Servicio.jsx` pasa `clienteResuelto` (ya resuelto vía
     `notificacion.venta_id → venta.cliente_id → cliente`) a `Remetro.jsx`,
     que ahora lo prioriza en el body de `/iniciar`.
   - Fix backend (redundante a propósito): `barra_progreso_api_controller.py`
     agrega `_resolver_cliente_id_via_notificacion()` como fallback dentro
     de `iniciar_progreso_servicio()`, para que funcione aunque el frontend
     mande datos incompletos.

2. **`venta` de servicio violaba un trigger de BD.** Postgres lanzaba
   `P0001: Venta de tipo servicio debe tener presupuesto_id y no
   producto_id`. `registrar_venta()` no mandaba `presupuesto_id`.
   - Fix: `venta_service.py::registrar_venta()` acepta `presupuesto_id`.
     `servicio_trabajo_controller.py::guardar_remetro()` lo resuelve desde
     `servicios_actualizados[0].id_presupuesto` (o fallback a
     `notificacion.descripcion.presupuesto_ids[0]`) y lo pasa.

3. **Deploy desincronizado.** En un punto el VPS tenía
   `servicio_trabajo_controller.py` actualizado pero `venta_service.py`
   viejo → `registrar_venta() got an unexpected keyword argument
   'presupuesto_id'`. No es bug de código, fue de despliegue parcial.

4. **Dos servicios concurrentes del mismo cliente: finalizar uno finalizaba
   la barra del otro.** `Instalacion.jsx` guardaba el marcador
   `servicio_instalado_temp` en `localStorage` solo con `cliente_id`. En
   `PanelCliente.jsx`, mientras ese marcador estaba activo,
   `recargarBarraProgresoServicio` **reemplazaba toda la lista** de
   servicios por un único ítem falso "Instalado 100%".
   - Fix: el marcador ahora también guarda `carrito_id`
     (`Instalacion.jsx`). `recargarBarraProgresoServicio` (`PanelCliente.jsx`)
     ya no reemplaza la lista completa: solo sobreescribe (o agrega) el
     ítem del `carrito_id` específico marcado, dejando intactos los demás
     servicios en curso.

Archivos tocados: `Remetro.jsx`, `Servicio.jsx`, `Instalacion.jsx`,
`PanelCliente.jsx`, `barra_progreso_api_controller.py`, `venta_service.py`,
`servicio_trabajo_controller.py`.

---

## 2. Tiempo real: de SSE simulado a Supabase Realtime nativo

- Se detectó que el "tiempo real" de la barra de progreso corría sobre un
  bridge propio (`realtime_bridge_controller.py`, endpoint
  `/api/realtime/notificaciones`) que en realidad hace **polling del
  backend a Supabase cada ~0.9–5.9s por conexión abierta**, no un canal
  realtime verdadero. Además su filtro (`record.id_cliente`) nunca hacía
  match porque `notificacion` no tiene esa columna → nunca disparaba para
  el panel del cliente.
- Se implementó Supabase Realtime nativo en `PanelCliente.jsx` usando el
  cliente ya existente (`src/lib/supabaseClient.js`, no se usaba en ningún
  lado):
  - Canal `barra_progreso_${clienteId}` suscrito a:
    - `venta` (`postgres_changes`, filtrado por `cliente_id=eq.<id>`,
      columna real).
    - `carrito_compras` `UPDATE` y `DELETE` (esta tabla no tiene
      `cliente_id`, se filtra en el cliente contra los `carrito_id` ya
      cargados vía `progresoPedidoListaRef` / `progresoServicioListaRef`).
  - Se eliminó el polling de 15s que existía como refresco de respaldo
    (ya no hace falta, y sobrecargaba el servidor).
- **Requisitos de infraestructura verificados/aplicados:**
  - `ALTER PUBLICATION supabase_realtime ADD TABLE public.venta;` y
    `...carrito_compras;` (ya estaban agregadas).
  - RLS confirmado **desactivado** en ambas tablas (`relrowsecurity = false`),
    así que el rol `anon` puede recibir los eventos sin políticas extra.
  - **Bug crítico encontrado:** `VITE_SUPABASE_ANON_KEY` en
    `frontend/Reac/mi-proyecto/.env` era una key **inválida/placeholder**
    (firma con patrón secuencial obvio, no una firma HMAC real) → el
    WebSocket a Supabase Realtime fallaba el handshake silenciosamente.
    Corregida con la key real copiada del dashboard de Supabase
    (Settings → API → legacy anon/public key).

---

## 3. Caja — doble conteo y fuente de verdad

Revisión pedida por el usuario de `Cuadre de Caja` / `Cantidad en Caja`.
Bugs encontrados:

1. **Doble conteo en pagos de servicio.** `Remetro.jsx` llamaba a
   `/api/caja/sumar` **después** de que `/api/servicio/remetro/guardar` ya
   sumaba el mismo monto a `caja.subtotal` dentro de
   `venta_service.py::registrar_venta()`. Cada pago de servicio se contaba
   dos veces.
2. **Ventas de producto nunca tocaban `caja.subtotal` hasta emitir
   comprobante** (vía `actualizar_subtotal_caja_por_registro_pago`, que
   **recalcula** el subtotal desde `registro_pago`, no suma). Esto podía
   pisar sumas incrementales previas de ventas sin comprobante aún.

**Fix aplicado (usuario decidió explícitamente: "no agregues venta sin
comprobante"):** `registrar_venta()` ya NO suma directo a `caja.subtotal`.
La única fuente de verdad quedó siendo `actualizar_subtotal_caja_por_registro_pago()`,
que recalcula desde `registro_pago` al emitir boleta/factura — igual que ya
funcionaba para productos. Se quitó también la llamada duplicada
`/api/caja/sumar` de `Remetro.jsx` (el endpoint queda en el backend sin
callers, no se borró).

**Nota conceptual aclarada:** "Total General" (ingreso bruto por método de
pago) y "Cantidad en Caja" (saldo neto = ingreso − retiros) son dos
métricas distintas y es normal que difieran una vez que hay un retiro. No
es un bug, es contabilidad esperada.

Archivos: `venta_service.py`, `Remetro.jsx`.

---

## 4. `monto_empresa` (ledger de saldo de empresa)

Tabla real (confirmada por el usuario):
```sql
create table public.monto_empresa (
  id_movimiento uuid primary key default gen_random_uuid(),
  monto numeric(12,2) not null,
  fecha date not null,
  origen character varying null,
  referencia_id uuid null,
  created_at timestamptz not null default now()
);
```

Hallazgos:
1. **Gap estructural:** solo las ventas de tipo SERVICIO sumaban a
   `monto_empresa` (vía `registrar_venta()`). Las ventas de PRODUCTO nunca
   pasan por esa función (insertan `venta` directo), así que nunca suman al
   ledger — pero gastos/retiros/pagos de personal sí restan siempre. Con el
   tiempo el saldo queda desbalanceado. **No se corrigió en esta sesión**
   (quedó identificado, no solicitado explícitamente arreglar el gap en sí).
2. **`origen`/`referencia_id` nunca se poblaban** en ninguno de los 4
   sitios que escriben en la tabla — imposible auditar de dónde salía cada
   movimiento. Se corrigió:
   - `venta_service.py` → `origen="venta_servicio"`, `referencia_id=id_venta`.
   - `personal_service.py::create_pago` → `origen="pago_personal"`,
     `referencia_id=personal_id`.
   - `gastos_diarios_controller.py::add_gasto` → `origen="gasto"`,
     `referencia_id=id_gasto`.
   - `gastos_diarios_controller.py::registrar_retiro` → `origen="retiro"`,
     `referencia_id=id_gasto`.
3. **"Imprimir Arqueo" confirmado que NO escribe nada** (es reporte
   client-side puro, `CuadreCaja.jsx::handleImprimir`, sin `fetch`). Pago a
   personal y gastos confirmados restando correctamente
   (`restar_monto_empresa`).
4. Se vio un saldo de `monto_empresa_real` absurdamente alto
   (S/ 90,619,369.80) — probablemente contaminación de las decenas de
   pruebas de pago hechas esta sesión (el ledger es append-only, nunca se
   limpia solo). Pendiente: el usuario iba a correr consultas de auditoría
   para decidir si limpia filas de prueba.

---

## 5. Navbar transparente

`Navbar.jsx` tenía `style={{ background: 'transparent' }}` hardcodeado.
Funcionaba bien en `/obras` (fondo con color detrás) pero se volvía
invisible en `/user` (fondo claro). Decisión del usuario: dejarlo sólido
siempre. Cambiado a `style={{ background: COLORS.primary }}` (`#941918`).

---

## 6. Administración — columnas/tablas obsoletas por el cambio de esquema

Revisión general de `Administracion.jsx` y sus 6 sub-tabs pedida por el
usuario ("como cambiamos la base de datos habrá campos que no estaremos
usando").

1. **`cuadre_service.py` (tab Cuadre) consultaba una tabla `pago` que ya no
   existe** (reemplazada por `monto_empresa`, que es un ledger de
   movimientos, no una fila única). El campo "Monto real de empresa" del
   resumen mensual siempre daba 0 silenciosamente.
   - Fix: `get_pagos_by_month()` y el cálculo de `monto_empresa_real` en
     `get_resumen_mes()` ahora consultan `monto_empresa` y suman todos los
     movimientos (no toman "la última fila", porque no existe tal cosa en
     un ledger).
2. **`/api/tipo_cliente` roto** — tabla `tipo_cliente` no existe;
   `cliente.tipo_cliente_id` en realidad referencia `tipo_documento`. No lo
   llamaba nadie del frontend, pero se corrigió (`tipo_cliente_api_controller.py`).
3. **`GET /api/personal/<id>` sin ruta registrada** — a
   `get_personal_detail()` en `personal_admin_controller.py` le faltaba el
   decorador `@route`. Nada del frontend lo llamaba (usa `/bonos` y
   `DELETE`), corregido igual.
4. **Código muerto identificado, dejado intacto a pedido del usuario:**
   `entrega_pedido_service.py` + `entrega_pedido_controller.py`,
   `obras_service.py` + `gestion_obras_controller.py`,
   `servicio_trabajo_service.py`. Son scaffolds con `TODO`s que nunca se
   conectaron a nada real (la funcionalidad real vive en otros archivos ya
   revisados esta sesión) — referencian tablas viejas (`carrito`,
   `producto` singular, `notificaciones` plural, `servicios_trabajo`) pero
   son inalcanzables, no rompen nada en producción.

### 6.1 Gastos.jsx — 3 bugs adicionales
1. `v.total` en vez de `v.monto` (2 ocurrencias: tabla y generación de PDF)
   → la columna "Total" de ventas siempre mostraba S/ 0.00.
2. `get_ventas_by_date()` en `gastos_service.py` **ignoraba el parámetro
   `fecha`** por completo (traía TODAS las ventas históricas) → "Total
   Ingresos" mostraba el acumulado de siempre (S/ 501,050.04) en vez del
   día/mes seleccionado. Se agregó `.eq("fecha_venta", fecha)`.
3. El date picker no tenía `max`, permitía seleccionar fechas futuras. Se
   agregó `max={getFechaLocalISO()}`.

---

## 7. Microservicio `backend-etl-dashboard` — desalineado con el esquema real

El usuario reportó 500 en `POST /api/etl/dashboard/generate` y "No hay
datos de pagos" en Clustering. Causa raíz: **todo el microservicio estaba
construido asumiendo que `registro_pago` tiene `cliente_id`, `monto`,
`metodo_pago`, `fecha`** — la tabla real solo tiene
`id_registro, fecha, total, documento, caja_id` (sin cliente). Los datos de
venta con cliente/monto/método viven en `venta`.

Cambios:
- **`app/config.py`** (`AVAILABLE_TABLES`): `registro_pago` reemplazado por
  `venta` (`id_venta, cliente_id, monto, fecha_venta, metodo`);
  `productos.stock`→`cantidad`; `cliente.dni/telefono`→`documento/numero`;
  `gastos.descripcion/categoria`→`tipo` (única real);
  `servicio.precio/estado` eliminados (no existen);
  `carrito_compras.cliente_id/fecha` eliminados (esas columnas ya no
  existen en esa tabla); `personal.cargo/salario` eliminados (el área
  viene de `tipo_personal_id`, no hay columna de sueldo). Templates
  actualizados para usar `venta`.
- **`app/routes/dashboard_routes.py`**: los 4 generadores
  (`resumen_general`, `inventario`, `ventas_finanzas`, `clientes`) ahora
  usan `venta`/`fecha_venta`/`metodo`/`cantidad`; "gastos por categoría"
  agrupa por `tipo`; "pedidos por cliente" se recalcula desde
  `venta.cliente_id` (antes usaba `carrito_compras.cliente_id`, columna
  que ya no existe).
- **`app/routes/mining_routes.py`**: los 5 endpoints (RFM, forecast,
  clustering, correlaciones, anomalías) migrados de `registro_pago` a
  `venta`. "Correlaciones" ya no depende de una fecha inexistente en
  `carrito_compras` (cuenta ventas por mes en su lugar).
- **`app/services/excel_styles.py`**: labels agregados para las columnas
  nuevas (`fecha_venta`, `metodo`, `documento`, `numero`, `tipo`).

### 7.1 Simplificación de "Minería de Datos"
El usuario pidió lenguaje menos técnico para un administrador no técnico:
- Tarjetas del frontend (`DashboardETL.jsx`): se quitó jerga ("Regresión
  lineal", "K-Means", "Z-score > 2σ") de las descripciones visibles.
- Columnas de detalle en RFM: `recency/frequency/monetary/score` →
  `dias_sin_comprar/compras/total_gastado/puntaje`.
- Columna `zscore` en Anomalías → `desviacion`.
- Títulos: "Segmentación RFM de Clientes" → "Clientes por Valor de
  Compra"; "Clustering de Clientes" → "Grupos de Clientes".

---

## 8. Producción: pagos y comprobantes electrónicos

A pedido explícito del usuario (confirmado tras advertencia), se cambió:
- `backend/app/services/mercado_pago_service.py`: `MODO_PRUEBA = False`.
- `backend/app/services/facturacion_service.py`: `MODO_PRUEBA = False`.

**Pendiente de verificar por el usuario antes/al desplegar:** que
`MERCADO_PAGO_ACCESS_TOKEN` y `APISPERU_TOKEN` en el `.env` del VPS sean
credenciales de **producción** (no las de sandbox/test). Si siguen siendo
de prueba, los cobros/comprobantes fallarán o seguirán en modo sandbox
aunque `MODO_PRUEBA=False`.

---

## 9. Entregas de productos — la barra se quedaba en "En proceso" para siempre

Reporte del usuario: se completó una entrega en OBRAS ("Realizar" →
finalizar), la notificación se borró correctamente, pero la barra de
"Seguimiento de Pedido" del cliente se quedó pegada en "En proceso".

**Causa raíz:** en `entrega_finalizacion_service.py::finalizar_entrega_completa()`,
el paso que marca `carrito_compras.estado = 'entregado'` estaba envuelto en
un `try/except` que solo logueaba el error y seguía. Si esa actualización
fallaba (o no encontraba la fila — p. ej. `carrito_id` mal resuelto en un
escenario con varias entregas concurrentes del mismo cliente), la función
igual borraba la notificación y respondía `success: true`. El trabajador
veía "Entrega completada" pero el carrito nunca cambiaba de estado, y sin
la notificación ya no había forma de reintentar ni detectar el fallo.

**Fix (diseño final acordado con el usuario, dos iteraciones):**
1. Marcar `carrito_compras.estado = 'entregado'` — si falla o no afecta
   ninguna fila, la función corta ahí (`success: false`) y **no** borra la
   notificación, para poder reintentar.
2. Borrar la notificación (panel de OBRAS).
3. Programar en un **hilo del backend** (`threading.Thread`, patrón ya
   usado en `servicio_finalizacion_service.py` para el estado "Instalado")
   la eliminación del carrito 60 segundos después: desvincula
   `venta.carrito_id` (por la FK) y borra la fila de `carrito_compras`. Así
   el cliente ve "Entregado 100%" brevemente y luego la barra desaparece,
   **sin depender de que el navegador del cliente siga abierto** (el timer
   de 60s que ya existía en `PanelCliente.jsx` para esto queda como
   respaldo, no como único mecanismo).
4. Se agregó el evento `DELETE` a la suscripción de Supabase Realtime en
   `PanelCliente.jsx` (antes solo escuchaba `UPDATE` en `carrito_compras`),
   para que el borrado del carrito refresque la barra al instante.

Archivos: `entrega_finalizacion_service.py`, `PanelCliente.jsx`.

**Pendiente:** limpiar en Supabase los carritos del cliente de prueba
(`prueba.entrega@vidriobras.com`, id `6fd47bf1-5369-49c5-8d1e-2bc69f97d8d6`)
que quedaron huérfanos en "en proceso" antes de este fix. Script entregado
al usuario (CTE con `UPDATE venta SET carrito_id = NULL ... RETURNING` +
`DELETE FROM carrito_compras`).

---

## 10. Checklist de despliegue pendiente

- [ ] Backend principal (`backend/`): restart del servicio
      (`venta_service.py`, `servicio_trabajo_controller.py`,
      `barra_progreso_api_controller.py`, `entrega_finalizacion_service.py`,
      `gastos_service.py`, `gastos_diarios_controller.py`,
      `personal_service.py`, `cuadre_service.py`,
      `tipo_cliente_api_controller.py`, `personal_admin_controller.py`,
      `mercado_pago_service.py`, `facturacion_service.py`).
- [ ] Microservicio `backend-etl-dashboard`: restart (proceso separado).
- [ ] Frontend: `npm run build` + deploy (`Remetro.jsx`, `Servicio.jsx`,
      `Instalacion.jsx`, `PanelCliente.jsx`, `Navbar.jsx`, `Gastos.jsx`,
      `DashboardETL.jsx`, `.env` con la anon key real de Supabase).
- [ ] Verificar `MERCADO_PAGO_ACCESS_TOKEN` y `APISPERU_TOKEN` de
      producción en el `.env` del VPS antes de que lleguen pagos reales.
- [ ] Correr en Supabase el script de limpieza de carritos huérfanos del
      cliente de prueba (sección 9).
- [ ] Decidir si se limpian las filas de prueba acumuladas en
      `monto_empresa` (sección 4, punto 4).
