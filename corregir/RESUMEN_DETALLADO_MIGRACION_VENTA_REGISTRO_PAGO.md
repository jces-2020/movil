# Resumen Detallado de Cambios

## Proyecto
- Workspace: `corregir`
- Fecha de elaboración: 2026-07-18
- Alcance principal: Migración funcional de flujo de compra desde `productos_carrito` hacia `venta`, normalización de `registro_pago`, y estabilización del Panel Cliente.

---

## 1. Objetivo General de la Intervención

Se ejecutó una migración progresiva para que el modelo transaccional principal sea `venta` y no `productos_carrito`, manteniendo continuidad operativa del frontend y de los endpoints existentes. Además, se reestructuró el flujo de comprobantes para que el registro definitivo de pago se consolide al momento de generar el comprobante electrónico (PDF), guardando primero el archivo en Storage y luego persistiendo la URL en base de datos.

---

## 2. Problemas Detectados al Inicio

1. Dependencias activas a columnas antiguas que ya no existen en el esquema nuevo.
- Ejemplos: `carrito_compras.cliente_id`, `registro_pago.cliente_id`, `registro_pago.monto`.

2. Flujo de comprobantes no determinístico.
- Se observaban filas sin URL en `registro_pago.documento`.
- Existía comportamiento de actualización/reemplazo de registros previos que provocaba pérdida de historial visible.

3. Panel Cliente con inconsistencias.
- Barras de progreso mostrando pedido y servicio a la vez en escenarios donde no correspondía.
- Endpoint de gráfico con respuestas 400 por consultas a campos obsoletos.
- Listado de comprobantes ocultando registros por lógica de consolidación por fecha+monto.

4. Divergencia entre emisión y persistencia.
- Parte del flujo registraba pago antes de comprobante, generando desalineación de fuente de verdad.

---

## 3. Decisiones de Arquitectura Aplicadas

1. `venta` como fuente primaria de relación cliente-carrito-pago.
2. `registro_pago` como tabla de comprobante/pago consolidado (fecha, total, documento, caja).
3. Emisión inmutable de comprobantes:
- Cada comprobante generado crea un nuevo `registro_pago`.
- No se sobreescriben comprobantes previos.
4. Enlace de ventas pendientes por `venta.registro_pago_id` una vez creado el comprobante.
5. Separación de seguimiento (pedido/servicio) mediante `tipo_venta_id`.

---

## 4. Cambios en Base de Datos (Lógico-Funcionales)

## 4.1 Tabla `venta`
- Pasa a concentrar el detalle transaccional por item.
- Campos utilizados en flujo: `id_venta`, `cliente_id`, `producto_id`, `carrito_id`, `cantidad`, `monto`, `metodo`, `fecha_venta`, `tipo_venta_id`, `registro_pago_id`.

## 4.2 Tabla `cortes`
- Se vincula por `venta_id` para mantener trazabilidad por línea de venta.

## 4.3 Tabla `notificacion`
- Se prioriza vínculo por `venta_id` en flujos de entrega/seguimiento, evitando dependencia a `id_cliente` directo para resolver contexto operativo.

## 4.4 Tabla `registro_pago`
- Se normaliza para persistir datos definitivos del comprobante:
  - `fecha`
  - `total`
  - `documento` (URL pública del PDF)
  - `caja_id` (cuando aplica)
- Se eliminan dependencias funcionales a columnas antiguas como `cliente_id` o `monto` en consultas nuevas.

---

## 5. Flujo Nuevo de Comprobante (Definitivo)

Orden aplicado:

1. Se genera el PDF del comprobante (boleta/factura).
2. Se sube al bucket de Storage `COMPROBANTE`.
- Carpetas: `BOLETAS` o `FACTURAS`.
- Se forzó uso en mayúsculas para consistencia.
3. Se obtiene URL pública del archivo subido.
4. Se inserta un nuevo registro en `registro_pago` con:
- `fecha`
- `total`
- `documento` (URL)
5. Se enlazan ventas pendientes (`venta.registro_pago_id IS NULL`) al nuevo `id_registro`.

Regla clave:
- No se actualiza un comprobante ya existente para evitar colisiones y pérdida de historial.

---

## 6. Ajustes Relevantes por Módulo

## 6.1 Pagos / Confirmación de compra
- Se migró el guardado de líneas al esquema basado en `venta`.
- Se dejó explícito que `registro_pago` se persiste al generar comprobante y no en el paso previo de confirmación de pago.

## 6.2 Servicio de comprobantes (`registro_pago_comprobante_service`)
- Robustecimiento de upload a Storage:
  - intento principal con configuración de upsert;
  - fallback con nombre único para evitar colisiones.
- Normalización de bucket/carpeta en mayúsculas.
- Persistencia inmutable de comprobantes (insert por emisión).
- Enlace posterior de ventas pendientes al nuevo registro.

## 6.3 Listado de comprobantes (`registro_pago_comprobante_controller`)
- Consulta por ventas del cliente logueado para obtener `registro_pago_id`.
- Lectura de `registro_pago` por IDs vinculados.
- Eliminación de consolidación agresiva por firma fecha+monto para no ocultar registros válidos.
- Soporte de URL de documento en campos compatibles para frontend.

## 6.4 Gráfico de actividad de compras (`cliente_grafico_service`)
- Fuente principal corregida a `registro_pago` (vía `venta.registro_pago_id`).
- Se eliminó consulta a campos no vigentes que generaban 400.

## 6.5 Barra de progreso
- Segmentación de pedido y servicio mediante `tipo_venta_id` para evitar doble visualización no deseada.

## 6.6 Facturación electrónica (`facturacion_service`)
- Normalización de dirección del cliente en payload (direccion/provincia/departamento/distrito/ubigeo).
- Ajuste de `fechaEmision` con zona horaria de Perú (UTC-5).

---

## 7. Resultado Funcional Esperado

1. Cada emisión de comprobante queda como registro independiente en `registro_pago`.
2. El PDF queda en Storage y su URL en `registro_pago.documento`.
3. El panel muestra todos los comprobantes vinculados al cliente, sin perder filas por montos repetidos.
4. El gráfico de compras se alimenta de `registro_pago.total` y `registro_pago.fecha`.
5. La barra de progreso no mezcla servicio con pedido cuando no corresponde.

---

## 8. Causa Raíz del Caso de "faltan comprobantes"

Se detectó que el comportamiento de actualización de registros previos podía sobrescribir/colisionar información, especialmente en escenarios de montos similares o mismo día. Esto se corrigió con política de inserción inmutable por comprobante emitido.

---

## 9. Validaciones Recomendadas en Producción

1. Emitir 3 comprobantes consecutivos (incluyendo montos iguales).
- Esperado: 3 filas nuevas en `registro_pago`.

2. Verificar Storage:
- Esperado: 3 archivos (en `COMPROBANTE/BOLETAS` o `COMPROBANTE/FACTURAS`).

3. Verificar URL persistida:
- Esperado: cada fila de `registro_pago` con `documento` no nulo.

4. Revisar Panel Cliente:
- Comprobantes visibles por separado.
- Ícono PDF habilitado en cada fila con URL.
- Gráfico sin error 400.

---

## 10. Estado Final

- Migración funcional estabilizada sobre `venta` + `registro_pago`.
- Flujo de comprobante alineado a la secuencia correcta:
  - PDF -> Storage -> URL -> Inserción en `registro_pago` -> Enlace de ventas pendientes.
- Se minimizó riesgo de pérdida de historial por actualizaciones sobre registros antiguos.

---

## 11. Nota sobre datos históricos

Si existen filas históricas con `documento = NULL`, esas filas no tendrán ícono PDF hasta una reparación puntual de datos. Esto no afecta comprobantes nuevos emitidos con el flujo corregido.
