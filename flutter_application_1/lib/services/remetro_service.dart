import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Guarda las medidas/descripción/fecha tomadas en la visita para un
/// servicio (sin registrar venta/pago).
class RemetroService {
  static const String _baseUrl = 'https://api.vidriobras.com';

  Future<bool> actualizar({
    required String notificacionId,
    String? idPresupuesto,
    double? ancho,
    double? alto,
    String? descripcion,
    required DateTime fechaServicio,
  }) async {
    try {
      final body = <String, dynamic>{
        'notificacion_id': notificacionId,
        if (idPresupuesto != null) 'id_presupuesto': idPresupuesto,
        if (ancho != null) 'ancho': ancho,
        if (alto != null) 'alto': alto,
        if (descripcion != null) 'descripcion': descripcion,
        'fecha_servicio': fechaServicio.toIso8601String(),
      };

      final response = await http
          .post(
            Uri.parse('$_baseUrl/api/servicio/remetro/actualizar'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        debugPrint('[RemetroService] HTTP ${response.statusCode}: ${response.body}');
        return false;
      }
      final data = jsonDecode(response.body);
      return data is Map && data['success'] == true;
    } catch (e) {
      debugPrint('[RemetroService] error: $e');
      return false;
    }
  }
}
