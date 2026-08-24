import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Consulta el detalle de un pedido (carrito) para el panel de Obras/Almacén.
class PedidosService {
  static const String _baseUrl = 'https://api.vidriobras.com';

  Future<Map<String, String>> _headers() async {
    final headers = <String, String>{};
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  /// Total (`total_precio`) del pedido asociado a un carrito.
  Future<double?> obtenerTotalPedido(String carritoId) async {
    try {
      final uri = Uri.parse('$_baseUrl/api/admin/pedidos/$carritoId/detalle');
      final response = await http
          .get(uri, headers: await _headers())
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        debugPrint('[PedidosService] detalle -> HTTP ${response.statusCode}: ${response.body}');
        return null;
      }
      final data = jsonDecode(response.body);
      if (data is! Map || data['success'] != true) return null;

      final total = data['total_precio'];
      if (total is num) return total.toDouble();
      return double.tryParse(total?.toString() ?? '');
    } catch (e) {
      debugPrint('[PedidosService] detalle -> error: $e');
      return null;
    }
  }
}
