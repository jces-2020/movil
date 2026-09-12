# Integración Mercado Pago — VidrioBras

Última actualización: 2026-08-07. Checkout API vía API de Pagos (Payments API), sin Checkout Pro/Bricks.

Archivos clave:
- `backend/app/services/mercado_pago_service.py` — SDK, construcción de payloads, clasificación de respuesta.
- `backend/app/controllers/pagos_mercado_pago_controller.py` — endpoints `/api/pagos/crear_preferencia`, `/procesar_pago`, `/confirmar_compra`, `/webhook`.
- `backend/app/controllers/otros_metodos_pago_controller.py` — PagoEfectivo/cajeros.
- `frontend/Reac/mi-proyecto/src/components/MercadoPagoCardForm.jsx` — tarjeta (Core Methods).
- `frontend/Reac/mi-proyecto/src/components/MercadoPagoYape.jsx` — Yape.
- `frontend/Reac/mi-proyecto/src/components/MercadoPagoWallet.jsx` — Brick de Wallet, **deshabilitado en la UI** (`{false && ...}` en `MercadoPagoCardForm.jsx`), no confirmar_compra al terminar el Brick. No usar sin arreglarlo primero.

---

## 1. Estado actual

**Sandbox (credenciales `TEST-`): funciona de punta a punta.** Tarjeta y Yape probados con aprobación real, webhook recibido con firma válida, `confirmar_compra` ejecutado (venta, stock, factura, comprobante).

**Producción (credenciales `APP_USR-`, app "VIDRIOBRASWEB"): funciona de punta a punta.** Confirmado con un pago real aprobado hecho por un comprador distinto al dueño de la cuenta. Ver sección 4 sobre el falso bloqueador `cc_rejected_high_risk` que se dio solo al probar auto-comprándose.

---

## 2. Arquitectura de la integración (referencia)

### Flujo de pago (tarjeta)
1. Frontend carga `sdk.mercadopago.com/js/v2` e instancia `new MercadoPago(PUBLIC_KEY)`.
2. Frontend también carga `mercadopago.com/v2/security.js` (antifraude) → genera `window.MP_DEVICE_SESSION_ID`.
3. `mp.createCardToken(datosTarjeta)` → token de tarjeta (PCI-DSS: el server nunca toca el número de tarjeta).
4. `mp.getPaymentMethods({bin})` detecta la marca; `mp.getIssuers({paymentMethodId, bin})` obtiene el **issuer_id real** (el `issuer` que devuelve `getPaymentMethods` es solo un default, no usarlo directo).
5. `POST /api/pagos/procesar_pago` con `token`, `payment_method_id`, `issuer_id`, `installments`, `payer_email`, `payer_identification`, `device_id`.
6. Backend arma `payment_data` y llama a `POST https://api.mercadopago.com/v1/payments` (vía `MercadoPagoService._create_payment`, no vía el wrapper del SDK — ver sección 2.3).
7. **El HTTP 201 solo dice "se creó el pago"; el resultado real está en `response.status`** (`approved` / `pending` / `in_process` / `authorized` / `rejected`). Lo clasifica `_result_from_payment_response()`.
8. Si `approved` → frontend llama `/api/pagos/confirmar_compra` (guarda venta, descuenta stock, genera notificación).

### Flujo de pago (Yape)
Igual que tarjeta pero el token se genera con `mp.yape({otp, phoneNumber}).create()` (no con `createCardToken`). Campos obligatorios en el payload: `token`, `transaction_amount`, `installments` (siempre 1), `payment_method_id: "yape"`, `payer.email`.

### Webhook (`POST/GET /api/pagos/webhook`)
- Recibe notificaciones tanto en formato nuevo (`?type=payment&data.id=...`) como IPN clásico (`?topic=payment&id=...`).
- **Nunca confía en el body de la notificación** — solo lo usa para saber qué `payment_id` consultar; el estado real se pide con `mercado_pago_service.obtener_pago(id)` (`GET /v1/payments/{id}`).
- Valida la firma `x-signature` (HMAC-SHA256 sobre `id:{data_id};request-id:{x-request-id};ts:{ts};`, con el secreto `MERCADO_PAGO_WEBHOOK_SECRET`) antes de procesar. Si no coincide, responde 401.
- El IPN clásico **nunca** trae `x-signature` → siempre da 401 en este endpoint. Es normal e inofensivo (ver sección 5). El sistema real (Webhooks) sí firma y funciona.
- El botón "Probar" del panel de Mercado Pago manda un ping sin firma real → siempre muestra "falla" aunque el webhook funcione. Ignorar ese indicador.

### Captura de `X-Request-Id`
El SDK oficial de Python (`mercadopago==2.2.1`) descarta los headers de la respuesta HTTP, incluido `X-Request-Id` (necesario para abrir tickets de soporte con Mercado Pago). Por eso `MercadoPagoService._create_payment()` no usa `sdk.payment().create()`, sino un `requests.post()` directo a `/v1/payments` con los mismos headers que arma el SDK (`request_options.get_headers()`), preservando el mismo `x-idempotency-key` (no duplica el intento de cobro).

### Clasificación de errores
- `_classify_mp_error()`: distingue `CONFIGURATION_ERROR` (bloqueo por política/`PolicyAgent`), `AUTHENTICATION_ERROR`, `CARD_TOKEN_ERROR`, `PAYMENT_METHOD_ERROR`, `PAYMENT_REJECTED`.
- `_REJECTED_MESSAGES`: traduce `status_detail` (`cc_rejected_insufficient_amount`, `cc_rejected_high_risk`, etc.) a mensajes en español para el usuario final.

---

## 3. Configuración necesaria

### `backend/.env`
```
MERCADO_PAGO_ACCESS_TOKEN=...       # APP_USR- (prod) o TEST- (sandbox), de la app VIDRIOBRASWEB
MERCADO_PAGO_PUBLIC_KEY=...         # debe ser del MISMO par que el Access Token
BACKEND_PUBLIC_URL=https://api.vidriobras.com   # arma notification_url = {esto}/api/pagos/webhook
MERCADO_PAGO_WEBHOOK_SECRET=...     # panel MP > Webhooks > Configurar > Clave secreta (misma para test y prod)
ENVIRONMENT=production              # production en el VPS siempre; development solo en local
```

### `frontend/Reac/mi-proyecto/.env`
```
VITE_MERCADO_PAGO_PUBLIC_KEY=...    # debe coincidir EXACTO con MERCADO_PAGO_PUBLIC_KEY del backend (mismo par, mismo ambiente)
```
**Regla de oro:** Public Key (frontend) y Access Token (backend) deben ser del mismo par/aplicación y del mismo ambiente (los dos `TEST-` o los dos `APP_USR-`). Mezclarlos da `Invalid credentials`. Cambiar el `.env` del frontend no sirve de nada sin `npm run build` + subir el `dist/` nuevo.

### Panel de Mercado Pago (app VIDRIOBRASWEB)
- **Notificaciones → Webhooks**: pestañas "Modo de prueba" y "Modo productivo", cada una con URL `https://api.vidriobras.com/api/pagos/webhook` y evento **"Pagos (legacy)"** únicamente (no "Order (Mercado Pago)", que es para la Orders API, no la que usamos).
- **Notificaciones → IPN**: dejar vacío o sin usar — es redundante con Webhooks y genera 401 falsos (ver sección 5).
- **Checkout API**: tipo **"API de Pagos"** (no "API de Orders", que requiere una integración distinta).

### Emails de prueba (sandbox)
No usar los `test_user_xxxxx@testuser.com` de la sección "Cuentas de prueba" como `payer_email` — son cuentas reales de Mercado Pago y nuestra integración es *guest checkout*; mezclar ambas cosas da `Payer email forbidden` (código 4390). Usar cualquier email real no registrado en Mercado Pago (personal, gmail, etc.) — el backend ya acepta cualquier email válido y MP lo trata como comprador de prueba automáticamente en modo `TEST-`.

---

## 4. [RESUELTO] `cc_rejected_high_risk` en producción — causa: auto-compra

Con credenciales de producción recién activadas, **tarjeta y Yape** (dos rieles de pago distintos) fueron rechazados por el motor de riesgo de Mercado Pago con `status_detail=cc_rejected_high_risk`. Se descartó que fuera un problema de integración:
- Las credenciales backend/frontend coinciden (mismo par, mismo ambiente).
- Webhook, firma, `device_id`, `issuer_id`, `notification_url`, Secure Fields (PCI Compliance) — todo correcto y verificado.
- Soporte de Mercado Pago confirmó que **la cuenta no tenía ninguna restricción**.

**Causa real confirmada:** el comprador de las pruebas (`jhosepelescanosolis@gmail.com`) era la misma persona que administra la cuenta vendedora, probando desde el mismo dispositivo/red/sesión. El motor antifraude lo detecta como auto-compra (comprador y vendedor correlacionados) y rechaza la transacción puntual — no es un bloqueo de cuenta, es una decisión por transacción. El número de tarjeta usado no importa para esta señal: pesan más el email, el dispositivo y la IP.

**Confirmación:** un pago de prueba hecho por **otra persona**, desde **otro dispositivo/red**, con **su propio correo**, fue **aprobado** sin problema. Soporte de MP confirmó la misma causa.

**Regla para pruebas futuras:** nunca probar pagos reales de producción comprándose a uno mismo (mismo email/dispositivo que administra la cuenta). Usar siempre un comprador y dispositivo distintos al del vendedor.

---

## 5. Notas / falsos positivos a ignorar

- **IPN da 401 "Firma invalida":** esperado, el IPN clásico no firma sus notificaciones. No afecta a Webhooks (sistema independiente, ya confirmado funcionando con `200 OK` reales).
- **Botón "Probar" del panel (Webhooks o IPN) muestra error:** manda un ping sin firma real; nuestro endpoint la exige por seguridad. No indica que el webhook real esté roto.
- **`Payer email forbidden` (4390):** no reintentar con el mismo `test_user@testuser.com`; usar un email real no registrado en MP.

---

## 6. Ya resuelto (historial comprimido)

- Modo test hardcodeado en frontend (`USE_TEST_MODE`) que simulaba pagos sin cobrar — eliminado.
- Endpoints/controllers de debug sin autenticación que exponían credenciales y simulaban pagos (`mp_test_controller.py`, `mp_debug_controller.py`, `mp_verificar_controller.py`, `procesar_pago_test`) — eliminados.
- `debug=True` de Flask hardcodeado en producción — ahora depende de `ENVIRONMENT`.
- Bug de variables indefinidas en el flujo real de Yape — corregido.
- `PA_UNAUTHORIZED_RESULT_FROM_POLICIES` por falta de `device_id`/antifraude — corregido (`security.js` + header `X-meli-session-id`).
- `Invalid credentials` por Public Key y Access Token de aplicaciones distintas — corregido (mismo par, mismo ambiente, frontend recompilado).
- `notification_url` ausente en todos los payloads — agregado.
- Sin webhook / sin validación de firma — implementado completo (sección 2.3).
- Bug crítico: se trataba cualquier HTTP 201 como pago aprobado sin mirar `response.status` (un `rejected` real también da 201) — corregido con `_result_from_payment_response()`.
- Yape nunca generaba token (`mp.yape()` nunca se llamaba) ni enviaba `installments` — corregido.
- `issuer_id` tomado del default de `getPaymentMethods` en vez de `getIssuers()` — corregido.
- `binary_mode: true` forzaba rechazo inmediato en vez de dejar casos dudosos en revisión — removido.
- Validación de DNI de 8 dígitos exacta bloqueaba el documento de prueba genérico de MP (9 dígitos) — relajada solo en sandbox (detecta `TEST-` en la Public Key).
- `otros_metodos_pago_controller.py` (PagoEfectivo) tenía el mismo bug del 201≠aprobado y no mandaba `notification_url` — corregido, reusa el servicio singleton.
