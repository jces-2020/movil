import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:flutter_application_1/config/empresa_ubicacion.dart';
import 'package:flutter_application_1/models/corte_producto_model.dart';
import 'package:flutter_application_1/services/direcciones_service.dart';
import 'package:flutter_application_1/services/optimizacion_cortes_service.dart';
import 'package:flutter_application_1/services/pedidos_service.dart';
import 'package:flutter_application_1/services/ubicacion_service.dart';
import 'package:flutter_application_1/utils/mapa_utils.dart';
import 'package:flutter_application_1/widgets/optimizacion_cortes_diagram.dart';

/// Pantalla que se abre al presionar REALIZAR en una notificación de tipo
/// entrega: ruta de entrega (directa si el pedido supera el monto mínimo,
/// detrás de un botón si no) y, debajo, la optimización de cortes.
class RealizarEntregaScreen extends StatefulWidget {
  final String carritoId;
  final String? nombreCliente;

  const RealizarEntregaScreen({
    super.key,
    required this.carritoId,
    this.nombreCliente,
  });

  @override
  State<RealizarEntregaScreen> createState() => _RealizarEntregaScreenState();
}

class _RealizarEntregaScreenState extends State<RealizarEntregaScreen> {
  static const Color rojo = Color(0xFF9D2612);
  static const double _montoMinimoRutaAutomatica = 1000;

  final PedidosService _pedidosService = PedidosService();
  final UbicacionService _ubicacionService = UbicacionService();
  final DireccionesService _direccionesService = DireccionesService();

  bool _cargando = true;
  double? _total;
  RutaInfo? _ruta;
  bool _mostrarRuta = false;
  List<LatLng> _rutaPolyline = [];
  String? _rutaDistancia;
  String? _rutaDuracion;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final resultados = await Future.wait([
      _pedidosService.obtenerTotalPedido(widget.carritoId),
      _ubicacionService.obtenerRutaEntrega(widget.carritoId),
    ]);
    if (!mounted) return;
    setState(() {
      _total = resultados[0] as double?;
      _ruta = resultados[1] as RutaInfo?;
      _mostrarRuta = (_total ?? 0) > _montoMinimoRutaAutomatica;
      _cargando = false;
    });
    if (_mostrarRuta) _cargarPolyline();
  }

  Future<void> _cargarPolyline() async {
    if (_ruta == null || !_ruta!.tieneCoordenadas) return;
    final destino = LatLng(_ruta!.latitud!, _ruta!.longitud!);
    final resultado = await _direccionesService.obtenerRuta(ubicacionEmpresa, destino);
    if (!mounted) return;
    setState(() {
      _rutaPolyline = resultado.puntos;
      _rutaDistancia = resultado.distancia;
      _rutaDuracion = resultado.duracion;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      appBar: AppBar(
        backgroundColor: rojo,
        foregroundColor: Colors.white,
        title: Text(widget.nombreCliente ?? 'Entrega'),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _seccionRuta(),
                const SizedBox(height: 24),
                _OptimizacionCortesSection(rojo: rojo, carritoId: widget.carritoId),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: rojo,
                      side: const BorderSide(color: rojo),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: const Text(
                      'REGRESAR',
                      style: TextStyle(fontWeight: FontWeight.bold),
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
        'Sin ubicación de entrega registrada.',
        style: TextStyle(color: Colors.black54),
      );
    }
    if (!_mostrarRuta) {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: () {
            setState(() => _mostrarRuta = true);
            _cargarPolyline();
          },
          icon: const Icon(Icons.map_outlined),
          label: const Text('Mostrar ruta de entrega'),
          style: ElevatedButton.styleFrom(
            backgroundColor: rojo,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      );
    }
    return _mapa();
  }

  Widget _mapa() {
    final destino = LatLng(_ruta!.latitud!, _ruta!.longitud!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'RUTA DE ENTREGA',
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
          height: 260,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            // Key distinta cuando llega la ruta real: fuerza a recrear el
            // mapa en vez de actualizar uno existente, porque el plugin de
            // Google Maps en Web no siempre repinta un Polyline que cambia
            // de puntos después de la primera pintura.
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
                  infoWindow: const InfoWindow(title: 'Entrega'),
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

}

/// Optimización de cortes real: consume el mismo backend que usa el sitio
/// web (GET /api/cortes/carrito/`<id>`/agrupado, GET /api/productos/por-nombre
/// y POST /api/optimizacion-cortes/calcular), agrupando por producto de
/// vidrio (con orientación/prioridad/plancha, como la web) y de aluminio
/// (una barra por producto, automático).
class _OptimizacionCortesSection extends StatefulWidget {
  final Color rojo;
  final String carritoId;
  const _OptimizacionCortesSection({required this.rojo, required this.carritoId});

  @override
  State<_OptimizacionCortesSection> createState() =>
      _OptimizacionCortesSectionState();
}

class _OptimizacionCortesSectionState
    extends State<_OptimizacionCortesSection> {
  final OptimizacionCortesService _service = OptimizacionCortesService();

  bool _cargando = true;
  List<GrupoProductoCortes> _vidrios = [];
  List<GrupoProductoCortes> _aluminios = [];

  String? _vidrioSeleccionado;
  String _orientacion = 'auto';
  String _objetivo = 'eficiencia';
  String _rotarPlancha = 'auto';

  bool _optimizandoVidrio = false;
  Map<String, dynamic>? _resultadoVidrio;

  bool _optimizandoAluminio = false;
  final List<({String nombre, Map<String, dynamic>? resultado, double barraLargo})>
  _resultadosAluminio = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final grupos = await _service.obtenerCortesAgrupados(widget.carritoId);
    if (!mounted) return;
    setState(() {
      _vidrios = grupos.where((g) => g.esVidrio).toList();
      _aluminios = grupos.where((g) => g.esAluminio).toList();
      _vidrioSeleccionado =
          _vidrios.isNotEmpty ? _vidrios.first.productoNombre : null;
      _cargando = false;
    });
  }

  List<Map<String, dynamic>> _expandirPiezas(
    GrupoProductoCortes grupo, {
    required bool esAluminio,
  }) {
    final piezas = <Map<String, dynamic>>[];
    for (final corte in grupo.cortes) {
      final cantidad = corte.cantidad < 1 ? 1 : corte.cantidad;
      for (var i = 0; i < cantidad; i++) {
        if (esAluminio) {
          final largo = corte.anchoCm > 0 ? corte.anchoCm : corte.altoCm;
          if (largo <= 0) continue;
          piezas.add({'id': '${corte.idCorte}-$i', 'largo': largo, 'cantidad': 1});
        } else {
          if (corte.anchoCm <= 0 || corte.altoCm <= 0) continue;
          piezas.add({
            'id': '${corte.idCorte}-$i',
            'ancho': corte.anchoCm,
            'alto': corte.altoCm,
            'cantidad': 1,
          });
        }
      }
    }
    return piezas;
  }

  Future<void> _optimizarVidrio() async {
    if (_vidrios.isEmpty) return;
    final grupo = _vidrios.firstWhere(
      (g) => g.productoNombre == _vidrioSeleccionado,
      orElse: () => _vidrios.first,
    );
    setState(() => _optimizandoVidrio = true);

    final dims = await _service.obtenerDimensionesProducto(grupo.productoNombre);
    final piezas = _expandirPiezas(grupo, esAluminio: false);
    final resultado = piezas.isEmpty
        ? {'success': false, 'message': 'Sin medidas válidas para optimizar'}
        : await _service.calcular(
            tipoMaterial: 'vidrio',
            productos: piezas,
            planchaAncho: dims.planchaAncho ?? 300,
            planchaAlto: dims.planchaAlto ?? 300,
            orientacion: _orientacion,
            objetivo: _objetivo,
            rotarPlancha: _rotarPlancha,
          );

    if (!mounted) return;
    setState(() {
      _resultadoVidrio = resultado;
      _optimizandoVidrio = false;
    });
  }

  Future<void> _optimizarAluminio() async {
    setState(() {
      _optimizandoAluminio = true;
      _resultadosAluminio.clear();
    });

    for (final grupo in _aluminios) {
      final dims = await _service.obtenerDimensionesProducto(grupo.productoNombre);
      final barraLargo = dims.barraLargo ?? 300;
      final piezas = _expandirPiezas(grupo, esAluminio: true);
      final resultado = piezas.isEmpty
          ? null
          : await _service.calcular(
              tipoMaterial: 'aluminio',
              productos: piezas,
              barraLargo: barraLargo,
            );
      _resultadosAluminio.add((
        nombre: grupo.productoNombre,
        resultado: resultado,
        barraLargo: barraLargo,
      ));
    }

    if (!mounted) return;
    setState(() => _optimizandoAluminio = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_vidrios.isEmpty && _aluminios.isEmpty) {
      return const Text(
        'No hay cortes de vidrio ni aluminio registrados en esta entrega.',
        style: TextStyle(color: Colors.black54),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'OPTIMIZACIÓN DE CORTES',
          style: TextStyle(fontWeight: FontWeight.bold, color: widget.rojo),
        ),
        const SizedBox(height: 8),
        if (_vidrios.isNotEmpty) _seccionVidrio(),
        if (_vidrios.isNotEmpty && _aluminios.isNotEmpty) const SizedBox(height: 20),
        if (_aluminios.isNotEmpty) _seccionAluminio(),
      ],
    );
  }

  Widget _seccionVidrio() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('VIDRIO', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          if (_vidrios.length > 1)
            DropdownButtonFormField<String>(
              initialValue: _vidrioSeleccionado,
              decoration: const InputDecoration(labelText: 'Producto'),
              items: [
                for (final g in _vidrios)
                  DropdownMenuItem(value: g.productoNombre, child: Text(g.productoNombre)),
              ],
              onChanged: (v) => setState(() => _vidrioSeleccionado = v),
            ),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _orientacion,
                  decoration: const InputDecoration(labelText: 'Orientación'),
                  items: const [
                    DropdownMenuItem(value: 'auto', child: Text('Automática')),
                    DropdownMenuItem(value: 'horizontal', child: Text('Horizontal')),
                    DropdownMenuItem(value: 'vertical', child: Text('Vertical')),
                  ],
                  onChanged: (v) => setState(() => _orientacion = v ?? 'auto'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _rotarPlancha,
                  decoration: const InputDecoration(labelText: 'Plancha'),
                  items: const [
                    DropdownMenuItem(value: 'auto', child: Text('Automática')),
                    DropdownMenuItem(value: 'si', child: Text('Rotar')),
                    DropdownMenuItem(value: 'no', child: Text('Sin rotar')),
                  ],
                  onChanged: (v) => setState(() => _rotarPlancha = v ?? 'auto'),
                ),
              ),
            ],
          ),
          DropdownButtonFormField<String>(
            initialValue: _objetivo,
            decoration: const InputDecoration(labelText: 'Prioridad'),
            items: const [
              DropdownMenuItem(value: 'eficiencia', child: Text('Eficiencia')),
              DropdownMenuItem(
                value: 'menos_planchas',
                child: Text('Menos planchas'),
              ),
              DropdownMenuItem(
                value: 'retazo_util',
                child: Text('No aprovechar sobrante (más piezas)'),
              ),
            ],
            onChanged: (v) => setState(() => _objetivo = v ?? 'eficiencia'),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: widget.rojo),
              onPressed: _optimizandoVidrio ? null : _optimizarVidrio,
              child: _optimizandoVidrio
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Optimizar vidrio', style: TextStyle(color: Colors.white)),
            ),
          ),
          if (_resultadoVidrio != null) ...[
            const SizedBox(height: 12),
            _resumenResultadoVidrio(_resultadoVidrio!),
          ],
        ],
      ),
    );
  }

  Widget _seccionAluminio() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('ALUMINIO', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(
            '${_aluminios.length} producto(s): ${_aluminios.map((g) => g.productoNombre).join(', ')}',
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: widget.rojo),
              onPressed: _optimizandoAluminio ? null : _optimizarAluminio,
              child: _optimizandoAluminio
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Optimizar aluminio', style: TextStyle(color: Colors.white)),
            ),
          ),
          if (_resultadosAluminio.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final r in _resultadosAluminio)
              _resumenResultadoAluminio(r.nombre, r.resultado, r.barraLargo),
          ],
        ],
      ),
    );
  }

  Widget _resumenResultadoVidrio(Map<String, dynamic> resultado) {
    if (resultado['success'] != true) {
      return Text(
        'Error: ${resultado['message'] ?? resultado['error'] ?? 'no se pudo optimizar'}',
        style: const TextStyle(color: Colors.red),
      );
    }
    final planchas = resultado['planchas'] as List<dynamic>? ?? [];
    if (planchas.isEmpty) return const Text('Sin resultado.');

    final planchaAncho = (resultado['plancha_ancho_usado'] as num?)?.toDouble() ?? 300;
    final planchaAlto = (resultado['plancha_alto_usado'] as num?)?.toDouble() ?? 300;
    final eficienciaGlobal = resultado['eficiencia_global'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (eficienciaGlobal != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '${planchas.length} plancha(s) · $eficienciaGlobal% eficiencia',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
            ),
          ),
        for (var i = 0; i < planchas.length; i++)
          _planchaCard(i + 1, planchas[i] as Map<String, dynamic>, planchaAncho, planchaAlto),
      ],
    );
  }

  Widget _planchaCard(
    int numero,
    Map<String, dynamic> plancha,
    double planchaAncho,
    double planchaAlto,
  ) {
    final cortes = plancha['cortes'] as List<dynamic>? ?? [];
    final retazos = plancha['retazos'] as List<dynamic>? ?? [];
    final eficiencia = plancha['eficiencia'];
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Plancha $numero — ${cortes.length} corte(s), ${retazos.length} retazo(s)'
            '${eficiencia != null ? ' · eficiencia $eficiencia%' : ''}',
            style: const TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 6),
          PlanchaCorteDiagram(
            planchaAncho: planchaAncho,
            planchaAlto: planchaAlto,
            cortes: cortes,
            retazos: retazos,
          ),
        ],
      ),
    );
  }

  Widget _resumenResultadoAluminio(
    String nombre,
    Map<String, dynamic>? resultado,
    double barraLargo,
  ) {
    if (resultado == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text('$nombre: sin medidas válidas.'),
      );
    }
    if (resultado['success'] != true) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          '$nombre: ${resultado['message'] ?? resultado['error'] ?? 'no se pudo optimizar'}',
          style: const TextStyle(color: Colors.red),
        ),
      );
    }
    final barras = resultado['barras'] as List<dynamic>? ?? [];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(nombre, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          const SizedBox(height: 6),
          for (var i = 0; i < barras.length; i++)
            _barraCard(i + 1, barras[i] as Map<String, dynamic>, barraLargo),
        ],
      ),
    );
  }

  Widget _barraCard(int numero, Map<String, dynamic> barra, double barraLargo) {
    final cortes = barra['cortes'] as List<dynamic>? ?? [];
    final eficiencia = barra['eficiencia'];
    final retazo = (barra['retazo'] as num?)?.toDouble() ?? 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Barra $numero — ${cortes.length} corte(s)'
            '${eficiencia != null ? ' · eficiencia $eficiencia%' : ''}',
            style: const TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 4),
          BarraCorteDiagram(largoBarra: barraLargo, cortes: cortes, retazo: retazo),
        ],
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
