import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package:flutter_application_1/models/corte_producto_model.dart';

/// Consume el mismo backend de optimización de cortes que usa el sitio web
/// (Flask como gateway hacia el motor de optimización).
class OptimizacionCortesService {
  static const String _baseUrl = 'https://api.vidriobras.com';

  /// Cortes pendientes de un pedido, agrupados por producto (vidrio/aluminio).
  Future<List<GrupoProductoCortes>> obtenerCortesAgrupados(
    String carritoId,
  ) async {
    try {
      final uri = Uri.parse('$_baseUrl/api/cortes/carrito/$carritoId/agrupado');
      final response = await http.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        debugPrint('[OptimizacionCortesService] agrupado -> HTTP ${response.statusCode}: ${response.body}');
        return [];
      }
      final data = jsonDecode(response.body);
      if (data is! Map || data['success'] != true) return [];
      final lista = data['productos'] as List<dynamic>? ?? [];
      return lista
          .map((e) => GrupoProductoCortes.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('[OptimizacionCortesService] agrupado -> error: $e');
      return [];
    }
  }

  /// Dimensiones de plancha (vidrio) o barra (aluminio) del producto, desde
  /// su `detalle_producto`. Ambos valores nulos si no se encuentran.
  Future<({double? planchaAncho, double? planchaAlto, double? barraLargo})>
  obtenerDimensionesProducto(String nombreProducto) async {
    try {
      final uri = Uri.parse('$_baseUrl/api/productos/por-nombre/$nombreProducto');
      final response = await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return (planchaAncho: null, planchaAlto: null, barraLargo: null);

      final data = jsonDecode(response.body);
      if (data is! Map || data['success'] != true) {
        return (planchaAncho: null, planchaAlto: null, barraLargo: null);
      }
      final producto = data['producto'];
      if (producto is! Map) return (planchaAncho: null, planchaAlto: null, barraLargo: null);

      var detalle = producto['detalle_producto'];
      Map<String, dynamic>? detalleMap;
      if (detalle is List && detalle.isNotEmpty) {
        detalleMap = Map<String, dynamic>.from(detalle.first as Map);
      } else if (detalle is Map) {
        detalleMap = Map<String, dynamic>.from(detalle);
      }
      if (detalleMap == null) return (planchaAncho: null, planchaAlto: null, barraLargo: null);

      double? parseNum(dynamic v) => v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '');

      return (
        planchaAncho: parseNum(detalleMap['plancha_ancho_cm']),
        planchaAlto: parseNum(detalleMap['plancha_alto_cm']),
        barraLargo: parseNum(detalleMap['barra_largo_cm']),
      );
    } catch (e) {
      debugPrint('[OptimizacionCortesService] por-nombre -> error: $e');
      return (planchaAncho: null, planchaAlto: null, barraLargo: null);
    }
  }

  /// Corre la optimización (vidrio o aluminio) para una lista de piezas ya
  /// expandidas por cantidad (1 por cada `productos[]`, igual que la web).
  Future<Map<String, dynamic>?> calcular({
    required String tipoMaterial,
    required List<Map<String, dynamic>> productos,
    double? planchaAncho,
    double? planchaAlto,
    double? barraLargo,
    String orientacion = 'auto',
    String objetivo = 'eficiencia',
    String rotarPlancha = 'auto',
  }) async {
    try {
      final body = <String, dynamic>{
        'tipo_material': tipoMaterial,
        'productos': productos,
        if (planchaAncho != null) 'plancha_ancho': planchaAncho,
        if (planchaAlto != null) 'plancha_alto': planchaAlto,
        if (barraLargo != null) 'barra_largo': barraLargo,
        if (tipoMaterial == 'vidrio') ...{
          'orientacion': orientacion,
          'objetivo': objetivo,
          'rotar_plancha': rotarPlancha,
        },
      };

      final response = await http
          .post(
            Uri.parse('$_baseUrl/api/optimizacion-cortes/calcular'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 60));

      final data = jsonDecode(response.body);
      if (data is! Map) return null;
      return Map<String, dynamic>.from(data);
    } catch (e) {
      debugPrint('[OptimizacionCortesService] calcular -> error: $e');
      return {'success': false, 'message': 'Sin conexión al optimizador'};
    }
  }
}
