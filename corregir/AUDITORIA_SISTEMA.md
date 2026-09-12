# Auditoría VidrioBras — Contexto, Fallas y Mejoras

Fecha: 2026-08-02. Alcance: `backend/` (Flask + Supabase) y `frontend/Reac/mi-proyecto/` (React + Vite).

---

## 0. Actualización 2026-08-09 — Mercado Pago resuelto, resto de la auditoría sin cambios

Entre el 2026-08-07 y el 2026-08-09 se trabajó exclusivamente el módulo de pagos. Esto **corrige el estado de los puntos P0 #6 y #7** de la sección 2 (ver notas inline ahí) y dos ítems de la sección 3/4. **Ninguno de los demás hallazgos de esta auditoría (backdoor legacy mobile, secretos JWT hardcodeados, credenciales de Supabase en texto plano, endpoints admin sin auth, CORS abierto, etc.) fue tocado — siguen exactamente igual que el 2026-08-02.**

Lo hecho en Mercado Pago (detalle completo en `DIAGNOSTICO_MERCADOPAGO.md`):
- Backend: `payer.last_name`, `additional_info.items`, `statement_descriptor` agregados al request de pago (tarjeta y Yape); `device_id` vía header `X-meli-session-id`.
- Frontend: `MercadoPagoCardForm.jsx` migrado de inputs planos a **Secure Fields** del SDK JS v2 (PCI Compliance), corrigiendo también un bug de re-inicialización del SDK causado por un callback `onPaymentError` inline no memoizado en `Carrito.jsx` (recreaba el SDK y remontaba los Secure Fields en cada render del padre, vaciando lo escrito).
- Verificado (no requirió cambios): SSL/TLS válido (Let's Encrypt, TLS 1.2+) en `vidriobras.com` y `api.vidriobras.com`.
- Diagnosticado y confirmado con soporte de MP: el rechazo `cc_rejected_high_risk` en producción era el motor antifraude detectando auto-compra (mismo dueño de cuenta como comprador y vendedor en las pruebas), no un bug de integración ni bloqueo de cuenta. Un pago de un comprador real distinto se aprobó sin problema.
- Nuevo: ruta de desarrollo `/dev/comprobante` (`PreviewComprobante.jsx`) para abrir `ModalFacturacion` con productos de ejemplo sin pasar por carrito/pago — mismo patrón que `/demo-barra` (ver nota agregada en la tabla de la sección 3).

**En curso ahora:** pruebas del flujo de comprobante (`ModalFacturacion.jsx`, 1685 líneas, ítem ya listado en la sección 3 como componente "dios") usando esa ruta de prueba.

---

## 1. Contexto del sistema

**Stack:**
- Backend: Flask, auto-registro de blueprints por convención de nombre (`*_controller.py` → `<nombre>_bp`), Supabase como DB/ORM, JWT propio (HS256, sin `PyJWT`), APScheduler para jobs, integraciones: Mercado Pago, OneSignal, Pusher, SUNAT/facturación electrónica, reconocimiento de imágenes (servicio externo).
- Frontend: React 19 + Vite 7 + Zustand (carrito) + react-router 7. Sin Redux/Context central para sesión.
- Módulos: **ALMACÉN** (stock/inventario), **VENTA** (POS, cotizaciones, pagos), **ADMINISTRACIÓN** (personal, gastos, cuadre de caja, IA/dashboard), **OBRAS** (operaciones: cortes, instalación, entregas, retazos).
- Patrón backend: capas `controllers → services → repositories` existen (`app/core/base_service.py`, `base_repository.py`, `exceptions.py`) pero **solo se usan parcialmente**: 40 de 72 controllers acceden a `supabase` directamente, saltándose la capa de servicio.
- Auth: login de personal (`/api/personal/login`) emite JWT propio; frontend guarda el token en `localStorage` y lo reenvía manualmente en cada fetch (no hay cliente HTTP central).

Esto da una foto general sana en términos de cobertura funcional (72 controllers, 40 services) pero con **inconsistencia estructural fuerte**: cada módulo repite su propia versión de autenticación, manejo de errores y llamadas a API.

---

## 2. Fallas críticas de seguridad (prioridad de corrección)

### 🔴 P0 — Explotables ahora mismo

1. **Backdoor de autenticación "legacy mobile"**. `backend/app/controllers/tipo_personal_controller.py:26-52` — cualquier string que empiece con `token_almacen_` o `token_operaciones_` es aceptado como sesión válida para esas áreas, **sin verificar firma ni credencial alguna**. Es un bypass total de auth para almacén/operaciones.
2. **JWT con secreto por defecto activo en producción**. Fallback hardcodeado `'devsecret-change-me'` (`tipo_personal_controller.py:71,102`, `pedidos_detalle_controller.py:48`, `flutter/selector_controller.py:24`) — confirmado que `JWT_SECRET` **no está definido** en `.env` ni `.env.local`. Cualquiera que conozca el secreto por defecto (está en el código fuente) puede forjar tokens de personal con cualquier área/rol.
3. **Segundo secreto hardcodeado distinto, `'vidriobras-secret'`**, usado en 9+ archivos (`clientes_controller.py`, `cliente_api_controller.py`, `google_auth_controller.py`, `carrito_compras_api_controller.py`, `services/compra_service.py`, etc.). Al no coincidir con el secreto usado para emitir tokens de personal, además de ser un segundo backdoor, **rompe la validación cruzada entre módulos** (bug funcional real, no solo de seguridad).
4. **Credenciales de Supabase hardcodeadas en código fuente**: `backend/app/services/supabase_client.py:7-8` — URL y `service_role` key (bypass total de RLS, acceso admin a la DB) están escritos directamente en el archivo, contradiciendo el propio comentario del archivo que dice "no commitear service role keys".
5. **Endpoints financieros/admin sin ninguna autenticación en el servidor** — el único control es el `localStorage.personalToken` del frontend (ver §3.1), trivialmente falseable desde devtools:
   - `personal_admin_controller.py`: pago de personal (`POST /api/personal/<id>/pago`, líneas 171-217), pago de bonos (220), auto-ejecución de nómina (269), alta/baja de personal (36, 101) — **monto de pago viene del cliente**.
   - `productos_controller.py:81,133,173` — alta/edición de precio-stock/baja de productos.
   - `caja_cuadre_controller.py:226,262,296` — apertura/cierre de caja.
   - `clientes_admin_controller.py:37` — aplicar descuentos a clientes.
   - `venta_api_controller.py:6` — registrar ventas.
6. **Endpoints de pago/test expuestos en producción por el auto-registro de blueprints**: `app/core/blueprint_factory.py` registra automáticamente *cualquier* `*_controller.py`. **[RESUELTO para Mercado Pago, 2026-08]**: `mp_debug_controller.py`, `mp_test_controller.py`, `mp_verificar_controller.py` y el endpoint `procesar_pago_test` fueron eliminados (ver `DIAGNOSTICO_MERCADOPAGO.md` §6). **Sigue pendiente**: `test_facturacion_controller.py`, `debug_notif_controller.py` y el riesgo estructural de fondo (el auto-registro sigue exponiendo cualquier `*_controller.py` sin filtro por ambiente).
7. **[RESUELTO] `confirmar_compra` ya no confía ciegamente en el `payment_id` del cliente.** Existe webhook (`POST/GET /api/pagos/webhook`) que valida la firma `x-signature` (HMAC-SHA256) antes de procesar, y `mercado_pago_service.obtener_pago()` consulta el estado real contra la API de MP. `_result_from_payment_response()` clasifica `approved`/`pending`/`rejected` en base al `status` real de MP, no al HTTP 201. Verificado en producción con pagos reales. Pendiente de revisar si `confirmar_compra` (el endpoint que descuenta stock) además cruza ese `payment_id` contra un registro propio del pago antes de ejecutar — no se auditó a fondo esa ruta específica en esta sesión, solo el flujo de creación/clasificación del pago.
8. **Monto de comprobante de pago no se valida contra la venta real**: `registro_pago_comprobante_controller.py:35-61` guarda el `monto` que envía el cliente sin cruzarlo con el total real de la venta.

### 🟠 P1 — Alto impacto, menos triviales de explotar

9. **CORS abierto a cualquier origen** (`main.py:52`, `origins: "*"`) combinado con `debug=True` en `app.run` (`main.py:331`) — si esto corre en producción, expone el debugger de Werkzeug (ejecución remota de código si se filtra el PIN).
10. **Endpoints de diagnóstico sin auth exponen información interna**: `/api/build-info` y `/_debug_supabase` (`main.py:293-306`) exponen ruta del repo, cwd, versión de Python, URL de Supabase y si el cliente es `service_role`.
11. **Manejo de errores expone excepciones crudas al cliente**: patrón `except Exception as e: return jsonify({'error': str(e)})` repetido en 48 archivos — la jerarquía de excepciones bien diseñada en `app/core/exceptions.py` existe pero **no se usa**, es código muerto.
12. **`uno_signal_controller.py`**: `POST /registrar-player-id` sin auth (spam de IDs de notificación) y `GET /player-ids` sin auth (marcado "DEBUG" pero vivo) filtra todos los player IDs registrados.

### Frontend — reflejo directo de lo anterior

13. **El único "guard" de rutas es un `useEffect` que revisa `localStorage.getItem('personalToken')`** en `App.jsx`, `AlmacenBody.jsx:150-152`, `Administracion.jsx:398-400`, `GestionObras.jsx:946-948` — sin validar firma/expiración del JWT, sin verificar el área/rol contra la ruta. Se ejecuta *después* del primer render (flash de contenido) y se bypassea escribiendo cualquier valor en localStorage.
14. **No hay enforcement de rol/área en el cliente**: el campo `area` solo se usa para decidir a dónde redirigir tras login, nunca para bloquear acceso — un usuario de VENTA puede navegar manualmente a `/administracion`.
15. **Sin cliente HTTP central**: el header `Authorization: Bearer` se arma a mano en 27+ puntos distintos (`Carrito.jsx`, `PanelCliente.jsx`, los 4 componentes `MercadoPago*.jsx`, `GestionObras.jsx`, etc.), con nombres de variable inconsistentes (`personalToken` vs `authToken` vs `tkn`). Un solo punto olvidado envía requests sin autenticar silenciosamente.

---

## 3. Problemas de arquitectura y calidad de código

| Área | Problema | Evidencia |
|---|---|---|
| Backend | Capa de servicio/repositorio existe pero se ignora en más de la mitad de los controllers | 40/72 controllers importan `supabase` directo |
| Backend | 3 implementaciones independientes de `verify_jwt` copy-pasteadas | `cliente_datos_api_controller.py`, `clientes_datos_completos_api_controller.py` (comentario literal "Copiado de... para consistencia") |
| Backend | 3 controllers casi idénticos para "datos completos de cliente" | `cliente_datos_api_controller.py`, `cliente_datos_completos_api.py`, `clientes_datos_completos_api_controller.py` |
| Backend | `requirements.txt` sin pines exactos (excepto `mercadopago`) | riesgo de build no reproducible |
| Frontend | Componentes "dios" de 1000-2900 líneas | `OBRAS/Productos.jsx` 2895, `OBRAS/ProductosServicio.jsx` 2217, `VENTA/ModalFacturacion.jsx` 1685, `OBRAS/GestionObras.jsx` 1566, `VENTA/CotizacionProductos.jsx` 1339 |
| Frontend | 4 componentes de pago casi duplicados | `MercadoPagoCardForm/Otros/Wallet/Yape.jsx`, cada uno reimplementa su propio fetch a `/api/clientes/me` y su propia carga del SDK |
| Frontend | Base URL de API inconsistente | Solo 11 archivos usan `config.js` (`API_BASE_URL`); 38 archivos hacen `fetch('/api/...')` con ruta relativa — `VITE_API_URL` se ignora en la mayoría del código |
| Frontend | 45 bloques `catch {}` vacíos — errores silenciados sin log ni feedback | todo `src/` |
| Frontend | 34 usos de `alert()`/`window.confirm()` en vez de UI propia | `ControlStock.jsx`, `DashboardETL.jsx`, `PanelCliente.jsx`, `Personal.jsx` |
| Frontend | Código muerto | `services/clienteService.js` y `cotizacionService.js` vacíos; `services/ventaService.js` no se usa en ningún lado; `Merc adoPagoCardForm.jsx.backup` (nombre con espacio, no se importa) |
| Frontend | Rutas demo/dev vivas en producción | `/demo-barra` → `DemoDisenoBarra.jsx`; `/dev/comprobante` → `PreviewComprobante.jsx` (agregada 2026-08-09 para probar `ModalFacturacion` sin pago) — ambas ruteadas en `App.jsx` sin gate por ambiente |
| Frontend | Inconsistencia de nombres de carpeta (tildes) | `ALMACÉN`, `ADMINISTRACIÓN` vs `VENTA`, `OBRAS` — riesgo en filesystems/CI sensibles a encoding |

**Nota positiva:** el scheduler de pago automático de personal (`personal_pago_automatico_service.py:254-267`) sí tiene guard de idempotencia correcto (revisa si ya se pagó ese mes antes de repetir), y las queries a Supabase usan el SDK parametrizado (sin riesgo de inyección tipo SQL). El manejo de idempotencia de Mercado Pago (`x-idempotency-key`) también está bien implementado donde se usa.

---

## 4. Plan de mejoras recomendado (orden de prioridad)

**Esta semana (bloqueantes de seguridad):**
1. Eliminar `_verify_legacy_mobile_token` o reemplazarlo por validación real (credencial + firma).
2. Definir `JWT_SECRET` fuerte en `.env`/entorno de producción y **unificar** todos los `verify_jwt` duplicados para leer el mismo secreto desde un único módulo compartido (`app/core/auth.py`).
3. Sacar las credenciales de Supabase de `supabase_client.py` y leerlas solo de variables de entorno.
4. Agregar `@require_auth` (decorador central) a todos los endpoints de escritura en `personal_admin`, `productos`, `caja_cuadre`, `clientes_admin`, `venta_api`, `registro_pago_comprobante`.
5. Excluir del auto-registro de blueprints los controllers `*_test_controller.py`, `*_debug_controller.py`, `mp_verificar_controller.py` (o gatearlos detrás de `if ENVIRONMENT == 'development'`).
6. Implementar verificación real de pago: consultar la API de Mercado Pago con el `payment_id` recibido antes de confirmar compra/descontar stock; agregar endpoint de webhook/IPN firmado en vez de confiar en el cliente.
7. Cambiar `debug=True` → `debug=False` (o condicionado a `ENVIRONMENT=development`) y restringir CORS a los orígenes reales del frontend.

**Próximas 2-3 semanas (consistencia y mantenibilidad):**
8. Crear un cliente HTTP central en frontend (wrapper de `fetch` con `API_BASE_URL` + header Authorization automático + manejo de 401 → logout) y migrar los 38 call-sites que usan rutas relativas sueltas.
9. Convertir el guard de rutas en un componente `<ProtectedRoute area="ALMACEN">` que valide expiración de JWT y área antes de renderizar, no en un `useEffect` posterior.
10. Consolidar los 3 controllers de "datos completos de cliente" en uno solo.
11. Adoptar la jerarquía de excepciones de `app/core/exceptions.py` en los controllers en vez de `except Exception as e: str(e)`.
12. Migrar controllers restantes a pasar por `services/repositories` en vez de llamar `supabase` directo (empezar por los de mayor tráfico: venta, productos, clientes).

**Cuando haya tiempo (deuda técnica):**
13. Partir los componentes de +1000 líneas (`Productos.jsx`, `ProductosServicio.jsx`, `ModalFacturacion.jsx`, `GestionObras.jsx`) en subcomponentes + hooks de datos.
14. Extraer lógica común de los 4 componentes `MercadoPago*.jsx` a un hook/servicio compartido.
15. Eliminar código muerto (`services/clienteService.js`, `cotizacionService.js`, `ventaService.js`, el `.backup`, ruta `/demo-barra`).
16. Reemplazar `alert()`/`confirm()` por el sistema de toast que ya existe (`components/UI/BrandToast.jsx`).
17. Pinear versiones exactas en `requirements.txt`.

---

## 5. Resumen ejecutivo

El sistema tiene buena cobertura funcional y algunos cimientos correctos (capas de servicio, idempotencia en scheduler y pagos, SDK parametrizado sin riesgo de inyección). El problema principal **no es de diseño sino de aplicación inconsistente del diseño**: cada módulo reimplementó su propia autenticación, y como resultado hay dos secretos JWT hardcodeados distintos, un backdoor de autenticación funcional, credenciales de Supabase en texto plano en el código, y endpoints financieros/de pago que confían ciegamente en el cliente. Antes de seguir agregando funcionalidad, conviene cerrar los puntos P0 de la sección 2 — son explotables por cualquiera con acceso a la app, no requieren atacante sofisticado.
