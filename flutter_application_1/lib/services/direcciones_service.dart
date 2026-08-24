import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;

/// Ruta (polyline) entre dos puntos, vía el backend (que a su vez llama a la
/// Directions API de Google — no se llama directo desde la app por CORS en
/// la versión web).
class DireccionesService {
  static const String _baseUrl = 'https://api.vidriobras.com';

  Future<({List<LatLng> puntos, String? distancia, String? duracion})> obtenerRuta(
    LatLng origen,
    LatLng destino,
  ) async {
    const vacio = (puntos: <LatLng>[], distancia: null, duracion: null);
    try {
      final uri = Uri.parse('$_baseUrl/api/directions').replace(
        queryParameters: {
          'origen_lat': origen.latitude.toString(),
          'origen_lng': origen.longitude.toString(),
          'destino_lat': destino.latitude.toString(),
          'destino_lng': destino.longitude.toString(),
        },
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        debugPrint('[DireccionesService] HTTP ${response.statusCode}: ${response.body}');
        return vacio;
      }
      final data = jsonDecode(response.body);
      if (data is! Map || data['success'] != true) {
        debugPrint('[DireccionesService] sin ruta: ${data is Map ? data['message'] : data}');
        return vacio;
      }
      final encoded = data['polyline']?.toString() ?? '';
      final puntos = encoded.isEmpty ? <LatLng>[] : _decodePolyline(encoded);
      debugPrint('[DireccionesService] ruta decodificada: ${puntos.length} puntos');
      return (
        puntos: puntos,
        distancia: data['distancia_texto']?.toString(),
        duracion: data['duracion_texto']?.toString(),
      );
    } catch (e) {
      debugPrint('[DireccionesService] error: $e');
      return vacio;
    }
  }

  /// Decodifica el "encoded polyline" que devuelve Google Directions.
  List<LatLng> _decodePolyline(String encoded) {
    final points = <LatLng>[];
    var index = 0;
    var lat = 0;
    var lng = 0;

    while (index < encoded.length) {
      var shift = 0;
      var result = 0;
      int b;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      final dlat = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      lat += dlat;

      shift = 0;
      result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      final dlng = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      lng += dlng;

      points.add(LatLng(lat / 1e5, lng / 1e5));
    }
    return points;
  }
}
