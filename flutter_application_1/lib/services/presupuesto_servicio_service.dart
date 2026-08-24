import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package:flutter_application_1/models/presupuesto_servicio_model.dart';

/// Consulta los presupuestos/servicios (imagen, medidas, precio) asociados
/// a una notificación de tipo servicio.
class PresupuestoServicioService {
  static const String _baseUrl = 'https://api.vidriobras.com';

  Future<List<PresupuestoServicioModel>> obtenerServiciosDeNotificacion(
    String notificacionId,
  ) async {
    try {
      final uri = Uri.parse(
        '$_baseUrl/api/presupuestos/notificacion/$notificacionId/servicios',
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        debugPrint(
          '[PresupuestoServicioService] HTTP ${response.statusCode}: ${response.body}',
        );
        return [];
      }
      final data = jsonDecode(response.body);
      if (data is! Map || data['success'] != true) return [];

      final lista = data['data'] as List<dynamic>? ?? [];
      return lista
          .map(
            (e) => PresupuestoServicioModel.fromJson(e as Map<String, dynamic>),
          )
          .toList();
    } catch (e) {
      debugPrint('[PresupuestoServicioService] error: $e');
      return [];
    }
  }
}
