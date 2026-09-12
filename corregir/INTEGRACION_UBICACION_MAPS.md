# Integración Google Maps (ubicación del cliente) — VidrioBras

Última actualización: 2026-08-11. Mapa interactivo en el comprobante de pago, 100% client-side (sin proxy backend a Google).

Archivos clave:
- `frontend/Reac/mi-proyecto/src/components/VENTA/MapaUbicacion.jsx` — mapa, GPS, autocompletado, geocoding directo/inverso.
- `frontend/Reac/mi-proyecto/src/components/VENTA/ModalFacturacion.jsx` — formulario de comprobante, integra `MapaUbicacion`, arma el payload y matchea el distrito.
- `backend/app/controllers/facturacion_controller.py` — `emitir_comprobante()`, inserta en `public.ubicacion`.
- `backend/app/services/facturacion_service.py` — arma el payload de APISPeru (aquí se ve qué dirección es del cliente y cuál de la empresa).

---

## 1. Qué se construyó

En el modal de "Generar comprobante" (`ModalFacturacion.jsx`), debajo del campo "Dirección completa", se agregó un mapa de Google (`MapaUbicacion.jsx`) donde el cliente puede fijar su ubicación de 3 formas:
1. **Escribiendo la dirección** en el input de siempre → autocompletado nativo de Google (dropdown de sugerencias) + geocodifica y mueve el pin.
2. **Click o arrastre del pin** directamente en el mapa → reverse geocoding rellena la dirección.
3. **Botón "Usar mi ubicación actual (GPS)"** → `navigator.geolocation` + reverse geocoding.

El formulario captura `direccion`, `referencia` (opcional), `latitud`, `longitud`, y esos 4 campos se guardan en la tabla `public.ubicacion` de Supabase (vinculada a `cliente_id`) cuando se emite el comprobante.

**Regla de negocio:** las entregas son solo en la provincia de Huancayo. Por eso:
- Provincia y Departamento quedaron **fijos** ("Huancayo" / "Junín"), ya no son dropdowns editables.
- El buscador de Google (autocompletado + geocoding) está **acotado a un bounding box de Huancayo** (`strictBounds: true` en el Autocomplete).
- El **Distrito** sí es seleccionable y se **autocompleta** con lo que detecta el mapa (ver sección 3).

---

## 2. Arquitectura (por qué quedó así)

### Todo el geocoding es client-side, no hay endpoint propio
Se intentó primero un proxy Flask (`/api/reverse-geocode`) para "proteger" la key, pero **no funciona**: la Maps Platform API Key quedó con restricción de HTTP referrer (necesaria para que la Maps JavaScript API funcione en el navegador), y las llamadas servidor-a-servidor (sin header `Referer`) son rechazadas por Google con `"API keys with referer restrictions cannot be used with this API"`. Por eso se eliminó ese endpoint y todo el geocoding (forward y reverse) se hace con `window.google.maps.Geocoder` / `google.maps.places.Autocomplete` directamente en el navegador — es el uso normal y soportado de la Maps JavaScript API.

### Dos direcciones distintas en el comprobante — no confundir
`facturacion_service.py` arma el payload de APISPeru con **dos bloques separados**:
- `payload["client"]["address"]` → dirección del **cliente que compra**. Viene de `form.direccion / provincia / distrito / ubigeo` (lo que llena el mapa).
- `payload["company"]["address"]` → dirección de **Vidriobras**, hardcodeada en el backend (`facturacion_service.py:140-147`), no depende del formulario.

Todo lo integrado en esta tarea es la dirección del **cliente**, para fines de entrega/comprobante — no toca la dirección fiscal de la empresa.

---

## 3. Autocompletado de Distrito (el detalle no obvio)

Google no siempre devuelve el distrito bajo el tipo `locality` de `address_components` — para zonas como Chilca o El Tambo suele venir como `sublocality` / `sublocality_level_1`, mientras que `locality` da el nombre genérico "Huancayo". Por eso `extractDistritoCandidatos()` en `MapaUbicacion.jsx` prueba, en orden: `sublocality_level_1` → `sublocality` → `locality` → `administrative_area_level_3`, y devuelve **todos los candidatos encontrados** (no solo el primero).

`ModalFacturacion.jsx` recibe esa lista (`distritoSugerido`) y prueba cada candidato (normalizado: mayúsculas, sin tildes) contra `distritosDisponibles` (la lista real de distritos de Huancayo que viene de `/api/ubigeos/obtener`) hasta encontrar coincidencia exacta. Si matchea, actualiza `form.distrito` y recalcula `form.ubigeo` con `resolverUbigeo()`.

---

## 4. Configuración necesaria (Google Cloud)

Proyecto: `Vidriobras-Web`. Requisitos, todos ya validados en producción:
- **APIs habilitadas**: Maps JavaScript API, Places API, Geocoding API.
- **Billing**: cuenta de facturación vinculada al proyecto y **activa** (no "Free Trial", no cerrada). $200 USD/mes de crédito gratis — normalmente cubre el uso real sin cobrar nada.
- **Restricción de la API key** (Credentials → la key → Application restrictions → Websites): debe incluir
  - `https://vidriobras.com/*`
  - `https://www.vidriobras.com/*`
  - `http://localhost:5173/*` (dev)

### `frontend/Reac/mi-proyecto/.env`
```
VITE_GOOGLE_MAPS_API_KEY=...
```
(también agregada en `.env.example` como placeholder)

El backend **no** necesita esta key — no hace llamadas a Google.

---

## 5. Base de datos

```sql
CREATE TABLE public.ubicacion (
  id_ubicacion UUID NOT NULL DEFAULT gen_random_uuid(),
  cliente_id UUID NULL,
  direccion VARCHAR(255) NULL,
  referencia VARCHAR(255) NULL,
  latitud NUMERIC(10, 8) NULL,
  longitud NUMERIC(11, 8) NULL,
  fecha_creacion TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT ubicacion_pkey PRIMARY KEY (id_ubicacion),
  CONSTRAINT ubicacion_cliente_id_fkey FOREIGN KEY (cliente_id) REFERENCES cliente (id_cliente) ON DELETE CASCADE
);
```

`emitir_comprobante()` en `facturacion_controller.py` inserta ahí solo si el payload trae `ubicacion.latitud` y `ubicacion.longitud` (no bloquea la emisión del comprobante si falla el insert — es best-effort, igual que el insert de `comprobante_electronico`). `cliente_id` sale de `localStorage.getItem('cliente_id')` en el frontend (seteado al login); si no hay sesión, se manda `null` (la columna lo permite).

---

## 6. Cosas a tener en cuenta a futuro

- Si se agrega otra región de entrega (fuera de Huancayo), hay que tocar `HUANCAYO_BOUNDS` en `MapaUbicacion.jsx` y volver a habilitar Provincia/Departamento como selects en `ModalFacturacion.jsx` (el código de esos dropdowns se quitó, no solo se ocultó).
- El componente `MapaUbicacion` es genérico y reutilizable — recibe `direccion/referencia/latitud/longitud/onChange/apiKey/inputRef`, no depende de nada específico de facturación. Se puede reusar en otro formulario que necesite ubicación.
- No hay límite de gasto automático en Maps Platform (Google lo quitó hace años); si se quiere evitar sorpresas, configurar **alertas de presupuesto** en Billing → Budgets & alerts.
