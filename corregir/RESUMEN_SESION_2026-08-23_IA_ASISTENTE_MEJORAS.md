# Resumen de Sesión — Asistente IA (api-ia): auditoría, migración a nube y rediseño del pipeline

## Proyecto
- Workspace: `corregir`
- Carpeta afectada: `api-ia/` (backend Flask del Asistente IA de VidrioBras) y
  `frontend/Reac/mi-proyecto/src/components/ADMINISTRACIÓN/AsistenteIA.jsx` (widget de chat).
- Fecha: 2026-08-23
- Contexto: el usuario pidió primero una auditoría completa de `api-ia`, luego
  reportó que el chat respondía lento, sin entender el contexto y con cosas
  innecesarias — tanto en local como en la nube. A partir de ahí la sesión
  escaló a: migrar a solo-nube, corregir el esquema de base de datos (estaba
  desalineado con la BD real), y rediseñar el pipeline de decisión completo
  para que la IA analice y decida la ruta en vez de usar listas de palabras
  clave hardcodeadas (pedido explícito del usuario).
- `api-ia` **no tiene repositorio git** (a diferencia de `backend/` y el
  frontend) y **no existe un `.env` real** en esta máquina — solo
  `.env.example`. Por eso este documento es el único registro persistente de
  qué cambió y por qué; no hay `git log` al que recurrir.

---

## 1. Auditoría inicial

Se revisó todo `api-ia/`: `main.py`, `app/__init__.py`, `app/config.py`,
`app/routes/ollama_routes.py`, `app/services/*.py`, archivos de deploy
(`deploy.sh`, `api-ia.service`, `nginx-api-vidriobras.conf`).

Hallazgos relevantes (algunos corregidos en esta sesión, ver secciones
siguientes):

- **Crítico**: `.env.example` tenía una API key real de Supabase
  (`service_role`, bypassa RLS) y de Tavily filtradas, en un archivo que
  normalmente sí se versiona. Se reemplazaron por placeholders. La key
  **no fue rotada** — sigue pendiente si el usuario quiere hacerlo.
- El whitelist de tablas/columnas en `supabase_service.py`
  (`TABLE_COLUMNS`) prevenía inyección SQL correctamente (usa el query
  builder de PostgREST, no SQL libre) — ese diseño se mantuvo.
- El sanitizador de datos sensibles (`_sanitize_sensitive_response`) tenía
  un bug: separaba campos por `"|"` pero el formateador del motor de
  plantillas (`query_catalog.py`) los separaba por `","`, así que la
  redacción de PK/documento/DNI no aplicaba correctamente en esa ruta.
  **No se llegó a corregir en profundidad** — quedó señalado, ver
  sección 8 (pendientes).

---

## 2. Primeras correcciones de calidad del chat (cuando aún era local+nube)

Antes de decidir ir 100% a la nube, se diagnosticaron 3 causas concretas de
respuestas lentas/raras (con el modelo local `tinyllama:1.1b` corriendo con
los defaults de `config.py`, ya que no había `.env` real):

- `OLLAMA_NUM_CTX=128` y `OLLAMA_NUM_PREDICT=80` — ventana de contexto y
  longitud de respuesta demasiado chicas; el propio system prompt + guardrails
  ya casi la llenaban. Subido a `1024` / `220`.
- Traducción ES→EN→modelo→EN→ES **siempre activa**, incluso con
  `use_cloud=true` — se perdía contexto y velocidad sin necesidad (Gemma en
  la nube entiende español nativo). Se hizo condicional a `not use_cloud`
  (más tarde, al ir 100% nube, se desactivó del todo — ver sección 3).
- `_finalize_response` en `ollama_routes.py` borraba palabras como
  "instrucciones" o "política" en *cualquier parte* del texto vía
  `re.sub`, rompiendo la gramática de respuestas legítimas. Se cambió a
  descartar la oración completa que contiene el patrón de fuga, no la
  palabra suelta, y se acotaron los patrones a frases más específicas.

---

## 3. Migración a Ollama Cloud (se quitó Ollama local del todo)

El usuario decidió usar solo Ollama Cloud (el local en el servidor
consumía demasiados recursos y era lento). Se eliminó **todo** el soporte
de Ollama local del código, no solo se dejó de usar:

- `app/services/ollama_service.py` — reescrito: sin `ollama.Client`, sin
  reintentos/keep_alive locales; `chat_with_ollama` siempre llama a Ollama
  Cloud vía `urllib` (ya existía ese camino, ahora es el único).
- `app/config.py` — se quitaron `OLLAMA_BASE_URL`, `OLLAMA_MODEL`,
  `OLLAMA_HEALTH_TIMEOUT`, `OLLAMA_REQUEST_RETRIES`,
  `OLLAMA_RETRY_DELAY_SEC`, `OLLAMA_KEEP_ALIVE`, `OLLAMA_NUM_THREADS`,
  `OLLAMA_NUM_GPU`, `OLLAMA_USE_CLOUD_BY_DEVICE`. `TRANSLATE_INPUT_TO_EN` /
  `TRANSLATE_OUTPUT_TO_ES` pasaron a `false` por defecto.
- `requirements.txt` — se quitó el paquete `ollama` (ya no se usa el SDK).
- `.env.example` — reescrito sin las variables locales.
- Se borró `OLLAMA_SERVICE_CONFIG.md` (documentaba el systemd service de
  Ollama local, ya obsoleto).
- **En el servidor**, el usuario corrió la desinstalación real de Ollama
  (`systemctl stop/disable ollama`, borrar el binario y
  `/usr/share/ollama`, `userdel`/`groupdel`) — confirmado en la sesión,
  sin errores relevantes.

En el frontend (`AsistenteIA.jsx`, `aiStreamService.js`): se quitó el
botón "Local ON / Nube ON" (`useCloud` state) y el badge "Conectado / Sin
conexión" (dependía de un campo `available` que además se había roto al
reescribir `get_ollama_status`; se corrigió y luego, a pedido del usuario,
se eliminó el badge entero porque ya no aplica el concepto de "conexión
local"). Cambios commiteados y pusheados al repo `FRONTEND`
(`jces-2020/FRONTEND`, rama `main`) — dispara un GitHub Action
"Deploy React App via SSH" automático.

---

## 4. Esquema de Supabase corregido (bug raíz de "usa la base vieja")

El usuario pasó el `CREATE TABLE` real de su Supabase. Comparado con
`TABLE_COLUMNS` en `supabase_service.py`, estaba desactualizado en puntos
importantes:

| Tabla | Antes (código) | Real |
|---|---|---|
| `venta` | columna `total`, sin `cliente_id`/`producto_id` | columna `monto`, sí tiene `cliente_id`, `producto_id`, `cantidad` |
| `registro_pago` | columnas `monto`, `cliente_id`, `metodo_pago_id` | columnas `total`, `documento` (sin `cliente_id`) |
| `carrito_compras` / `productos_carrito` | existían en el whitelist | **no existen** en la BD real |
| `presupuesto` | tenía `cliente_id` | no tiene `cliente_id` |

Se corrigió `TABLE_COLUMNS`, `FIELD_ALIASES`, `TABLE_ALIASES`,
`_default_metric_field_for_table`, `_is_numeric_field`, y se agregaron
`caja` y `monto_empresa` (no estaban mapeadas). Como el esquema que la IA
usa para planificar consultas sale de este mismo whitelist, esto corrigió
automáticamente el clasificador de intención, el extractor de variables y
el planner dinámico, no solo el código manual.

Se reescribieron 3 funciones que apuntaban a tablas/columnas inexistentes:

- `_get_top_sold_product` — usaba `productos_carrito` (no existe) →
  ahora usa `venta` (`producto_id` + `cantidad`).
- `_get_top_customers_by_payments` — usaba `registro_pago.cliente_id`
  (no existe) → ahora usa `venta` (`cliente_id` + `monto`).
- `_get_customer_purchase_summary` — encadenaba
  `registro_pago`→`carrito_compras`→`productos_carrito` (ninguna con esas
  columnas) → ahora usa `venta` directamente (mucho más simple).

---

## 5. Análisis ejecutivo de la empresa conectado

El usuario pidió que la IA pudiera analizar ventas/clientes/pagos/productos
y dar una conclusión/recomendación real. Se encontró que ya existía una
función bien diseñada para esto, `_build_db_executive_conclusion`
(prompt que pide JSON estricto: `estado_general`, `hallazgos`,
`recomendaciones`, `faltantes`), pero **nunca se llamaba desde ningún
lado** — código muerto. Se conectó al pipeline (ver sección 6).

También se enriqueció `_fallback_from_operational_tables` (el snapshot
compacto que alimenta el análisis) con: balance reciente
(ventas − gastos), cliente top, producto más vendido — todo en pocas
líneas para no gastar tokens de más, en vez de volcar tablas completas.

---

## 6. Rediseño del pipeline: la IA decide la ruta (pedido explícito del usuario)

Cita del usuario: *"la ia tiene que analizar la pregunta y respecto a eso
tomar una decisión, no tiene que tener respuestas determinadas, sí análisis
determinados pero no respuestas determinadas... primero revisa la
pregunta, luego toma una decisión si hacer una búsqueda o no, si hace una
búsqueda analiza otra vez y recién responde."*

Antes, `chat()`/`chat_stream()` en `ollama_routes.py` decidían la ruta
(BD interna / web / conversación normal) con ~150 líneas de listas de
palabras clave superpuestas (`_should_use_web_search`, `has_db_intent`,
`_is_company_related_query`, más funciones que se habían agregado en esta
misma sesión como `_is_company_profile_question` y
`_is_business_analysis_question`). Se reemplazó todo eso por:

1. **Una sola llamada IA** (`_plan_request_with_model`) que analiza la
   pregunta y devuelve JSON: `route` (`db_data` | `db_profile` | `web` |
   `normal` | `fuera_de_alcance`) + `scope` (`broad` | `specific`, solo
   aplica a `db_data`).
2. **Si la ruta implica buscar**, se ejecuta la búsqueda (Supabase o web)
   — eso es solo obtención de datos, no una respuesta.
3. **La IA vuelve a analizar con los datos encontrados** y recién ahí
   redacta la respuesta final (`_synthesize_db_answer_with_model`,
   `_build_db_executive_conclusion`, o `_synthesize_web_answer_with_model`
   según corresponda).

Todo esto vive ahora en una sola función compartida, `_run_pipeline`, que
usan tanto `/chat` como `/chat/stream` (antes tenían la misma lógica
duplicada dos veces). El archivo pasó de 1431 a ~1050 líneas al borrar el
código muerto y las heurísticas redundantes.

Las listas de palabras clave que quedan (`has_db_intent`,
`_should_use_web_search`, `_is_company_related_query`) **ya no deciden
nada por defecto** — son una red de seguridad que solo actúa si la IA
falla o está desconectada (`_decide_route`, rama `fallback`).
`REQUEST_PLANNER_ENABLED` pasó a `true` por defecto (antes `false`): la
IA como mecanismo principal es ahora el comportamiento estándar, no una
opción.

Costo de este cambio: **una llamada IA extra por mensaje** (la de decidir
la ruta — 100-120 tokens, temperatura 0, rápida) que antes no existía
siempre.

### 6.1 Por qué `scope: broad|specific` se agregó después

Al probar "deme un análisis de la empresa", el router elegía bien
`db_data`, pero el código igual intentaba primero el motor de consultas
puntuales (`get_business_answer`), que a veces engancha un dato irrelevante
en vez de reconocer que era un pedido amplio. Se le pidió a la misma
llamada IA que decide la ruta que también decida el alcance, sin pedir
nada nuevo al usuario: si es `broad`, va directo al panorama general +
`_build_db_executive_conclusion`; si es `specific`, usa el motor de
consultas puntuales como antes.

### 6.2 "Si no hay datos, que corrija en vez de repetir una frase fija"

El usuario notó que ante falta de datos la IA repetía siempre la misma
frase ("No hay datos suficientes en la consulta actual..."). Se cambió el
prompt de reintento (`_synthesize_db_answer_with_model`) y el campo
`faltantes` del informe ejecutivo para que, en vez de esa frase fija,
expliquen qué dato específico falta (período, cliente, producto, tabla) y
sugieran cómo reformular la pregunta.

---

## 7. Bug de typos en los detectores de "top" (producto más vendido)

Con la pregunta "dime el producto mas **ventido** en la empresa" (typo),
`_looks_like_top_sold_product_query` comparaba substrings exactos ("mas
vendido") y falló por el typo, así que la función correcta (agrupa por
`producto_id` sobre `venta`) nunca se ejecutó. La pregunta cayó en el
motor de IA genérico, que solo sabe sumar una columna completa sin
agrupar — devolvió un número suelto (total de todas las ventas, no del
producto top).

Se agregó `_fuzzy_word_in` (usa `difflib.SequenceMatcher`, stdlib, sin
dependencias nuevas) con tolerancia a errores de una letra
(`"ventido"` vs `"vendido"` → 85.7% de similitud, umbral 80%). Se aplicó a
`_looks_like_top_sold_product_query` y `_looks_like_top_customers_query`.

---

## 8. Pendiente / no resuelto en esta sesión

- **Rotar la `SUPABASE_SERVICE_KEY`** filtrada (sección 1) — el usuario no
  confirmó si quiere hacerlo.
- **Sanitizador de datos sensibles roto** para el formato del motor de
  plantillas (`query_catalog.py` separa campos por `,`, el sanitizador de
  `ollama_routes.py` separa por `|`) — señalado en la auditoría, no
  corregido en profundidad.
- El `.env` real del servidor necesita (confirmar que quedaron así tras
  las ediciones manuales del usuario):
  - `TRANSLATE_INPUT_TO_EN=false`, `TRANSLATE_OUTPUT_TO_ES=false`
  - `OLLAMA_CLOUD_API_KEY` / `OLLAMA_CLOUD_MODEL` configurados (ya no hay
    fallback local si faltan)
  - Sin ninguna de las variables `OLLAMA_*` locales que ya no se leen
    (no rompen nada si quedan, pero son basura)
- No se probó end-to-end contra el Supabase real ni contra Ollama Cloud
  desde esta sesión (sin acceso al servidor) — las correcciones se
  verificaron con `python -m py_compile` y simulaciones aisladas de la
  lógica de matching, no con una ejecución real del servidor.

---

## 9. Checklist de despliegue

1. `git push` del frontend si quedó algún commit local sin subir
   (dispara el deploy automático por GitHub Actions).
2. Copiar al servidor los archivos modificados de `api-ia/`:
   `app/config.py`, `app/routes/ollama_routes.py`,
   `app/services/ollama_service.py`, `app/services/supabase_service.py`,
   `requirements.txt`, `.env.example`.
3. En el servidor: `pip install -r requirements.txt` (por si cambió algo
   — se quitó `ollama`), revisar que `.env` tenga `TRANSLATE_*=false` y
   las credenciales de Ollama Cloud.
4. `sudo systemctl restart api-ia` (o `api-ia.service`).
5. Probar en el chat: una pregunta de identidad ("qué hace la empresa"),
   una de análisis amplio ("cómo va la empresa"/"qué debemos mejorar"),
   una puntual con typo ("producto mas ventido"), y confirmar que el
   frontend ya no muestra el botón Local/Nube ni el badge de conexión.
