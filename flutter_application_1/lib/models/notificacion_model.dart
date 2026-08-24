// models/notificacion_model.dart
// Modelo que representa una notificación de servicio de la tabla `notificacion`

import 'dart:convert';

final RegExp _kUuidRegExp = RegExp(
  r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}',
);

class NotificacionModel {
  final String idNotificacion;
  final String? nombre;
  final String? descripcion;
  final String? tipo;
  final String? estadoNotificacionId;
  final String? estadoNombre;
  final String? idCliente;
  final DateTime? fecha;

  const NotificacionModel({
    required this.idNotificacion,
    this.nombre,
    this.descripcion,
    this.tipo,
    this.estadoNotificacionId,
    this.estadoNombre,
    this.idCliente,
    this.fecha,
  });

  static DateTime? _parseFecha(dynamic value) {
    if (value == null) return null;
    final text = value.toString().trim();
    if (text.isEmpty) return null;
    return DateTime.tryParse(text);
  }

  factory NotificacionModel.fromJson(Map<String, dynamic> json) {
    return NotificacionModel(
      idNotificacion:      json['id_notificacion']?.toString() ?? '',
      nombre:              json['nombre']?.toString(),
      descripcion:         json['descripcion']?.toString(),
      tipo:                json['tipo']?.toString(),
      estadoNotificacionId: json['estado_notificacion_id']?.toString(),
      estadoNombre:        json['estado_nombre']?.toString(),
      idCliente:           json['id_cliente']?.toString(),
      fecha: _parseFecha(
        json['fecha'] ?? json['created_at'] ?? json['fecha_creacion'],
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'id_notificacion':        idNotificacion,
        'nombre':                 nombre,
        'descripcion':            descripcion,
        'tipo':                   tipo,
        'estado_notificacion_id': estadoNotificacionId,
        'estado_nombre':          estadoNombre,
        'id_cliente':             idCliente,
        'fecha':                  fecha?.toIso8601String(),
      };

  /// Texto de estado listo para mostrar en la UI.
  String get estadoLegible => (estadoNombre ?? '').trim().isEmpty
      ? 'Pendiente'
      : estadoNombre!.trim();

  /// 'entrega' | 'servicio' | 'desconocido'
  String get tipoNormalizado {
    final t = (tipo ?? '').trim().toLowerCase();
    if (t.contains('entreg')) return 'entrega';
    if (t.contains('servic')) return 'servicio';
    return 'desconocido';
  }

  /// Texto legible de la descripción: algunas notificaciones guardan un
  /// JSON crudo (metadata interna) en vez de texto — acá se extrae la parte
  /// legible y se quitan ids/uuids técnicos que no le sirven al usuario.
  String get descripcionLegible {
    var texto = (descripcion ?? '').trim();
    if (texto.isEmpty) return 'Sin detalle';

    if (texto.startsWith('{')) {
      try {
        final json = jsonDecode(texto);
        if (json is Map) {
          texto = (json['texto'] ?? json['descripcion'] ?? '').toString();
        }
      } catch (_) {
        // No era JSON válido: se sigue con el texto original.
      }
    }

    texto = texto.replaceAll(RegExp(r'\(Carrito:.*?\)'), '');
    texto = texto.replaceAll(_kUuidRegExp, '');
    texto = texto.replaceAll(RegExp(r'\s{2,}'), ' ').trim();

    return texto.isEmpty ? 'Sin detalle' : texto;
  }

  /// UUID del carrito asociado, si la descripción lo trae (entregas).
  String? get carritoId {
    final texto = descripcion ?? '';
    final match = RegExp(
      '[Cc]arrito[^0-9a-fA-F]*(${_kUuidRegExp.pattern})',
    ).firstMatch(texto);
    return match?.group(1);
  }

  /// ID del primer presupuesto asociado, si la descripción lo trae (servicios).
  String? get presupuestoId {
    final texto = (descripcion ?? '').trim();
    if (!texto.startsWith('{')) return null;
    try {
      final json = jsonDecode(texto);
      if (json is Map && json['presupuesto_ids'] is List) {
        final lista = json['presupuesto_ids'] as List;
        if (lista.isNotEmpty) return lista.first.toString();
      }
    } catch (_) {}
    return null;
  }

  NotificacionModel copyWith({
    String? idNotificacion,
    String? nombre,
    String? descripcion,
    String? tipo,
    String? estadoNotificacionId,
    String? estadoNombre,
    String? idCliente,
    DateTime? fecha,
  }) {
    return NotificacionModel(
      idNotificacion:      idNotificacion      ?? this.idNotificacion,
      nombre:              nombre              ?? this.nombre,
      descripcion:         descripcion         ?? this.descripcion,
      tipo:                tipo                ?? this.tipo,
      estadoNotificacionId: estadoNotificacionId ?? this.estadoNotificacionId,
      estadoNombre:        estadoNombre        ?? this.estadoNombre,
      idCliente:           idCliente           ?? this.idCliente,
      fecha:               fecha               ?? this.fecha,
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Modelo del evento Pusher de notificaciones
// ─────────────────────────────────────────────────────────────

/// Tipos de acciones que puede traer un evento Pusher de notificaciones
enum AccionNotificacion {
  nuevoServicio,
  estadoActualizado,
  desconocida,
}

class NotificacionPusherEvento {
  final AccionNotificacion accion;
  final String tipo;         // 'notificacion_creada' | 'notificacion_actualizada'
  final String mensaje;
  final String? nombre;
  final String? descripcion;
  final String? tipoServicio;
  final String? cliente;
  final String? estado;
  final String? idNotificacion;
  final String? timestamp;

  const NotificacionPusherEvento({
    required this.accion,
    required this.tipo,
    required this.mensaje,
    this.nombre,
    this.descripcion,
    this.tipoServicio,
    this.cliente,
    this.estado,
    this.idNotificacion,
    this.timestamp,
  });

  factory NotificacionPusherEvento.fromJson(Map<String, dynamic> json) {
    final tipoStr = json['tipo']?.toString() ?? '';
    AccionNotificacion accion;

    switch (tipoStr) {
      case 'notificacion_creada':
        accion = AccionNotificacion.nuevoServicio;
        break;
      case 'notificacion_actualizada':
        accion = AccionNotificacion.estadoActualizado;
        break;
      default:
        accion = AccionNotificacion.desconocida;
    }

    return NotificacionPusherEvento(
      accion:          accion,
      tipo:            tipoStr,
      mensaje:         json['mensaje']?.toString() ?? 'Nueva notificación',
      nombre:          json['nombre']?.toString(),
      descripcion:     json['descripcion']?.toString(),
      tipoServicio:    json['tipo_servicio']?.toString(),
      cliente:         json['cliente']?.toString(),
      estado:          json['estado']?.toString(),
      idNotificacion:  json['id_notificacion']?.toString(),
      timestamp:       json['timestamp']?.toString(),
    );
  }
}