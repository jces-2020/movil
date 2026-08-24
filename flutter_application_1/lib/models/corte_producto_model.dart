/// Un corte (pieza) pendiente dentro de un producto, devuelto por
/// `GET /api/cortes/carrito/<carrito_id>/agrupado`.
class CorteItem {
  final String idCorte;
  final double anchoCm;
  final double altoCm;
  final int cantidad;

  const CorteItem({
    required this.idCorte,
    required this.anchoCm,
    required this.altoCm,
    required this.cantidad,
  });

  static double _num(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? 0;
  }

  factory CorteItem.fromJson(Map<String, dynamic> json) {
    return CorteItem(
      idCorte: json['id_corte']?.toString() ?? '',
      anchoCm: _num(json['ancho_cm']),
      altoCm: _num(json['alto_cm']),
      cantidad: (json['cantidad'] is num)
          ? (json['cantidad'] as num).toInt()
          : int.tryParse(json['cantidad']?.toString() ?? '') ?? 1,
    );
  }
}

/// Cortes agrupados por producto (vidrio o aluminio) de un pedido.
class GrupoProductoCortes {
  final String productoId;
  final String productoNombre;
  final String categoria;
  final List<CorteItem> cortes;

  const GrupoProductoCortes({
    required this.productoId,
    required this.productoNombre,
    required this.categoria,
    required this.cortes,
  });

  bool get esVidrio => categoria.toUpperCase().contains('VIDRIO');
  bool get esAluminio => categoria.toUpperCase().contains('ALUMIN');

  factory GrupoProductoCortes.fromJson(Map<String, dynamic> json) {
    final lista = json['cortes'] as List<dynamic>? ?? [];
    return GrupoProductoCortes(
      productoId: json['producto_id']?.toString() ?? '',
      productoNombre: json['producto_nombre']?.toString() ?? 'Producto',
      categoria: json['categoria']?.toString() ?? '',
      cortes: lista
          .map((e) => CorteItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
