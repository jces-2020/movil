import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/proyecto_model.dart';

class ProyectoResultado<T> {
  final bool success;
  final T? data;
  final String? message;

  const ProyectoResultado({required this.success, this.data, this.message});
}

class ProyectoService {
  static const String _baseUrl = 'https://api.vidriobras.com';

  Future<Map<String, String>> _headers({bool jsonContent = false}) async {
    final headers = <String, String>{};
    if (jsonContent) {
      headers['Content-Type'] = 'application/json';
    }
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  String? _extraerError(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['error'] != null) {
        return decoded['error'].toString();
      }
    } catch (_) {}
    return null;
  }

  Future<List<Proyecto>> obtenerProyectos() async {
    try {
      final response = await http
          .get(Uri.parse('$_baseUrl/api/servicios'), headers: await _headers())
          .timeout(const Duration(seconds: 10));
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['ok'] == true && decoded['data'] is List) {
        return (decoded['data'] as List)
            .map((e) => Proyecto.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<List<TipoServicio>> obtenerTiposServicio() async {
    try {
      final response = await http
          .get(
            Uri.parse('$_baseUrl/api/tipo_servicio'),
            headers: await _headers(),
          )
          .timeout(const Duration(seconds: 10));
      final decoded = jsonDecode(response.body);
      if (decoded is List) {
        return decoded
            .map((e) => TipoServicio.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<ProyectoResultado<void>> crearTipoServicio({
    required String descripcion,
    required double precioEstimado,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('$_baseUrl/api/tipo_servicio'),
            headers: await _headers(jsonContent: true),
            body: jsonEncode({
              'descripcion': descripcion,
              'precio_estimado': precioEstimado,
            }),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200 || response.statusCode == 201) {
        return const ProyectoResultado(success: true);
      }
      return ProyectoResultado(
        success: false,
        message: _extraerError(response) ?? 'Error al crear el tipo de servicio',
      );
    } catch (e) {
      return ProyectoResultado(success: false, message: 'Error de conexión: $e');
    }
  }

  Future<ProyectoResultado<void>> editarTipoServicio({
    required String idTipo,
    String? descripcion,
    double? precioEstimado,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (descripcion != null) body['descripcion'] = descripcion;
      if (precioEstimado != null) body['precio_estimado'] = precioEstimado;

      final response = await http
          .put(
            Uri.parse('$_baseUrl/api/tipo_servicio/$idTipo'),
            headers: await _headers(jsonContent: true),
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        return const ProyectoResultado(success: true);
      }
      return ProyectoResultado(
        success: false,
        message: _extraerError(response) ?? 'Error al actualizar el tipo de servicio',
      );
    } catch (e) {
      return ProyectoResultado(success: false, message: 'Error de conexión: $e');
    }
  }

  Future<ProyectoResultado<void>> eliminarTipoServicio(String idTipo) async {
    try {
      final response = await http
          .delete(
            Uri.parse('$_baseUrl/api/tipo_servicio/$idTipo'),
            headers: await _headers(),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        return const ProyectoResultado(success: true);
      }
      return ProyectoResultado(
        success: false,
        message: _extraerError(response) ?? 'Error al eliminar el tipo de servicio',
      );
    } catch (e) {
      return ProyectoResultado(success: false, message: 'Error de conexión: $e');
    }
  }

  /// Sube la imagen del proyecto/servicio. Devuelve la URL pública o null si falla.
  Future<ProyectoResultado<String>> subirImagen({
    required Uint8List bytes,
    required String filename,
    String? tipo,
  }) async {
    try {
      final uri = Uri.parse('$_baseUrl/api/servicio/upload-image');
      final request = http.MultipartRequest('POST', uri);
      request.headers.addAll(await _headers());
      request.fields['tipo'] = tipo ?? 'otro';
      request.files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: filename),
      );
      final streamed = await request.send().timeout(const Duration(seconds: 30));
      final response = await http.Response.fromStream(streamed);
      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200 && decoded is Map && decoded['url'] != null) {
        return ProyectoResultado(success: true, data: decoded['url'].toString());
      }
      return ProyectoResultado(
        success: false,
        message: _extraerError(response) ?? 'Error al subir la imagen',
      );
    } catch (e) {
      return ProyectoResultado(success: false, message: 'Error de conexión: $e');
    }
  }

  Future<ProyectoResultado<void>> crearProyecto({
    required String nombre,
    required String descripcion,
    String? tipoServicioId,
    String? imagenUrl,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('$_baseUrl/api/servicio'),
            headers: await _headers(jsonContent: true),
            body: jsonEncode({
              'nombre': nombre,
              'descripcion': descripcion,
              'tipo_servicio_id': tipoServicioId ?? '',
              'ING': imagenUrl ?? '',
            }),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200 || response.statusCode == 201) {
        return const ProyectoResultado(success: true);
      }
      return ProyectoResultado(
        success: false,
        message: _extraerError(response) ?? 'Error al registrar el proyecto',
      );
    } catch (e) {
      return ProyectoResultado(success: false, message: 'Error de conexión: $e');
    }
  }

  Future<ProyectoResultado<void>> editarProyecto({
    required String idServicio,
    String? nombre,
    String? descripcion,
    String? tipoServicioId,
    String? imagenUrl,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (nombre != null) body['nombre'] = nombre;
      if (descripcion != null) body['descripcion'] = descripcion;
      if (tipoServicioId != null) body['tipo_servicio_id'] = tipoServicioId;
      if (imagenUrl != null) body['ING'] = imagenUrl;

      final response = await http
          .put(
            Uri.parse('$_baseUrl/api/servicio/$idServicio'),
            headers: await _headers(jsonContent: true),
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        return const ProyectoResultado(success: true);
      }
      return ProyectoResultado(
        success: false,
        message: _extraerError(response) ?? 'Error al actualizar el proyecto',
      );
    } catch (e) {
      return ProyectoResultado(success: false, message: 'Error de conexión: $e');
    }
  }
}
