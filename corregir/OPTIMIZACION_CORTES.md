# Optimización de Cortes — contexto, qué se hizo y camino hacia una IA propia

Documento de referencia del motor de optimización de cortes (vidrio y aluminio),
separado de `FLUJO_ENTREGA.md` porque ese cubre el recorrido completo de una
entrega (compra → notificación → cortes) y este se enfoca solo en el **algoritmo
de corte** en sí: cómo funciona hoy, qué problemas tenía, qué se corrigió, y
cómo evolucionarlo hacia un sistema que aprenda de sus propias optimizaciones.

## 1. Contexto: dónde vive esto

El sistema tiene tres capas:

```
Frontend (React)                Backend Flask (gateway)         backend-optimizacion (FastAPI)
Productos.jsx                   optimizacion_cortes_controller  optimization_routes.py
  - selector Orientación   -->    .py                     -->     guillotine_service.py
  - selector Prioridad            optimizacion_cortes_             (motor real, sin BD)
  - selector Plancha              service.py (gateway HTTP)
  - dibuja el SVG de cada
    plancha con los cortes
```

- El **frontend** (`Productos.jsx`, dentro de `OBRAS/Entrega.jsx`) junta las
  piezas pedidas, arma el request y dibuja el resultado (diagrama de plancha
  con cada corte, retazos, eficiencia).
- El **backend Flask** (`backend/app/controllers/optimizacion_cortes_controller.py`
  + `optimizacion_cortes_service.py`) es solo un *gateway*: recibe el POST del
  navegador, reenvía server-to-server al microservicio de optimización, y
  devuelve la respuesta tal cual (no toca la base de datos ni el algoritmo).
- El **motor real** vive en `backend-optimizacion/app/services/guillotine_service.py`
  (vidrio, nesting 2D por guillotina) y `bar_packing_service.py` (aluminio,
  First-Fit Decreasing 1D). Es puro cálculo: recibe `{ancho, alto, cantidad}`
  por pieza + dimensiones de plancha, devuelve el layout.

## 2. Qué encontramos y qué se corrigió

### 2.1 Se rompía (colgaba) con lotes grandes
Al mandar 35 cortes el optimizador se colgaba. Causa: la búsqueda con
"lookahead" (mirar 1-2 movimientos adelante antes de decidir dónde poner cada
pieza) clona (`deepcopy`) el árbol completo de la plancha en cada evaluación,
y lo hacía de forma anidada — el costo crece exponencial con la cantidad de
piezas. Se acotó a lotes chicos (`LIMITE_BUSQUEDA_CLONADA`, hoy en 6 piezas);
por encima de eso se usa búsqueda clásica multi-heurística, mucho más barata.

### 2.2 Seguía lento incluso ya acotado
Dos cuellos de botella más, encontrados con profiling real (`cProfile`):

- El "potencial" del beam search (cuántas piezas pendientes siguen entrando
  después de cada movimiento candidato) se evaluaba contra **todas** las
  piezas pendientes en cada candidato — costo `O(n²)`. Se acotó a una muestra
  de las 6 piezas más grandes/difíciles (`MUESTRA_POTENCIAL`/`MUESTRA_LOOKAHEAD`).
- La inserción clásica (`insertar()`) escanea una grilla de posiciones
  candidatas que crece cuadráticamente con lo ya colocado — inviable con
  30-40+ piezas cabiendo en una sola plancha. Se agregó `insertar_rapido()`,
  que en cambio recorre el árbol de nodos guillotina (`O(nodos activos)`,
  mucho más barato), activado automáticamente cuando el lote supera 30 piezas.

Con esto: 800 piezas en menos de 1 segundo, sin colgarse, en cualquier
combinación de opciones.

### 2.3 Retazos siempre vacíos
El campo `retazos` que devolvía el motor estaba siempre en `[]`. Se implementó
`calcular_retazos()`: descompone el espacio libre real (a partir de las piezas
ya colocadas, no del árbol de nodos que podía sobreestimar espacio) con un
algoritmo de "mayor rectángulo libre" (histograma + pila, el mismo truco que
"maximal rectangle in histogram"), y clasifica cada fragmento como **retazo**
(reutilizable, ≥15cm de lado y ≥300cm² de área) o **merma** (desperdicio de
corte, por debajo de eso).

### 2.4 Selectores de orientación/prioridad no hacían nada
Se agregaron selectores en el frontend (Orientación, Prioridad) pero no
cambiaban el resultado. Causa real: `orientacion` solo alimentaba
`split_policy`, que únicamente usa el árbol de nodos guillotina interno —
**nunca** consultado por las funciones que realmente deciden dónde poner cada
pieza (`opciones_para_pieza`, `calcular_score`). Se hizo que los pesos de
scoring (`peso_x`/`peso_y`, coeficientes de grilla y de nodos) dependan de
verdad de la orientación elegida, y que el modo "auto" pruebe ambos sesgos
(horizontal/vertical) y se quede con el que realmente coloca mejor.

### 2.5 Comparación directa contra "Optimik" (competidor)
Con el mismo dataset de 13 piezas, Optimik colocaba 11 piezas en la primera
plancha; nosotros solo 10. Dos causas compuestas:

- `split_policy` es **no-op** para la inserción clásica por grilla
  (`insertar()`) — nunca la consulta. Variarlo 5 veces era 5x de trabajo por
  cero cambio de resultado.
- Para lotes de más de 12 piezas, se truncaban las 8 heurísticas de orden a
  solo 5 — y la heurística descartada (`rectangulos_altos`) era justo la que
  encontraba el acomodo de 11 piezas.

Se liberó ese 5x (dejando de variar `split_policy` donde no sirve) para correr
las 8 heurísticas completas hasta 30 piezas por plancha. Resultado: acomodo de
11+2 piezas, igualando a Optimik, sin regresión de performance (verificado
hasta 800 piezas).

### 2.6 Plancha girada (vertical vs horizontal)
Optimik mostraba la plancha cargada en vertical; nosotros siempre en
horizontal. Se agregó el parámetro `rotar_plancha` (`auto`/`si`/`no`):
"auto" corre el trabajo completo en ambos sentidos (normal y girada 90°) y se
queda con el que usa menos planchas totales — barato, porque correrlo dos
veces sigue siendo rápido (verificado con 200 piezas en <1s con ambas
variantes). El frontend ahora dibuja el diagrama con las dimensiones que
realmente ganaron, no con las fijas del producto.

### 2.7 El selector "aprovechar / no aprovechar sobrante" no cambiaba nada
Bug real en la comparación de candidatos: tanto el loop de heurísticas
clásicas como el del beam search solo comparaban `score[0]` (cantidad de
piezas) para decidir si un resultado nuevo reemplazaba al mejor hasta el
momento — nunca miraban el resto de la tupla, que es justo donde vive el
criterio de "objetivo" (mayor área vs. retazo más grande). Cuando dos
heurísticas empataban en piezas colocadas, siempre ganaba la primera que se
probaba, sin importar qué objetivo hubiera elegido el usuario. Se corrigió
para comparar la tupla completa.

Aun así, para un dataset dado, muchas veces la búsqueda por heurísticas de
orden solo encuentra **un único** arreglo que llega al máximo de piezas — no
hay empate que romper, así que el selector no tiene alternativas reales entre
las que elegir. Se agregó una **búsqueda de intercambio** (`_mejorar_con_intercambios`):
por cada pieza que quedó pendiente, prueba sacar una pieza ya colocada y
forzar la entrada de la pendiente en su lugar, reconstruyendo la plancha. Si
el resultado coloca la misma cantidad de piezas (o más) pero reparte distinto
el sobrante, le da al objetivo elegido una variante real para comparar.
Acotado a un puñado de intentos (10-30 según el costo de cada intento) para no
impactar performance — verificado sin regresión hasta 800 piezas y 0 errores
de geometría (overlaps/límites) en 40 pruebas aleatorias.

## 3. Cómo funciona el motor hoy (resumen técnico)

Por cada plancha nueva, con las piezas que faltan colocar:

1. **Piezas ≤ 6**: búsqueda exhaustiva por subconjuntos + beam search +
   lookahead a 2 pasos (clona el árbol completo, solo viable en lotes chicos).
2. **Piezas ≤ 30**: 8 heurísticas de orden distintas (por área, por alto, por
   ancho, por lado largo/corto, por perímetro, por proporción alto/ancho o
   ancho/alto) × inserción clásica en grilla (`insertar()`, mira todas las
   posiciones x/y candidatas). Sin variar `split_policy` porque no le afecta.
3. **Piezas > 30**: mismas heurísticas de orden (acotadas a 2-3 según el
   tamaño) × `insertar_rapido()` (recorre el árbol de nodos guillotina,
   barato) × hasta 2 `split_policy` (ahí sí influye).
4. Si quedaron piezas pendientes: búsqueda de intercambio 1x1 sobre el mejor
   resultado encontrado, buscando variantes que reparten distinto el sobrante.
5. Con `orientacion="auto"`: todo lo anterior se corre 2 veces (sesgo
   horizontal y vertical) y se queda con el mejor.
6. Con `rotar_plancha="auto"`: todo el punto 5 se corre 2 veces más (plancha
   normal y girada 90°) y se queda con el mejor.
7. Se repite plancha por plancha hasta colocar todas las piezas o agotar
   estrategias.

Cada resultado se puntúa con `_score_plan(objetivo)`:
- `"eficiencia"` / `"menos_planchas"` → `(piezas_colocadas, área_ocupada, -pendientes, -nodos)`.
- `"retazo_util"` → `(piezas_colocadas, área_del_mayor_retazo, área_ocupada, -pendientes, -nodos)`.

En los dos casos, la cantidad de piezas colocadas es **siempre** el primer
criterio — ningún objetivo sacrifica piezas por dejar un retazo lindo; solo
cambia cómo se reparte el sobrante cuando hay empate.

## 4. Hacia una IA propia con aprendizaje no supervisado

La idea: en vez de que cada optimización arranque de cero probando 8+
heurísticas por plancha, usar el **historial de optimizaciones reales** que
ya genera el sistema para aprender patrones — sin necesidad de etiquetar nada
a mano (no supervisado), porque no tenemos una "respuesta correcta" objetiva
para cada layout, solo resultados que se pueden comparar entre sí.

### 4.1 Qué hace falta primero: loggear cada optimización

Hoy cada corrida ya devuelve toda la información necesaria (`estrategia` por
plancha, `eficiencia`, `retazos`, `orientacion_usada`, `objetivo_usado`,
`plancha_rotada`), pero no se persiste. Paso 0 obligatorio: guardar cada
corrida en una tabla nueva, por ejemplo `optimizaciones_log`:

```sql
create table optimizaciones_log (
  id uuid primary key default gen_random_uuid(),
  fecha timestamptz default now(),
  plancha_ancho numeric, plancha_alto numeric,
  piezas jsonb,              -- [{ancho, alto, cantidad}, ...] tal cual se pidió
  orientacion text, objetivo text, rotar_plancha text,
  total_planchas int,
  eficiencia_global numeric,
  estrategia_por_plancha jsonb,  -- ["area/auto", "rectangulos_altos/auto+swap", ...]
  tiempo_calculo_ms int
);
```

Sin esto no hay con qué entrenar nada — es la base de todo lo que sigue.

### 4.2 Featurización: convertir cada trabajo en un vector

Para poder agrupar/comparar trabajos hace falta un vector de features fijo
por optimización, por ejemplo:

- cantidad de piezas, cantidad de piezas únicas (tipos distintos)
- media/desvío/min/max de área de pieza, y de proporción ancho:alto
- `área_total_piezas / área_plancha` (qué tan "apretado" es el lote)
- % de piezas que son cuadradas vs. muy alargadas
- dimensiones de la plancha (algunos clientes solo usan 1-2 tamaños fijos)

### 4.3 Clustering para descubrir "arquetipos" de trabajo

Con esos vectores, un `k-means` o clustering jerárquico agrupa trabajos
parecidos (ej.: "lotes de piezas chicas y parejas" vs. "pocas piezas grandes y
alargadas" vs. "mezcla heterogénea"). Por cada cluster, mirar qué estrategia
(`estrategia_por_plancha`) ganó más seguido en el historial real. Esto da un
**prior barato**: en vez de correr las 8 heurísticas siempre, para un trabajo
nuevo primero se calcula su cluster más cercano y se prueban primero las 2-3
heurísticas que más ganan ahí — most of the benefit del search completo, a
una fracción del costo. Esto es puramente no supervisado (no hay etiqueta
"correcta", solo agrupamos por similitud y miramos qué tendió a ganar).

### 4.4 Detección de anomalías: marcar optimizaciones flojas

Un `Isolation Forest` o `One-Class SVM` entrenado sobre `eficiencia_global`
por cluster puede marcar corridas que salieron muy por debajo de lo esperado
para ese tipo de trabajo (ej. algo se coló y el algoritmo no encontró el
acomodo típico). Sirve como alerta automática ("esta optimización rindió peor
de lo normal para este tipo de pedido, revisar") sin que nadie tenga que
definir a mano qué es "malo".

### 4.5 Embeddings + búsqueda por similitud (memoria de casos)

A más largo plazo: entrenar un autoencoder simple sobre una representación
tipo imagen de cada plancha resuelta (una grilla binaria: ocupado/libre, o
con el id de pieza por celda) para aprender un embedding compacto de "cómo se
ve" un layout eficiente. Con eso, ante un pedido nuevo parecido a uno ya
resuelto (mismo cliente, medidas repetidas — pasa seguido con vidrio espejo,
por ejemplo), se puede buscar el caso más cercano en el historial por
distancia de embedding y arrancar la búsqueda desde ese acomodo conocido en
vez de desde cero (calentamiento / warm start), en lugar de recorrer las 8
heurísticas siempre desde cero.

### 4.6 Orden sugerido para implementar esto

1. Loggear (`optimizaciones_log`) — sin esto no hay nada que aprender.
2. Juntar unas semanas de datos reales de uso.
3. Featurización + clustering (4.3) — es lo más barato y el que más impacto
   tiene en velocidad para lotes grandes.
4. Detección de anomalías (4.4) — reutiliza el mismo clustering, casi gratis.
5. Embeddings/case-based (4.5) — solo si el volumen de pedidos repetidos lo
   justifica (clientes con medidas de plancha fijas y pedidos parecidos).

Ninguno de estos pasos reemplaza el motor geométrico actual (`guillotine_service.py`) —
lo complementan: le dicen por dónde empezar a buscar, no calculan la
geometría por él. El cálculo exacto (que ninguna pieza se superponga, que
entre en la plancha) siempre lo sigue haciendo el optimizador determinístico
que ya tenemos.
