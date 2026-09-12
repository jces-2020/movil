Calidad de integración
La medición es un proceso que certifica el nivel de seguridad y experiencia de una integración. Una calidad ideal asegura una mayor tasa de aprobación de pagos. Saber más

Medir de nuevo
39
de 100

Identificamos pendientes en tu integración
Realice las otras acciones recomendadas y aumente la calidad de su integración.
Necesitas al menos 73 puntos para aprobar.

Última medición el 07/08/2026 14:00:48 con Payment ID productivo 172584631460.
Aprobación de pagos
7 acción pendiente

Acción obligatoria
Identificador del dispositivo
Asegúrate de enviar el ID del dispositivo. En Checkout Pro y en integraciones que utilizan el SDK de JS v2 de Mercado Pago, esta funcionalidad ya se encuentra implementada de forma transparente.

Acción recomendada
Acción recomendada
Description del item
Envíanos el campo items.description en el request de la sección "Payments" para mejorar la tasa de aprobación. Esta información nos permite optimizar la validación de seguridad de los pagos y con esto, disminuir las probabilidades de rechazos por parte de nuestro motor de prevención de fraude.

Acción recomendada
Acción recomendada
Acción recomendada
Acción recomendada
Acción obligatoria
Email del comprador
Envíanos el campo payer.email en el request de la sección "Payments" para mejorar la tasa de aprobación. Esta información nos permite optimizar la validación de seguridad de los pagos y con esto, disminuir las probabilidades de rechazos por parte de nuestro motor de prevención de fraude.

Acción recomendada
Acción recomendada
Apellido del comprador
Envíanos el campo payer.last_name en el request de la sección "Payments" para mejorar la tasa de aprobación. Esta información nos permite optimizar la validación de seguridad de los pagos y con esto, disminuir las probabilidades de rechazos por parte de nuestro motor de prevención de fraude.

Acción recomendada
Código del emisor del medio de pago
Envíanos el campo issuer_id correspondiente al medio de pago seleccionado para evitar errores al procesar el pago.

Buenas prácticas
No impacta en la puntuación
Dirección del comprador
Si cuentas con esta información, envíanos el dato en el campo payer.address en el request de la sección "Payments" para mejorar la tasa de aprobación. Cuanto más completa sea la información en el objeto "payer" más optima será la validación de seguridad de los pagos y con esto, disminuirán las probabilidades de rechazos por parte de nuestro motor de prevención de fraude.

Buenas prácticas
No impacta en la puntuación
Buenas prácticas
No impacta en la puntuación
Buenas prácticas
No impacta en la puntuación
Conciliación financiera
Escalabilidad
1 acción pendiente

Acción obligatoria
SDK de frontend
Instala la SDK MercadoPago.js V2 para simplificar e interactuar de forma segura con nuestras APIs.

Acción recomendada
SDK de backend
Utiliza nuestras SDKs de Backend y obten las funcionalidades server-side de nuestras soluciones.

Experiencia de compra
1 acción pendiente

Acción recomendada
Descripción-Resumen de tarjeta
Envíanos el campo statement_descriptor en el request de la sección “Payments” para disminuir las probabilidades de desconocimientos o contra cargos.

Buenas prácticas
No impacta en la puntuación
Respuesta binaria
Envíanos el campo "binary_mode"=true en el request de la prefrencia, si tu negocio requiere que la aprobación del pago sea instántanea.

Buenas prácticas
No impacta en la puntuación
Reserva de fondos
Para realizar una autorización de reserva, envía el campo "capture"=false en el request del Pago.

Buenas prácticas
No impacta en la puntuación
Logos oficiales de Mercado Pago
Muestra el Logo de Mercado Pago en tu sitio, para brindar más confianza en el comprador y mejorar la intención de pago online.

Buenas prácticas
No impacta en la puntuación
Mensajes de respuesta
Asegúrate de darle al pagador información clara sobre el resultado del proceso de pago. Esto aumentará la conversión y la satisfacción del usuario

Buenas prácticas
No impacta en la puntuación
Identificador del cliente
Cuando crees un pago con un token de tarjeta generado desde un card_id previamente guardado, asegurate de enviar el ID del cliente en el campo payer.id de la petición de creación de pago

Seguridad
3 acción pendiente

Acción obligatoria
Certificados SSL
Implementa certificado SSL no autofirmado en tu sitio.

Acción obligatoria
Certificados TLS
Implementa certificados TLS 1.2 o superior en tu sitio y servidores.

Acción obligatoria
Formulario de Tarjetas-PCI Compliance
Toma los datos de tarjeta utilizando el SDK de JS de Mercado Pago, a través de card form o métodos core, utilizando secure fields. Los datos de la tarjeta no pueden viajar ni ser guardados en tu servidor.