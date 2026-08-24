import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Ubicación de entrega/servicio guardada para un pedido o presupuesto
/// (misma info que usa el mapa de rutas en el sitio web).
class RutaInfo {
  final String? direccion;
  final String? referencia;
  final double? latitud;
  final double? longitud;

  const RutaInfo({this.direccion, this.referencia, this.latitud, this.longitud});

  bool get tieneCoordenadas => latitud != null && longitud != null;

  factory RutaInfo.fromJson(Map<String, dynamic> json) {
    double? parseNum(dynamic v) {
      if (v == null) return null;
      if (v is num) return v.toDouble();
      return double.tryParse(v.toString());
    }

    return RutaInfo(
      direccion: json['direccion']?.toString(),
      referencia: json['referencia']?.toString(),
      latitud: parseNum(json['latitud']),
      longitud: parseNum(json['longitud']),
    );
  }
}

/// Consulta la dirección/ubicación de entrega o servicio (misma info que usa
/// el mapa de rutas en el sitio web).
class UbicacionService {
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

  Future<Map<String, dynamic>?> _obtenerJson(String path) async {
    try {
      final response = await http
          .get(Uri.parse('$_baseUrl$path'), headers: await _headers())
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        debugPrint('[UbicacionService] $path -> HTTP ${response.statusCode}: ${response.body}');
        return null;
      }
      final data = jsonDecode(response.body);
      if (data is! Map || data['success'] != true) {
        debugPrint('[UbicacionService] $path -> sin ubicación: ${data is Map ? data['message'] : data}');
        return null;
      }
      return Map<String, dynamic>.from(data);
    } catch (e) {
      debugPrint('[UbicacionService] $path -> error: $e');
      return null;
    }
  }

  /// Dirección de entrega de un pedido (productos), por id de carrito.
  Future<String?> obtenerDireccionEntrega(String carritoId) async {
    final json = await _obtenerJson('/api/ubicacion/ruta/$carritoId');
    return json?['direccion']?.toString();
  }

  /// Dirección de un servicio cotizado (remetro), por id de presupuesto.
  Future<String?> obtenerDireccionServicio(String presupuestoId) async {
    final json = await _obtenerJson('/api/ubicacion/ruta/presupuesto/$presupuestoId');
    return json?['direccion']?.toString();
  }

  /// Ubicación completa (dirección + coordenadas) de un pedido, por carrito.
  Future<RutaInfo?> obtenerRutaEntrega(String carritoId) async {
    final json = await _obtenerJson('/api/ubicacion/ruta/$carritoId');
    return json == null ? null : RutaInfo.fromJson(json);
  }

  /// Ubicación completa (dirección + coordenadas) de un servicio, por presupuesto.
  Future<RutaInfo?> obtenerRutaServicio(String presupuestoId) async {
    final json = await _obtenerJson('/api/ubicacion/ruta/presupuesto/$presupuestoId');
    return json == null ? null : RutaInfo.fromJson(json);
  }
}
