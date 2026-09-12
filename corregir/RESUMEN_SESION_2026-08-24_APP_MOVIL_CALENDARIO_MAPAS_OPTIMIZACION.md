# Resumen de Sesión — App móvil (Flutter): calendario, flujo REALIZAR (mapas + optimización de cortes real), identidad de marca

## Proyecto
- Workspace: `corregir`
- Carpetas afectadas: `backend/` (Flask) y `flutter_application_1/` (app
  móvil, probada en esta sesión como build web de Flutter en Chrome —
  `localhost:XXXXX/#/...` — y luego en un dispositivo Android real hacia el
  final).
- Fecha: 2026-08-23 / 2026-08-24 (sesión cruzó la medianoche)
- Contexto: sesión de continuación directa sobre
  `RESUMEN_SESION_2026-08-23_APP_MOVIL_NOTIFICACIONES_Y_VALIDACIONES.md`
  (mismo día, mismo hilo de trabajo). Arrancó pidiendo un calendario en la
  pantalla de Servicios y terminó construyendo todo el flujo del botón
  REALIZAR: mapa con ruta real, optimización de cortes conectada al backend
  real (no una simulación), formulario de medidas para servicios, e
  identidad de marca (nombre + ícono) de la app.
- Convención de commits: igual que la sesión anterior, los cambios de
  backend **no se suben solos** — hay que subirlos manualmente al servidor
  y reiniciar Flask. Varios de los endpoints nuevos de esta sesión **ya se
  confirmaron desplegados y funcionando en producción** durante la sesión
  (ver checklist al final, sección 10).

---

## 1. Calendario en la pantalla de Servicios

- Nuevo `screens/calendario_operaciones_screen.dart`: calendario mensual
  propio (grid de 7 columnas, sin paquete externo) que reemplaza al
  `showDatePicker` nativo que tenía el ícono de calendario.
  - Cada día muestra puntos de color si hay entregas (rojo) y/o servicios
    (naranja) ese día.
  - Además de los puntos, una **burbuja numérica** en la esquina de cada
    día con el total de operaciones (pedido explícito: "aparte de los
    puntitos").
  - Al tocar un día se lista debajo solo **nombre + hora** de cada
    operación de ese día (sin descripción, sin ubicación — ni para
    entregas ni para servicios, a propósito).
  - Botón "FILTRAR" que devuelve la fecha elegida a `ServiciosScreen`, que
    la usa para filtrar la lista existente (reutiliza el filtro de fecha
    que ya existía, antes alimentado por el date picker nativo).

### 1.1 Bug: el ícono de calendario no respondía a los toques
Root cause real (no relacionado con lo que se tocó primero): en el `Stack`
de `servicios_screen.dart`, el `ListView` de la lista principal estaba
pintado **después** del `SafeArea` que contiene el logo y el ícono de
calendario. Un `ListView`, aunque no pinte nada en su padding superior,
sigue siendo opaco a los toques en **toda** su área (lo necesita para
detectar el gesto de scroll) — así que se comía el tap del ícono antes de
que le llegara al `IconButton`, sin ripple, sin nada. Se solucionó
reordenando el `Stack` (el bloque del logo+ícono va *después* del
`ListView`, tanto para pintado como para prioridad de hit-test) y
envolviendo el logo en `IgnorePointer` para que no bloquee al `ListView`
en su propia zona.

---

## 2. Estado de las notificaciones

- Backend: `notificacion_service.py` → `obtener_notificaciones()` ahora
  hace un join manual (una sola consulta extra a `estado_notificacion`,
  no N+1) y agrega `estado_nombre` a cada fila.
- Modelo Flutter `NotificacionModel`: campo `estadoNombre` + getter
  `estadoLegible` (fallback "Pendiente" si viene null).
- Se muestra en las tarjetas de `servicios_screen.dart` ("Estado:
  PENDIENTE" / "Estado: EN PROCESO") y en la campana global
  (`notificacion_bell_widget.dart`).
- **Confirmado funcionando en producción** durante la sesión (se vio
  "Estado: PENDIENTE"/"Estado: EN PROCESO" reales en las tarjetas).

---

## 3. Limpieza de navegación (pedido explícito del usuario)

- **Bottom nav**: se sacaron los tabs "Optimizar" y "Entrega" — quedó solo
  Servicios y Salir. Se sacaron también sus ramas del `StatefulShellRoute`
  en `app_router.dart` (rutas `/optimizacion` y `/entrega` ya no existen).
  Los archivos `optimizacion_screen.dart` y `entrega_screen.dart` quedaron
  en el repo pero sin ruta que los use (no se borraron, no era necesario).
- **Botón REALIZAR**: antes abría un menú (`MenuOperacionesScreen`) con
  Inicio/Remetreo/Retazo/Cortes/Instalación/Salir — todo eso se sacó del
  botón. `menu_operaciones_screen.dart` **no se borró** porque otros
  archivos ya huérfanos (`remetreo_screen.dart`, `retazo_screen.dart`,
  `cortes_screen.dart`, `instalación_screen.dart`, vía `menu_screen.dart`,
  que tampoco está en el router) todavía lo referencian — borrarlo hubiera
  significado tocar 5 archivos más fuera de lo pedido.
- El botón REALIZAR quedó **reemplazado** por el flujo nuevo (secciones 4
  y 5), no vacío.

---

## 4. Flujo REALIZAR — Entrega (`realizar_entrega_screen.dart`)

Al presionar REALIZAR en una notificación de tipo entrega:

- **Ruta**: si el total del pedido es **mayor a S/1000**, el mapa se
  muestra directo; si es menor o igual, aparece un botón "Mostrar ruta de
  entrega" primero (mismo umbral y misma lógica que `RutaEntrega.jsx` en
  la web — se replicó adrede el mismo comportamiento).
  - El total sale de `GET /api/admin/pedidos/<carrito_id>/detalle`
    (`total_precio`, suma de `venta.monto`) — **no** de la tabla
    `registro_pago` como pensaba el usuario al principio: se investigó
    cómo lo calcula la web y `registro_pago` solo existe una vez generado
    el comprobante/boleta, así que muchos pedidos "en proceso" no
    tendrían fila ahí todavía. Se usó la misma fuente que ya usa la web
    (probada, consistente), no una nueva.
- Debajo de la ruta: **optimización de cortes real** (sección 6).
- Botón "REGRESAR" al final.

## 5. Flujo REALIZAR — Servicio (`realizar_servicio_screen.dart`)

Al presionar REALIZAR en una notificación de tipo servicio:

- Ruta **siempre visible**, sin botón (a diferencia de entrega).
- Imagen del servicio (`imagen_url` de
  `GET /api/presupuestos/notificacion/<notificacion_id>/servicios`, que ya
  existía en el backend pero no la consumía nadie en Flutter).
- Campos editables: Ancho, Alto (precargados del presupuesto), Descripción
  (precargada), y selector de Fecha y hora para realizar el servicio.
- Precio: solo lectura (del presupuesto).
- Botón **GUARDAR** → llama a un endpoint backend **nuevo** (sección 7).

---

## 6. Optimización de cortes — de mockup a datos reales

La sección de "optimización de cortes" que había quedado como simulación
visual (formulario + `Container` gris con texto "Simulación de cortes") se
reemplazó por una integración real contra el mismo backend que usa
`Productos.jsx` en la web:

- `GET /api/cortes/carrito/<carrito_id>/agrupado` — piezas pendientes de
  corte agrupadas por producto (vidrio/aluminio, por substring en
  `categoria`, igual que hace la web).
- `GET /api/productos/por-nombre/<nombre>` — dimensiones de plancha
  (vidrio) o largo de barra (aluminio) desde `detalle_producto`.
- `POST /api/optimizacion-cortes/calcular` — el mismo gateway que la web
  usa hacia el motor de optimización externo (`backend-optimizacion`,
  servicio FastAPI aparte, no está en este repo — confirmado que Flask acá
  solo hace de proxy, no implementa el algoritmo).
- Para vidrio: selectores de Orientación/Prioridad/Plancha igual que la
  web (`orientacion`, `objetivo`, `rotar_plancha`), con selector de
  producto si hay más de un tipo de vidrio en el pedido.
- Para aluminio: se corre automáticamente una vez por cada producto de
  aluminio del pedido (sin selectores, igual que la web).
- **Diagrama visual** (pedido explícito: "no importa si es solo una imagen
  así"): `widgets/optimizacion_cortes_diagram.dart`, `CustomPainter` propio
  que dibuja cada plancha/barra con sus cortes ubicados (rectángulo +
  medida + ícono de rotación) y los retazos sobrantes (sombreados en
  naranja) — no interactivo como el de la web (sin drag-and-drop), pero
  visualmente equivalente. Los nombres de campo (`x`, `y`, `ancho`, `alto`,
  `rotado`, `retazos[]`, `eficiencia`) se confirmaron leyendo el código de
  renderizado real de `Productos.jsx` en la web, no adivinados.

---

## 7. Endpoint nuevo: guardar medidas sin registrar pago

`POST /api/servicio/remetro/actualizar` en `servicio_trabajo_controller.py`
(**nuevo**, no existía). El endpoint viejo (`/api/servicio/remetro/guardar`)
mezcla el guardado de medidas **con el cobro** — exige `precio > 0` y un
`metodo_pago` válido, si no devuelve 400 y no guarda nada. El botón
GUARDAR del formulario de servicio de la app no tiene selector de método de
pago (no se pidió), así que se creó este endpoint hermano que solo
actualiza `remetro_ancho`/`remetro_alto`/`remetro_descripcion`/
`remetro_fecha_servicio` (con el mismo fallback a JSON en `descripcion` que
ya usaba el endpoint viejo si las columnas `remetro_*` no existen) y,
opcionalmente, `presupuesto.ancho/alto/descripcion` — sin tocar `venta` ni
`registro_pago`.

**Pendiente real**: no se implementó ningún flujo de cobro en la app móvil
todavía. Cuando el usuario defina cómo quiere manejar el pago del servicio
(tarjeta/contado/yape, como en la web), hay que decidir si se conecta al
endpoint viejo (`/guardar`) agregando el selector de método de pago, o si
se arma un tercer endpoint.

---

## 8. Mapas y ruta real

### 8.1 Paquete y configuración
- Se agregó `google_maps_flutter` (no existía ningún paquete de mapas en
  el proyecto antes de esta sesión).
- Misma API key que ya usaba el sitio web (`VITE_GOOGLE_MAPS_API_KEY`,
  leída de `corregir/frontend/Reac/mi-proyecto/.env`) reutilizada en:
  `web/index.html` (script tag), `android/.../AndroidManifest.xml`
  (meta-data `com.google.android.geo.API_KEY`), `ios/Runner/AppDelegate.swift`
  (`GMSServices.provideAPIKey`).
- **Problemas de configuración encontrados y resueltos en vivo** (no eran
  bugs de código, eran config de Google Cloud Console — se guió al usuario
  paso a paso dentro de la consola):
  1. `RefererNotAllowedMapError` en Chrome — la key tenía restricción por
     HTTP referrer y no incluía `localhost` (el puerto cambia en cada
     `flutter run`). Se resolvió sacando toda restricción de la key
     ("Ninguna"), decisión del usuario tras explicarle el trade-off
     (key queda expuesta) vs. crear una key separada.
  2. Mapa en blanco (gris, con logo de Google y controles de zoom, sin
     tiles) en el celular Android real — causa: la API "Maps SDK for
     Android" no estaba habilitada en el proyecto de Google Cloud (es
     distinta de "Maps JavaScript API", que usa la web). Se guió al
     usuario a habilitarla en la Biblioteca de APIs.
- Marcadores: pin azul (`hueAzure`) para la ubicación de la empresa
  (constante fija en `config/empresa_ubicacion.dart`,
  `-12.066387, -75.200086`), pin rojo (`hueRed`) para el destino — antes
  ambos eran del mismo rojo por defecto y no se distinguían (pedido
  explícito del usuario: "otra cosa para reconocer cuál es la empresa").

### 8.2 Ruta real (no línea recta)
- La `ubicacion_service.dart` original solo devolvía `direccion` (string),
  descartando `latitud`/`longitud`/`referencia` que el backend ya
  devolvía — se agregó `RutaInfo` con las coordenadas.
- Endpoint backend **nuevo**: `GET /api/directions` en
  `ubicacion_controller.py`, que llama server-side a la Directions API de
  Google y devuelve `polyline` (encoded), `distancia_texto`,
  `duracion_texto`. Se hace **desde el backend y no directo desde la app**
  porque la API REST de Directions no soporta CORS para llamadas desde
  navegador (la web usa el SDK de JS, que sí puede; Flutter no tiene ese
  SDK, así que se replicó el patrón que ya usaba `reverse-geocode` en el
  mismo archivo: Flask como gateway con la key server-side).
- `services/direcciones_service.dart`: pide la ruta al backend y decodifica
  el "encoded polyline" de Google a mano (algoritmo estándar, ~30 líneas,
  sin paquete nuevo) — se verificó la decodificación de forma independiente
  en Python **y** en Dart puro contra la misma respuesta real del servidor
  para descartar un bug de decodificación antes de seguir buscando en otro
  lado.
- Variable de entorno **nueva** en el backend: `GOOGLE_MAPS_API_KEY`
  (no existía — el endpoint de reverse-geocode que ya estaba en el código
  tampoco tenía la key configurada). Agregada al `.env` local y confirmada
  luego que el usuario la subió también al servidor de producción.
- **Bug real encontrado y arreglado**: con la ruta real ya llegando bien
  (confirmado con `curl` directo al endpoint, decodificación verificada, y
  el texto "2.0 km · 12 mins" mostrándose correctamente en la UI), la
  línea de la ruta seguía sin dibujarse en el mapa — pero SÍ se dibujaba
  cuando el `Polyline` se pasaba en la creación inicial del `GoogleMap`
  (probado con una ruta de debug temporal aislada, sin el resto de la
  pantalla, que se sacó del código al terminar de diagnosticar). La causa
  más probable: `animateCamera(newLatLngBounds(...))` llamado desde
  `onMapCreated` (para encuadrar ambos puntos automáticamente) — conocido
  por dar problemas con `google_maps_flutter` en Web. Se sacó esa lógica
  por completo y se reemplazó por una `initialCameraPosition` fija,
  calculada una sola vez (centro entre empresa y destino + zoom según la
  distancia, `utils/mapa_utils.dart`), sin ninguna llamada async a la
  cámara.

---

## 9. Identidad de marca

- Nombre de la app: "flutter_application_1" / "Flutter Application 1" →
  **"Vidriobras"** en `AndroidManifest.xml` (`android:label`),
  `ios/Runner/Info.plist` (`CFBundleName`/`CFBundleDisplayName`),
  `web/index.html` (`<title>`) y `web/manifest.json` (`name`/`short_name`).
- Ícono de la app: se usó `assets/images/rojo.png` (el isotipo "V" rojo,
  ya usado como logo dentro de la app) con el paquete
  `flutter_launcher_icons` (nuevo dev dependency) para generar todos los
  tamaños de Android (incluye ícono adaptativo con fondo blanco), iOS
  (con `remove_alpha_ios: true`, requisito de la App Store) y Web
  (favicon + íconos PWA).

## 9.1 Notificaciones push — color de acento
- `onesignal_service.py` → `enviar_notificacion_operacion()`: se agregó
  `android_accent_color` (rojo para entregas, celeste para servicios,
  mismos colores de marca).
- **Limitación real explicada al usuario**: Android no permite pintar el
  fondo completo de la tarjeta de notificación del sistema, solo el acento
  del ícono — y en teléfonos con EMUI/HarmonyOS (Huawei, que es el que
  probó el usuario) frecuentemente ni siquiera ese acento se respeta,
  porque el fabricante reskinea el panel de notificaciones por su cuenta.
  No hay forma de forzarlo desde la app.

---

## 10. Checklist de despliegue

**Ya confirmado desplegado y funcionando en producción durante la sesión**
(se vio funcionando contra `api.vidriobras.com` en vivo):
- `app/services/notificacion_service.py` (estado_nombre)
- `app/controllers/ubicacion_controller.py` (endpoint `/api/directions`)
- Variable de entorno `GOOGLE_MAPS_API_KEY` en el servidor

**Pendiente de subir** (se avisó al usuario en el momento, no confirmado
que ya lo haya hecho):
- `app/controllers/servicio_trabajo_controller.py` (endpoint nuevo
  `/api/servicio/remetro/actualizar`, para que el botón GUARDAR del
  formulario de servicio funcione en producción)
- `app/services/onesignal_service.py` (color de acento en push)

**Del lado de Google Cloud Console** (ya hecho por el usuario durante la
sesión, con guía paso a paso):
- Restricción de la API key puesta en "Ninguna"
- API "Maps SDK for Android" habilitada

**Del lado de la app móvil**: recompilar/reinstalar para que tomen efecto
el ícono nuevo, el nombre "Vidriobras", y todos los cambios de esta
sesión (no requieren nada del servidor salvo los dos endpoints pendientes
arriba).

---

## 11. Pendiente / no resuelto en esta sesión

- Flujo de cobro del servicio (método de pago) en la app móvil — el
  formulario de REALIZAR → Servicio solo guarda medidas/descripción/fecha,
  no registra venta. Falta que el usuario defina el flujo antes de
  conectarlo.
- El diagrama de optimización de cortes es una imagen estática por
  plancha/barra, no interactivo (sin drag-and-drop de piezas como en la
  web) — aceptado explícitamente por el usuario ("no importa si es solo
  una imagen así").
- No se probó el flujo completo de REALIZAR → Entrega en un pedido real
  con cortes de vidrio Y aluminio mezclados al mismo tiempo (sí se probó
  cada material por separado).
- La key de Google Maps quedó sin restricciones (decisión explícita del
  usuario para simplificar; queda pendiente si más adelante quiere
  restringirla por paquete Android / bundle iOS una vez que la app esté
  más estable).
