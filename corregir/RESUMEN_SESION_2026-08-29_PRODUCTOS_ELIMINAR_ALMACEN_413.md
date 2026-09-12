# Resumen de Sesión — API Flutter de productos: no se podía eliminar, ubicación en almacén no se guardaba/mostraba, y 413 al crear con imagen

## Proyecto
- Workspace: `corregir` (este archivo) / cambios de código en
  `flutter_application_1/` (Flutter) y en el backend Flask del usuario,
  que **no vive en este repositorio** (archivo `productos_flutter_controller.py`,
  fuera de `mov_vidriobras-main` — el usuario lo pegó completo en el chat y
  se le devolvió completo modificado para que lo copie a mano a su servidor).
- Fecha: 2026-08-29
- Contexto: sesión reactiva a 3 bugs reportados por capturas de pantalla de
  la app móvil (pantalla "Detalle del producto" / "Nuevo producto"), sin
  relación directa con sesiones anteriores de `corregir/`.
- Convención de commits: igual que sesiones previas — los cambios de
  backend **no se suben solos**, hay que copiarlos a mano al servidor
  (`srv1107135`) y reiniciar el proceso Flask (`python[270048]` en los
  logs). Los cambios de Flutter sí quedan en este repo (ver `git status`:
  `almacen_model.dart`, `agregar_producto_page.dart`,
  `producto_detalle_page.dart`, `almacen_service.dart` modificados).

---

## 1. No se podían eliminar productos (violación de FK)

**Síntoma**: al eliminar un producto desde "Detalle del producto", error
crudo de Postgres:
```
update or delete on table "productos" violates foreign key constraint
"venta_producto_id_fkey" on table "venta"
```

**Causa**: `eliminar_producto` en `productos_flutter_controller.py` borra
`detalle_producto` antes de borrar el producto (por su propia FK), pero no
contemplaba que la tabla `venta` también referencia a `productos` — si el
producto ya tiene ventas registradas, Postgres bloquea el DELETE para no
perder el historial de ventas. Esto es correcto a nivel de negocio (no se
debe poder borrar un producto vendido y perder la trazabilidad), el
problema era que el usuario final veía el error interno de Postgres en vez
de un mensaje claro.

**Fix aplicado** (en `eliminar_producto`): antes de intentar el DELETE, se
consulta `venta` filtrando por `producto_id` (columna asumida por
convención del nombre de la constraint `venta_producto_id_fkey` — **no
verificado contra el esquema real**, revisar si la columna real en `venta`
tiene otro nombre). Si hay ventas asociadas, se responde `409` con
`"No se puede eliminar: este producto tiene ventas registradas asociadas"`
en vez de dejar pasar el error de Postgres.

**Decisión de negocio confirmada con el usuario** (vía `AskUserQuestion`):
bloquear con mensaje claro, no borrado lógico (soft delete) ni borrado
forzado con pérdida de historial de ventas.

---

## 2. Ubicación en almacén (fila/columna): no se guardaba de forma confiable y nunca se mostraba

### 2.1 Por qué "no se guardaba"
`_crear_almacen()` (inserta en la tabla `almacen`) se tragaba cualquier
error de Supabase — solo hacía `print()` y devolvía `None`. Si el INSERT
en `almacen` fallaba (hipótesis más probable: una política RLS de Supabase
que bloquea esa tabla aunque `productos` sí tenga permiso), el producto se
guardaba igual, sin ningún error visible, simplemente sin ubicación. El
usuario no veía ningún mensaje de fallo — el producto "se creaba bien" pero
la fila/columna desaparecía en silencio.

**Fix**: `_crear_almacen()` ahora devuelve `(id, error)` en vez de tragarse
el error. Si falla, el producto igual se crea/actualiza (no se bloquea la
operación completa por esto), pero la respuesta incluye
`"advertencia_almacen": "No se pudo guardar la ubicación en almacén: ..."`
para que el fallo deje de ser invisible.

**Bug adicional encontrado en `actualizar_producto`**: si `_crear_almacen`
fallaba durante una edición, el código igual hacía
`payload['almacen_id'] = None` (el valor de retorno del fallo), **borrando**
la ubicación que el producto ya tenía guardada de antes. Se corrigió para
que `almacen_id` solo se sobrescriba si la creación del nuevo registro tuvo
éxito.

**Pendiente real, no verificable sin acceso al servidor**: la hipótesis de
la política RLS en la tabla `almacen` no se confirmó — el usuario debe
revisarla en el panel de Supabase (permitir INSERT/SELECT al rol que usa la
API) y, con el fix de arriba ya desplegado, el próximo intento fallido
debería traer el motivo exacto en `advertencia_almacen`.

### 2.2 Por qué "no se mostraba al editar"
El objeto `Producto` que la pantalla de detalle le pasa al formulario de
edición viene de un listado/búsqueda (`/listar`, `/buscar`), que nunca
trajo `fila`/`columna` — esos campos solo estaban en la tabla `almacen`,
nunca se leían de vuelta ni en `/obtener/<id>` ni en `/actualizar/<id>`.

**Fix backend**: nueva función `_adjuntar_ubicacion_almacen(producto)` —
dado un producto con `almacen_id`, hace `select fila, columna` en
`almacen` y los agrega al dict. Se invoca en `registrar_producto`,
`registrar_por_pasos` (paso 2), `obtener_producto` y `actualizar_producto`.

**Fix Flutter** (ya aplicado en este repo, ver `git status`):
- `models/almacen_model.dart`: `Producto` ahora tiene `fila`/`columna`
  (parseados en `fromJson`, incluidos en `toJson`).
- `screens/agregar_producto_page.dart`: al entrar en modo edición, además
  de `_cargarDetalleTecnico` (que ya existía) se agregó
  `_cargarUbicacionAlmacen(p.id)` — pide el producto completo vía
  `obtenerProductoporId` y precarga `_filaController`/`_columnaController`
  (antes quedaban siempre vacíos en edición).
- `screens/producto_detalle_page.dart`: mismo patrón —
  `_cargarUbicacionAlmacen()` en `initState`, y nuevo `_infoTile('Ubicación
  en almacén', _ubicacionAlmacenTexto())` dentro de la sección
  "Informacion general" (antes esa sección no existía en la pantalla de
  detalle).

---

## 3. Diagnóstico mejorado de errores en el cliente (Flutter)

Durante el diagnóstico del punto 4, se detectó que `almacen_service.dart`
mostraba un mensaje genérico fijo (`"Error al crear producto"` /
`"Error al actualizar producto"`) cada vez que el backend respondía algo
que no era JSON parseable (por ejemplo, una página de error HTML cruda de
un proxy) — el texto genérico ocultaba por completo la causa real.

**Fix**: `_mapBackendError()` ahora acepta `statusCode`/`rawBody` y, cuando
no hay `message` utilizable, arma el fallback como
`"$fallback (HTTP $statusCode): <primeros 200 caracteres del body>"`.
Aplicado en los 3 call sites (`crearProducto`, `actualizarProducto`,
`actualizarProductoConImagen`). **Este cambio fue la clave** para
diagnosticar el punto 4 en el primer intento del usuario tras aplicarlo.

---

## 4. 413 Request Entity Too Large al crear producto con imagen

**Síntoma** (visto gracias al fix de la sección 3): al presionar "Agregar"
con una imagen adjunta, la app mostraba:
```
Error al crear producto (HTTP 413): <html><head><title>413 Request Entity
Too Large</title></head><body><center><h1>413 Request Entity Too
Large</h1></center><hr><center>nginx/1.24.0 (Ubuntu)</center></body></html>
```

**Causa confirmada** (no es bug de código): nginx, el proxy delante del
backend Flask (`python[270048]` en `srv1107135`), tiene el límite por
defecto de **1 MB** en `client_max_body_size` — corta la petición multipart
con la imagen antes de que llegue a Flask, así que ningún `try/except` de
la app puede capturarlo (por eso el mensaje anterior a la sección 3 era
genérico: la respuesta no era JSON, era la página de error de nginx).

**Fix pendiente de aplicar por el usuario, en el servidor** (no se pudo
hacer desde esta sesión — sin acceso al servidor):
1. En la config de nginx del sitio (`/etc/nginx/sites-available/...` o
   `/etc/nginx/conf.d/...`), dentro del bloque `server`/`location` que
   hace proxy a Flask/gunicorn, agregar:
   ```nginx
   client_max_body_size 15M;
   ```
2. `sudo nginx -t && sudo systemctl reload nginx`.

**No confirmado si ya se aplicó** — es el primer punto a verificar en la
próxima sesión si el usuario reporta que sigue sin poder crear productos
con imagen.

---

## 5. Hallazgo sin resolver: otro endpoint de eliminar productos, con el mismo síntoma

En los logs del servidor que pegó el usuario apareció:
```
DELETE /api/productos/58b66624-1657-403b-be32-2b0c54cf3155 HTTP/1.0" 500
```
Nótese la ruta: `/api/productos/<id>` (**sin** `/flutter/`) — es un
endpoint **distinto** al que se corrigió en la sección 1
(`/api/flutter/productos/eliminar/<id>`). Es casi seguro el controlador del
panel web (no el de la app móvil), en otro archivo que no se llegó a ver
en esta sesión, fallando probablemente por la misma causa (FK con
`venta`) pero **sin el fix aplicado ahí**.

**Pendiente**: el usuario no compartió ese controlador. Si sigue fallando,
pedirle el archivo que registra la ruta `/api/productos/<id>` (DELETE) y
aplicar el mismo patrón de verificación de `venta` antes de borrar.

---

## 6. Checklist de despliegue

**Backend Flask — cambiar en el servidor** (archivo completo entregado en
el chat, el usuario debe copiarlo a mano sobre
`productos_flutter_controller.py` en su repo del backend y reiniciar
Flask):
- `eliminar_producto`: verificación de `venta` antes de borrar (sección 1).
  ⚠️ Revisar que la columna en `venta` realmente se llame `producto_id`
  (se asumió por convención del nombre de la constraint, no verificado).
- `_crear_almacen`: ahora devuelve `(id, error)` en vez de tragarse fallos
  (sección 2.1).
- `_adjuntar_ubicacion_almacen` + sus 4 call sites: `fila`/`columna` ahora
  vienen en las respuestas de `registrar_producto`, `registrar_por_pasos`,
  `obtener_producto`, `actualizar_producto` (sección 2.2).
- **No confirmado que ya esté desplegado** — a diferencia de sesiones
  anteriores, en esta no se verificó en producción porque el backend no
  está en este repo; el usuario debe copiarlo manualmente.

**Servidor — nginx** (sección 4): aumentar `client_max_body_size`. **No
aplicado durante la sesión**, pendiente de que el usuario lo haga.

**Flutter — ya aplicado en este repo** (ver `git status`, sin commitear
todavía):
- `lib/models/almacen_model.dart`
- `lib/screens/agregar_producto_page.dart`
- `lib/screens/producto_detalle_page.dart`
- `lib/services/almacen_service.dart`

Falta: recompilar/reinstalar la app para que tomen efecto estos cambios de
Flutter (no requieren nada del servidor salvo que el backend nuevo esté
desplegado para que `fila`/`columna` realmente lleguen en las respuestas).

---

## 7. Pendiente / no resuelto en esta sesión

- Confirmar en el servidor si la tabla `almacen` tiene una política RLS
  bloqueando el INSERT (hipótesis de la sección 2.1, no verificada).
- Verificar el nombre real de la columna FK en `venta` (se asumió
  `producto_id`).
- Aumentar `client_max_body_size` en nginx (sección 4) — bloqueante para
  crear productos con imagen mientras no se haga.
- Revisar el controlador del endpoint `/api/productos/<id>` (DELETE, panel
  web) — mismo síntoma que la sección 1 pero en otro archivo, no
  compartido todavía (sección 5).
- Opcional, sugerido pero no implementado: comprimir/redimensionar la
  imagen en Flutter antes de subirla, como medida adicional para no
  depender únicamente del límite del servidor.
