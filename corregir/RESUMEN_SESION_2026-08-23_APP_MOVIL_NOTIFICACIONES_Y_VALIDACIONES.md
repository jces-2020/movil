# Resumen de Sesión — App móvil (Flutter): validaciones de productos, notificaciones de servicios/entregas y rediseño de Servicios

## Proyecto
- Workspace: `corregir`
- Carpetas afectadas: `backend/` (Flask) y `flutter_application_1/` (app móvil,
  probada en esta sesión como build web de Flutter en Chrome —
  `localhost:XXXXX/#/...`).
- Fecha: 2026-08-23
- Contexto: la sesión arrancó revisando por qué el módulo de productos del
  móvil (crear/editar/eliminar) fallaba de varias formas, y terminó
  abarcando también el sistema de notificaciones de servicios/entregas
  (que no existía conectado de punta a punta) y un rediseño visual de la
  pantalla de Servicios.
- Convención de commits de este repo: `backend/` y `flutter_application_1/`
  **sí** tienen su propio git (a diferencia de `api-ia/`), pero los cambios
  de esta sesión **no se subieron al repo remoto ni al servidor** — quedan
  solo en el working tree local. Ver checklist de despliegue al final.

---

## 1. Módulo de productos (móvil) — bugs de guardado

### 1.1 Notificación vacía al abrir la app
El listener de Pusher en `productos_screen.dart` mostraba un diálogo
"NOTIFICACIÓN / Nueva notificación" apenas se conectaba, sin que hubiera
pasado nada real. Causa: el filtro `esProducto` incluía
`nombreCanal.contains('producto')`, y el canal se llama
`productos-channel` — o sea, *cualquier* evento del canal (incluyendo
eventos internos de Pusher como `pusher:pong`/`subscription_succeeded`)
pasaba el filtro. Se cambió a validar contra una lista cerrada de tipos
reales (`producto_creado`, `producto_actualizado`, `producto_eliminado`,
`stock_bajo`).

### 1.2 "Se guardó el mismo producto varias veces" (condición de carrera)
`_agregarProducto()` en `agregar_producto_page.dart` solo revisaba
`_cargando` en el `onPressed` del botón, evaluado en el último `build()`.
Con toques rápidos repetidos, el botón podía disparar la función varias
veces antes de que la UI se repintara deshabilitada. Se agregó un guard
`if (_cargando) return;` al inicio de la función (Dart es de un solo hilo:
como no hay `await` antes de esa línea, el guard cierra la ventana de
carrera por completo).

### 1.3 "El código ya existía" pero el usuario sentía que nunca se guardó
Causa raíz real: un valor fuera de rango en un campo técnico (`numeric
field overflow` de Postgres) hacía que el producto base **ya insertado**
en `productos` quedara huérfano (sin `detalle_producto`) porque el error
ocurría *después* del insert y la función retornaba sin hacer rollback.
Ese código quedaba "usado" por un producto roto que el usuario no veía.
Arreglado con dos cambios en `productos_flutter_controller.py`:
- Validación de máximos **antes** de insertar (ver sección 2).
- Si falla el guardado de `detalle_producto` de todos modos, se revierte
  (`DELETE`) el producto recién creado, tanto en `/registrar` como en
  `/registrar-por-pasos`.

### 1.4 Eliminar producto fallaba (FK violation)
`detalle_producto` referencia a `productos` por llave foránea sin
`ON DELETE CASCADE`. El `DELETE` de `productos` se intentaba antes de
borrar la fila de `detalle_producto`, y Postgres lo rechazaba
(`23503`). Corregido en **dos** lugares que tenían el mismo bug:
`productos_flutter_controller.py` (`eliminar_producto`, usado por el
móvil) y `productos_controller.py` (`eliminar_producto`, usado por la
web — tenía el mismo problema, aunque nadie lo había reportado ahí).

### 1.5 Imagen obligatoria
El móvil dejaba crear productos sin foto. Se agregó validación en cliente
(antes de armar el request) y en servidor (`registrar_producto`: si no
hay `file` ni `IMG_P`, 400 "La imagen del producto es obligatoria").

---

## 2. Validaciones de campos (móvil + backend, en espejo)

Se añadieron validaciones consistentes en ambos lados (formateo mientras
se escribe en Flutter vía `TextInputFormatter`, y re-validación real en
`productos_flutter_controller.py` porque el cliente no es de fiar):

- **Nombre**: obligatorio, no solo espacios (se recorta con `.trim()`).
  Se le quitó un límite de 150 caracteres que se había puesto de más y el
  usuario pidió sacar.
- **Código**: obligatorio al crear, patrón `[A-Za-z0-9._-]+`, máx. 50.
  Antes **no se podía editar** desde el móvil (faltaba en la lista de
  campos permitidos de `actualizar_producto`) — corregido.
- **Cantidad**: entero ≥ 1 al crear, ≥ 0 al editar.
- **Precio**: > 0.
- **Grosor**: se cambió de texto libre a **numérico en milímetros**
  (admite 0 en adelante, sin guiones).
- **Campos técnicos** (`detalle_producto`: espesor, tolerancia, rebaje,
  canal ancho, plancha ancho/alto, largo de barra): validador común
  `_validar_numero_medida` —
  - Admite 0, pero rechaza formatos con ceros redundantes tipo
    `"000000"` (regex `^(0|[1-9]\d*)(\.\d+)?$`).
  - Ancho/alto de plancha (vidrio) y largo de barra (aluminio): máximo
    **500 cm (5 metros)**.
  - El resto de campos: máximo **9999.99** (columnas `numeric(6,2)` en
    la BD — este es el límite que causaba el bug de la sección 1.3).
- **Campo "Cara visible"**: se quitó del formulario de Aluminio en el
  móvil (pedido explícito) — sigue existiendo en el backend/web, solo se
  dejó de pedir/mostrar desde la app.

---

## 3. Especificaciones técnicas (`detalle_producto`) en el móvil

El sitio web ya tenía formulario de specs por categoría (vidrio: plancha
ancho/alto, espesor, tolerancia; aluminio: rebaje, largo de barra,
tolerancia, serie, forma); el móvil no tenía nada de esto. Se agregó:

- Sección de specs en `agregar_producto_page.dart`, condicional según la
  categoría elegida (`_esVidrio` / `_esAluminio`, detectado por el nombre
  de la categoría, igual que hace la web).
- Nuevo endpoint `GET /api/flutter/productos/<id>/detalle` en
  `productos_flutter_controller.py` para precargar specs al editar.
- `registrar_producto` / `actualizar_producto` ahora extraen y guardan
  estos campos en `detalle_producto` (antes solo tocaban `productos`).
- `producto_detalle_page.dart` (pantalla de detalle) muestra estas specs
  en una sección "Especificaciones técnicas" — se sacó el campo "Medidas"
  porque nunca se llena desde ningún formulario (era ruido, siempre
  vacío).

### 3.1 Ubicación en almacén (fila/columna)
El formulario móvil nunca tuvo campos de Fila/Columna, así que
`almacen_id` quedaba siempre `NULL` para productos creados desde el
celular (aunque la web sí lo llenaba). Se agregaron esos campos al
formulario y se conectaron al request; además `actualizar_producto` (que
tampoco soportaba fila/columna, solo `registrar_producto` lo hacía) ahora
también actualiza la ubicación al editar.

---

## 4. Reportes (móvil)

- **"Sin nombre" en cada reporte**: el nombre/código del producto solo
  vive anidado dentro de `datos_nuevos`/`datos_anteriores` (JSON), nunca
  como columna plana — el móvil esperaba un campo plano. Se corrigió
  `obtener_reportes()` en `reportes_productos_service.py` para que
  agregue `producto_nombre`/`producto_codigo` como campos planos.
- **Los contadores no cuadraban** (creaste 3, sale 1; eliminaste 5, sale
  0): el panel web (`productos_controller.py`) **nunca registraba**
  reportes — solo el endpoint del móvil lo hacía. Si se mezclaban pruebas
  entre web y móvil, la mayoría de las acciones no quedaban registradas.
  Se conectó el registro de reportes (crear/editar/eliminar) también en
  `productos_controller.py`, para que ambas plataformas queden
  registradas de forma consistente de ahora en adelante (lo ya perdido no
  se puede reconstruir).

---

## 5. Sistema de notificaciones de servicios/entregas (push + tiempo real)

Este fue el bloque más grande de la sesión. Punto de partida: el usuario
pidió "que llegue una notificación al celular cuando se crea un servicio
o entrega, que lleve a Operaciones, mostrado en tiempo real". Al
investigar se encontró que **ya existía la mitad de la infraestructura
pero desconectada**:

- `notificar_nuevo_servicio()` (Pusher, canal `my-channel`) existía y el
  móvil (`servicios_screen.dart`) ya la escuchaba — pero nada la llamaba.
- El endpoint `GET/POST /api/notificaciones` que el móvil ya intentaba
  usar (`notificacion_service.dart`, `notificacion_bell_widget.dart`)
  **no existía en el backend** (404 silencioso).
- `crear_notificacion_entrega()` existía pero tampoco la llamaba nadie.

### 5.1 Backend
- **Nuevo** `app/controllers/notificacion_controller.py`: expone
  `/api/notificaciones` (GET lista, GET por id, POST, PATCH estado),
  delgado sobre la lógica ya existente en `notificacion_service.py`.
  Se registra solo (el proyecto usa auto-registro de blueprints por
  carpeta).
- `onesignal_service.py`: nueva función `enviar_notificacion_operacion()`
  (push con `data.tipo = 'operacion'`, para que el móvil sepa navegar a
  Operaciones al tocarla).
- `notificacion_service.py`: nuevo helper `notificar_operacion_creada()`
  que dispara Pusher **y** OneSignal juntos, *best-effort* (nunca rompe
  el flujo de compra si falla).
- Se conectó ese helper en los **4 puntos reales** donde se crea una
  notificación de servicio/entrega: `compra_service.py` (×2, cliente
  existente y cliente temporal), `pagos_mercado_pago_controller.py`
  (confirmación de pago), `presupuesto_cliente_service.py` (cotización de
  servicio).

### 5.2 Móvil
- `onesignal_service.dart`: agregado `OneSignal.Notifications
  .addClickListener` — si `data.tipo == 'operacion'`, navega a
  `/servicios` vía el `GoRouter` global (`appRouter.go(...)`).
- **Importante — limitación real, no bug**: `main.dart` tiene
  `if (!kIsWeb) { await OneSignalService().initialize(); }` — OneSignal
  **no se inicializa en la build web**. Toda esta sesión se probó en
  Chrome, donde el push nunca puede sonar. Para probar el push real hace
  falta compilar/correr la app en un dispositivo o emulador Android/iOS.
  El diálogo en tiempo real (Pusher) sí funciona en Chrome porque no
  depende de OneSignal.

### 5.3 Bug de autenticación bloqueando la ubicación de entrega
Al mostrar "lugar a entregar" en cada tarjeta, todas las consultas a
`/api/ubicacion/ruta/...` devolvían 401 "Token inválido". Causa: había
**dos implementaciones de `verify_jwt`** en el backend.
`tipo_personal_controller.verify_jwt` tiene un branch de compatibilidad
para el token "legacy" que usa esta app (`token_almacen_...`, no es un
JWT real de 3 partes). `pedidos_detalle_controller.py` tenía su **propia
copia** de `verify_jwt`, sin ese branch — al hacer `token.split('.')`
sobre un token legacy (sin puntos), fallaba al toque. Se corrigió
`pedidos_detalle_controller.py` para que reutilice el `verify_jwt`
correcto (se borró la copia duplicada y sus helpers `_b64url`/`_dbg`).
Esto también arregla, de paso, cualquier otro endpoint de ese archivo
que dependía de `_require_personal` (admin de notificaciones, pedidos,
etc. — no se tocó su lógica, solo la autenticación).

Se confirmó además cómo guarda la ubicación el sitio (tabla `ubicacion`,
columnas `cliente_id`/`carrito_id`/`presupuesto_id`/`direccion`/
`latitud`/`longitud`): se llena en `facturacion_controller.py` cuando el
cliente elige su ubicación en el checkout, y `ubicacion_controller.py`
ya buscaba primero por `carrito_id` exacto y caía a la última ubicación
del `cliente_id` si no encontraba — ese diseño ya estaba bien, solo
estaba bloqueado por el bug de JWT.

---

## 6. Rediseño de la pantalla de Servicios (móvil)

- Las tarjetas "MUY URGENTE / Corte de Vidrio Templado / Cliente: María"
  eran **datos de prueba hardcodeados** (`tareasCliente`, un mapa fijo en
  el archivo), sin ninguna relación con la base de datos. Se reemplazaron
  por las notificaciones reales (`_notificaciones`), agrupadas por tipo
  real (`ENTREGAS` / `SERVICIOS`) en vez de niveles de urgencia
  inventados que no existen en los datos.
- Se quitó el banner verde de "última notificación" y la campana/menú
  duplicados dentro de la pantalla (la campana global ya vive en
  `ScaffoldWithNavBar`); se reemplazó el ícono de menú por uno de
  calendario que filtra las operaciones por fecha. Se agregó selector
  "Todas / Entregas / Servicios".
- **Limpieza de texto**: cuando el backend guarda un JSON crudo en
  `descripcion` (metadata interna: `carrito_id`, `en_proceso_por_id`,
  etc.), ahora se extrae solo el texto legible y se quitan los UUIDs —
  nuevo getter `NotificacionModel.descripcionLegible`. El mismo bug
  existía por duplicado en la campana global (`notificacion_bell_
  widget.dart` tenía su propia clase `Notificacion`/`NotificacionService`
  sin esta limpieza) — se reescribió para reutilizar `NotificacionModel`
  y el `NotificacionService` compartido.
- **Lugar de entrega real** en cada tarjeta: `ubicacion_service.dart`
  (nuevo) consulta `/api/ubicacion/ruta/...` (por carrito o presupuesto,
  extraídos de la descripción con regex) — el mismo endpoint que ya usa
  el mapa de rutas del sitio web.
- **Diseño visual**: nuevo widget reutilizable
  `widgets/tarjeta_notificacion.dart` — tarjeta con forma de hoja con la
  esquina superior derecha doblada, franja de color por tipo, y sombra
  (`BoxShadow` explícito sobre un `ClipPath`, no la sombra de elevación
  de `PhysicalShape`, que era poco visible). Se probó primero con
  `BackdropFilter` (glassmorphism con desenfoque real) pero con varias
  tarjetas apiladas el desenfoque se "filtraba" y difuminaba toda la
  pantalla — se sacó y quedó con transparencia simple (fondo blanco al
  92%), sin blur.
- **Grilla de 2 columnas**: las tarjetas se muestran de a 2 por fila
  (`Wrap` + ancho calculado con `MediaQuery`), en vez de una columna
  larga.
- **Difuminado imagen→fondo**: gradiente en el borde inferior de la
  imagen de cabecera para que la transición hacia el área gris de la
  lista no se vea como un corte duro.
- **Bug de layout que dejaba tarjetas invisibles**: `Row(crossAxisAlignment:
  stretch)` dentro de un `Stack` sin alto acotado pedía una altura
  infinita y el layout fallaba en silencio (headers de sección visibles,
  tarjetas no). Se envolvió en `IntrinsicHeight`.

---

## 7. Pendiente / no resuelto en esta sesión

- **Probar el push real de OneSignal** en un dispositivo/emulador nativo
  (no funciona en la build web usada durante toda la sesión).
- **Datos de prueba huérfanos**: quedaron productos duplicados de las
  pruebas de la sección 1.2/1.3 en el inventario (ej. "qe") — conviene
  borrarlos manualmente.
- No se hizo backfill de reportes viejos que quedaron "Sin nombre" o sin
  contar antes del fix de la sección 4 — no es reconstruible.
- El ancho fijo de las tarjetas en la grilla de 2 columnas se calculó con
  `MediaQuery` asumiendo el padding actual de la lista (20 a cada lado);
  si se cambia ese padding en el futuro, `_anchoTarjeta()` en
  `servicios_screen.dart` hay que ajustarlo a mano.
- No se verificó en un dispositivo real si `PhysicalShape`/`ClipPath` con
  la forma de esquina doblada tiene algún costo de rendimiento notorio
  con listas largas (se probó con pocas tarjetas).

---

## 8. Checklist de despliegue

Archivos de **backend** modificados en esta sesión (subir al servidor):

1. `app/flutter/productos_flutter_controller.py`
2. `app/controllers/productos_controller.py`
3. `app/services/reportes_productos_service.py`
4. `app/controllers/notificacion_controller.py` **(nuevo)**
5. `app/services/onesignal_service.py`
6. `app/services/notificacion_service.py`
7. `app/services/compra_service.py`
8. `app/controllers/pagos_mercado_pago_controller.py`
9. `app/services/presupuesto_cliente_service.py`
10. `app/controllers/pedidos_detalle_controller.py`

Todos se verificaron con `python -m py_compile` (sin errores de sintaxis)
pero **no se probaron contra el servidor real** — no había acceso desde
esta sesión.

Archivos de **móvil** modificados (no requieren nada del lado servidor,
solo recompilar/re-desplegar la app):

- `lib/screens/productos_screen.dart`
- `lib/screens/agregar_producto_page.dart`
- `lib/screens/producto_detalle_page.dart`
- `lib/models/almacen_model.dart`
- `lib/services/almacen_service.dart`
- `lib/models/notificacion_model.dart`
- `lib/widgets/notificacion_bell_widget.dart`
- `lib/widgets/tarjeta_notificacion.dart` **(nuevo)**
- `lib/services/ubicacion_service.dart` **(nuevo)**
- `lib/services/onesignal_service.dart`
- `lib/screens/servicios_screen.dart`

Pasos sugeridos:
1. Subir los 10 archivos de backend al servidor y reiniciar el servicio
   Flask.
2. Confirmar que las variables de entorno de OneSignal
   (`ONESIGNAL_APP_ID`, `ONESIGNAL_API_KEY`) estén configuradas en el
   servidor — sin ellas el push queda en modo degradado (solo loguea, no
   envía).
3. Recompilar la app móvil y probar en un dispositivo/emulador real
   (no en Chrome) el flujo completo: crear una compra/presupuesto de
   prueba → confirmar que llega el push → tocarlo → confirmar que abre
   Operaciones.
4. Borrar del inventario los productos de prueba huérfanos mencionados
   en la sección 7.
