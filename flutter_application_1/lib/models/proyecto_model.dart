class TipoServicio {
  final String idTipo;
  final String descripcion;
  final double precioEstimado;

  const TipoServicio({
    required this.idTipo,
    required this.descripcion,
    required this.precioEstimado,
  });

  factory TipoServicio.fromJson(Map<String, dynamic> json) {
    return TipoServicio(
      idTipo: json['id_tipo']?.toString() ?? '',
      descripcion: json['descripcion']?.toString() ?? '',
      precioEstimado:
          double.tryParse(json['precio_estimado']?.toString() ?? '') ?? 0,
    );
  }
}

class Proyecto {
  final String idServicio;
  final String nombre;
  final String descripcion;
  final String? tipoServicioId;
  final String? categoria;
  final double? precioEstimado;
  final String? imagen;

  const Proyecto({
    required this.idServicio,
    required this.nombre,
    required this.descripcion,
    this.tipoServicioId,
    this.categoria,
    this.precioEstimado,
    this.imagen,
  });

  factory Proyecto.fromJson(Map<String, dynamic> json) {
    return Proyecto(
      idServicio: json['id_servicio']?.toString() ?? '',
      nombre: json['nombre']?.toString() ?? '',
      descripcion: json['descripcion']?.toString() ?? '',
      tipoServicioId: json['tipo_servicio_id']?.toString(),
      categoria: json['categoria']?.toString(),
      precioEstimado: json['precio_estimado'] != null
          ? double.tryParse(json['precio_estimado'].toString())
          : null,
      imagen: (json['imagen_public_url'] ?? json['ING'])?.toString(),
    );
  }
}
