// Modelo de Producto para Almacén
class Producto {
  final String? id;
  final String nombre;
  final String? descripcion;
  final String? categoriaId;
  final String? imagen;
  final double? precio;
  final double? precioTienda;
  final int? cantidad;
  final String? codigo;
  final String? grosor;
  // Ubicación en almacén (tabla almacen, referenciada por productos.almacen_id).
  // Solo viene presente cuando el producto se obtuvo con /obtener/<id> o
  // /actualizar/<id>; los listados (/listar, /buscar) no la incluyen.
  final String? fila;
  final String? columna;

  Producto({
    this.id,
    required this.nombre,
    this.descripcion,
    this.categoriaId,
    this.imagen,
    this.precio,
    this.precioTienda,
    this.cantidad,
    this.codigo,
    this.grosor,
    this.fila,
    this.columna,
  });

  factory Producto.fromJson(Map<String, dynamic> json) {
    return Producto(
      id: json['id_producto']?.toString() ?? json['id']?.toString(),
      nombre: json['nombre']?.toString() ?? '',
      descripcion: json['descripcion']?.toString(),
      categoriaId: json['categoria_id']?.toString(),
      imagen: json['IMG_P']?.toString() ?? json['imagen']?.toString(),
      precio: (json['precio_unitario'] is num)
          ? (json['precio_unitario'] as num).toDouble()
          : (json['precio'] is num ? (json['precio'] as num).toDouble() : null),
      precioTienda: (json['precio_tienda'] is num)
          ? (json['precio_tienda'] as num).toDouble()
          : null,
      cantidad: json['cantidad'] is num
          ? (json['cantidad'] as num).toInt()
          : null,
      codigo: json['codigo']?.toString(),
      grosor: json['grosor']?.toString(),
      fila: json['fila']?.toString(),
      columna: json['columna']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'nombre': nombre,
      'descripcion': descripcion,
      'categoria_id': categoriaId,
      'IMG_P': imagen,
      'precio_unitario': precio,
      'precio_tienda': precioTienda,
      'cantidad': cantidad,
      'codigo': codigo,
      'grosor': grosor,
      'fila': fila,
      'columna': columna,
    };
  }
}

// Modelo para crear producto
class CrearProductoRequest {
  final String nombre;
  final String? descripcion;
  final String? categoriaId;
  final double precio;
  final double? precioTienda;
  final int? cantidad;
  final String? codigo;
  final String? grosor;
  final String? imagen; // URL o base64

  // Especificaciones técnicas (tabla detalle_producto) — mismos campos que el sitio web.
  final String? planchaAnchoCm; // vidrio
  final String? planchaAltoCm; // vidrio
  final String? espesorMm; // vidrio
  final String? toleranciaMm; // vidrio y aluminio
  final String? rebajeMm; // aluminio
  final String? caraVisibleMm; // aluminio
  final String? barraLargoCm; // aluminio
  final String? serie; // aluminio
  final String? forma; // aluminio

  // Ubicación en almacén (tabla almacen, referenciada por productos.almacen_id).
  final String? fila;
  final String? columna;

  CrearProductoRequest({
    required this.nombre,
    this.descripcion,
    this.categoriaId,
    required this.precio,
    this.precioTienda,
    this.cantidad,
    this.codigo,
    this.grosor,
    this.imagen,
    this.planchaAnchoCm,
    this.planchaAltoCm,
    this.espesorMm,
    this.toleranciaMm,
    this.rebajeMm,
    this.caraVisibleMm,
    this.barraLargoCm,
    this.serie,
    this.forma,
    this.fila,
    this.columna,
  });

  Map<String, dynamic> toJson() {
    return {
      'nombre': nombre,
      'descripcion': descripcion,
      'categoria_id': categoriaId,
      'precio_unitario': precio,
      'precio_tienda': precioTienda,
      'cantidad': cantidad,
      'codigo': codigo,
      'grosor': grosor,
      'IMG_P': imagen,
      'plancha_ancho_cm': planchaAnchoCm,
      'plancha_alto_cm': planchaAltoCm,
      'espesor_mm': espesorMm,
      'tolerancia_mm': toleranciaMm,
      'rebaje_mm': rebajeMm,
      'cara_visible_mm': caraVisibleMm,
      'barra_largo_cm': barraLargoCm,
      'serie': serie,
      'forma': forma,
      'fila': fila,
      'columna': columna,
    };
  }
}

// Modelo de respuesta genérica
class AlmacenResponse<T> {
  final bool success;
  final T? data;
  final String message;
  final bool requiereConfirmacion;

  AlmacenResponse({
    required this.success,
    this.data,
    required this.message,
    this.requiereConfirmacion = false,
  });

  factory AlmacenResponse.fromJson(
    Map<String, dynamic> json,
    T Function(dynamic) dataConverter,
  ) {
    return AlmacenResponse(
      success: json['success'] ?? false,
      data: json['data'] != null ? dataConverter(json['data']) : null,
      message: json['message'] ?? '',
      requiereConfirmacion: json['requiere_confirmacion'] ?? false,
    );
  }
}

// Modelo de lista de productos
class ProductoListResponse {
  final bool success;
  final List<Producto> productos;
  final String message;

  ProductoListResponse({
    required this.success,
    required this.productos,
    required this.message,
  });

  factory ProductoListResponse.fromJson(Map<String, dynamic> json) {
    final List<dynamic> productosData = json['data'] is List
        ? json['data']
        : [];
    final productos = productosData
        .map((p) => Producto.fromJson(p as Map<String, dynamic>))
        .toList();

    return ProductoListResponse(
      success: json['success'] ?? false,
      productos: productos,
      message: json['message'] ?? '',
    );
  }
}
