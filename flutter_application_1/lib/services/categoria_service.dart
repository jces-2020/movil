import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../models/categoria_model.dart';

class CategoriaService {
  static const String _baseUrl = 'https://api.vidriobras.com';

  Future<Map<String, String>> _headers() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    if (token != null && token.isNotEmpty) {
      return {'Authorization': 'Bearer $token'};
    }
    return <String, String>{};
  }

  /// Obtiene la lista de categorías desde el backend.
  ///
  /// Retorna un arreglo vacío en caso de error o si la respuesta no
  /// contiene datos válidos.
  Future<List<Categoria>> obtenerCategorias() async {
    try {
      final response = await http
          .get(
            Uri.parse('$_baseUrl/api/flutter/productos/categorias'),
            headers: await _headers(),
          )
          .timeout(const Duration(seconds: 10));
      Map<String, dynamic> data = <String, dynamic>{};
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          data = decoded;
        }
      } catch (_) {
        // Si el backend devuelve HTML (por ejemplo 404), evitamos romper el flujo.
        data = <String, dynamic>{
          'success': false,
          'message': 'Respuesta no JSON del backend (${response.statusCode})',
        };
      }
      // debug
      // ignore: avoid_print
      print(
        'CategoriaService.obtenerCategorias response: ${response.statusCode} $data',
      );
      if (response.statusCode == 200 && data['success'] == true) {
        if (data['data'] is List) {
          return (data['data'] as List)
              .map((e) => Categoria.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        }
      }
    } catch (e) {
      // ignore: avoid_print
      print('Error al obtener categorías: $e');
    }
    return [];
  }
}
