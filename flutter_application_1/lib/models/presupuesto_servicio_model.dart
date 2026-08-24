/// Datos de un presupuesto/servicio cotizado (imagen, medidas, precio),
/// devueltos por `/api/presupuestos/notificacion/<id>/servicios`.
class PresupuestoServicioModel {
  final String idPresupuesto;
  final String? nombreServicio;
  final String? descripcion;
  final double? ancho;
  final double? alto;
  final double? total;
  final String? imagenUrl;
  final DateTime? fechaRemetro;

  const PresupuestoServicioModel({
    required this.idPresupuesto,
    this.nombreServicio,
    this.descripcion,
    this.ancho,
    this.alto,
    this.total,
    this.imagenUrl,
    this.fechaRemetro,
  });

  static double? _num(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  factory PresupuestoServicioModel.fromJson(Map<String, dynamic> json) {
    return PresupuestoServicioModel(
      idPresupuesto: json['id_presupuesto']?.toString() ?? '',
      nombreServicio: json['nombre_servicio']?.toString(),
      descripcion: json['descripcion']?.toString(),
      ancho: _num(json['ancho']),
      alto: _num(json['alto']),
      total: _num(json['total']),
      imagenUrl: (json['imagen_url']?.toString().isEmpty ?? true)
          ? null
          : json['imagen_url'].toString(),
      fechaRemetro: json['fecha_remetro'] == null
          ? null
          : DateTime.tryParse(json['fecha_remetro'].toString()),
    );
  }
}
