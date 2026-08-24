import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:flutter_application_1/config/empresa_ubicacion.dart';
import 'package:flutter_application_1/models/presupuesto_servicio_model.dart';
import 'package:flutter_application_1/services/direcciones_service.dart';
import 'package:flutter_application_1/services/presupuesto_servicio_service.dart';
import 'package:flutter_application_1/services/remetro_service.dart';
import 'package:flutter_application_1/services/ubicacion_service.dart';
import 'package:flutter_application_1/utils/mapa_utils.dart';

/// Pantalla que se abre al presionar REALIZAR en una notificación de tipo
/// servicio: ruta (siempre visible, sin botón), imagen del servicio, medidas
/// a colocar (alto/ancho), precio, descripción y fecha/hora para realizarlo.
class RealizarServicioScreen extends StatefulWidget {
  final String notificacionId;
  final String? nombreCliente;

  const RealizarServicioScreen({
    super.key,
    required this.notificacionId,
    this.nombreCliente,
  });

  @override
  State<RealizarServicioScreen> createState() =>
      _RealizarServicioScreenState();
}

class _RealizarServicioScreenState extends State<RealizarServicioScreen> {
  static const Color rojo = Color(0xFF9D2612);

  final PresupuestoServicioService _presupuestoService =
      PresupuestoServicioService();
  final UbicacionService _ubicacionService = UbicacionService();
  final RemetroService _remetroService = RemetroService();
  final DireccionesService _direccionesService = DireccionesService();

  bool _cargando = true;
  bool _guardando = false;
  PresupuestoServicioModel? _servicio;
  RutaInfo? _ruta;
  List<LatLng> _rutaPolyline = [];
  String? _rutaDistancia;
  String? _rutaDuracion;

  final _anchoCtrl = TextEditingController();
  final _altoCtrl = TextEditingController();
  final _descripcionCtrl = TextEditingController();
  DateTime _fechaHora = DateTime.now();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _anchoCtrl.dispose();
    _altoCtrl.dispose();
    _descripcionCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final servicios = await _presupuestoService.obtenerServiciosDeNotificacion(
      widget.notificacionId,
    );
    final servicio = servicios.isNotEmpty ? servicios.first : null;

    RutaInfo? ruta;
    if (servicio != null && servicio.idPresupuesto.isNotEmpty) {
      ruta = await _ubicacionService.obtenerRutaServicio(servicio.idPresupuesto);
    }

    if (!mounted) return;
    setState(() {
      _servicio = servicio;
      _ruta = ruta;
      _anchoCtrl.text = servicio?.ancho?.toString() ?? '';
      _altoCtrl.text = servicio?.alto?.toString() ?? '';
      _descripcionCtrl.text = servicio?.descripcion ?? '';
      _fechaHora = servicio?.fechaRemetro ?? DateTime.now();
      _cargando = false;
    });

    if (ruta != null && ruta.tieneCoordenadas) {
      final destino = LatLng(ruta.latitud!, ruta.longitud!);
      final resultado = await _direccionesService.obtenerRuta(ubicacionEmpresa, destino);
      if (!mounted) return;
      setState(() {
        _rutaPolyline = resultado.puntos;
        _rutaDistancia = resultado.distancia;
        _rutaDuracion = resultado.duracion;
      });
    }
  }

  Future<void> _elegirFechaHora() async {
    final fecha = await showDatePicker(
      context: context,
      initialDate: _fechaHora,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (fecha == null || !mounted) return;

    final hora = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_fechaHora),
    );
    if (hora == null) return;

    setState(() {
      _fechaHora = DateTime(fecha.year, fecha.month, fecha.day, hora.hour, hora.minute);
    });
  }

  Future<void> _guardar() async {
    setState(() => _guardando = true);

    final ancho = double.tryParse(_anchoCtrl.text.trim());
    final alto = double.tryParse(_altoCtrl.text.trim());

    final ok = await _remetroService.actualizar(
      notificacionId: widget.notificacionId,
      idPresupuesto: _servicio?.idPresupuesto,
      ancho: ancho,
      alto: alto,
      descripcion: _descripcionCtrl.text.trim(),
      fechaServicio: _fechaHora,
    );

    if (!mounted) return;
    setState(() => _guardando = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Datos guardados' : 'No se pudo guardar, intentá de nuevo'),
      ),
    );
  }

  String _fechaHoraTexto() {
    final dia = _fechaHora.day.toString().padLeft(2, '0');
    final mes = _fechaHora.month.toString().padLeft(2, '0');
    final horaNum = _fechaHora.hour % 12 == 0 ? 12 : _fechaHora.hour % 12;
    final minuto = _fechaHora.minute.toString().padLeft(2, '0');
    final ampm = _fechaHora.hour < 12 ? 'a. m.' : 'p. m.';
    return '$dia/$mes/${_fechaHora.year} $horaNum:$minuto $ampm';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      appBar: AppBar(
        backgroundColor: rojo,
        foregroundColor: Colors.white,
        title: Text(widget.nombreCliente ?? 'Servicio'),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _seccionRuta(),
                const SizedBox(height: 20),
                _seccionImagen(),
                const SizedBox(height: 20),
                _card(
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _anchoCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(labelText: 'Ancho (cm)'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _altoCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(labelText: 'Alto (cm)'),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'PRECIO DEL SERVICIO',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _servicio?.total != null
                            ? _servicio!.total!.toStringAsFixed(2)
                            : 'Sin precio registrado',
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _card(
                  child: TextField(
                    controller: _descripcionCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Descripción del trabajo',
                      border: InputBorder.none,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _card(
                  child: InkWell(
                    onTap: _elegirFechaHora,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'FECHA Y HORA PARA REALIZAR EL SERVICIO',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(Icons.event, color: rojo, size: 18),
                            const SizedBox(width: 8),
                            Text(
                              _fechaHoraTexto(),
                              style: const TextStyle(fontSize: 15),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: rojo,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    onPressed: _guardando ? null : _guardar,
                    child: _guardando
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'GUARDAR',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _seccionRuta() {
    if (_ruta == null || !_ruta!.tieneCoordenadas) {
      return const Text(
        'Sin ubicación de servicio registrada.',
        style: TextStyle(color: Colors.black54),
      );
    }
    final destino = LatLng(_ruta!.latitud!, _ruta!.longitud!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'RUTA DE SERVICIO',
          style: TextStyle(fontWeight: FontWeight.bold, color: rojo),
        ),
        if (_ruta!.direccion != null) ...[
          const SizedBox(height: 4),
          Text(
            _ruta!.direccion!,
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
        if (_rutaDistancia != null || _rutaDuracion != null) ...[
          const SizedBox(height: 4),
          Text(
            [
              if (_rutaDistancia != null) _rutaDistancia,
              if (_rutaDuracion != null) _rutaDuracion,
            ].join(' · '),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: rojo),
          ),
        ],
        const SizedBox(height: 8),
        SizedBox(
          height: 220,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: GoogleMap(
              key: ValueKey('mapa-${_rutaPolyline.length}'),
              initialCameraPosition: cameraParaRuta(ubicacionEmpresa, destino),
              markers: {
                Marker(
                  markerId: const MarkerId('empresa'),
                  position: ubicacionEmpresa,
                  icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
                  infoWindow: const InfoWindow(title: 'Vidriobras (empresa)'),
                ),
                Marker(
                  markerId: const MarkerId('destino'),
                  position: destino,
                  icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
                  infoWindow: const InfoWindow(title: 'Servicio'),
                ),
              },
              polylines: {
                Polyline(
                  polylineId: const PolylineId('ruta'),
                  points: _rutaPolyline.isNotEmpty
                      ? _rutaPolyline
                      : [ubicacionEmpresa, destino],
                  color: rojo,
                  width: 4,
                ),
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _seccionImagen() {
    final url = _servicio?.imagenUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 180,
        width: double.infinity,
        child: url == null
            ? Container(
                color: Colors.grey.shade300,
                child: const Center(
                  child: Icon(Icons.image_not_supported, color: Colors.black38),
                ),
              )
            : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  color: Colors.grey.shade300,
                  child: const Center(
                    child: Icon(Icons.image_not_supported, color: Colors.black38),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _card({required Widget child}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
    ),
    child: child,
  );
}
