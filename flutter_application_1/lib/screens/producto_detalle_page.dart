import 'package:flutter/material.dart';
import 'package:flutter_application_1/models/almacen_model.dart';
import 'package:flutter_application_1/screens/agregar_producto_page.dart';
import 'package:flutter_application_1/services/almacen_service.dart';
import 'package:flutter_application_1/services/producto_action_service.dart';

const Map<String, String> _formasProducto = {
  'L': 'L (Ángulo)',
  'U': 'U (Canal)',
  'H': 'H (Cruceta)',
  'riel': 'Riel',
  'otro': 'Otro',
};

class ProductoDetallePage extends StatefulWidget {
  final Producto producto;
  final String? categoriaNombre;

  const ProductoDetallePage({
    super.key,
    required this.producto,
    this.categoriaNombre,
  });

  @override
  State<ProductoDetallePage> createState() => _ProductoDetallePageState();
}

class _ProductoDetallePageState extends State<ProductoDetallePage> {
  final ProductoActionService _actionService = ProductoActionService();
  final AlmacenService _almacenService = AlmacenService();
  bool _deleting = false;
  Map<String, dynamic>? _detalle;
  bool _cargandoDetalle = true;
  // Ubicación en almacén: no viene en el Producto pasado por navegación
  // (ese objeto sale de un listado/búsqueda, que no la incluye), así que se
  // pide aparte con /obtener/<id>, igual que las especificaciones técnicas.
  String? _fila;
  String? _columna;

  @override
  void initState() {
    super.initState();
    _cargarDetalle();
    _cargarUbicacionAlmacen();
  }

  Future<void> _cargarDetalle() async {
    final id = widget.producto.id;
    if (id == null) {
      setState(() => _cargandoDetalle = false);
      return;
    }
    final detalle = await _almacenService.obtenerDetalleProducto(id);
    if (!mounted) return;
    setState(() {
      _detalle = detalle;
      _cargandoDetalle = false;
    });
  }

  Future<void> _cargarUbicacionAlmacen() async {
    final id = widget.producto.id;
    if (id == null) return;
    final resp = await _almacenService.obtenerProductoporId(id);
    if (!mounted || !resp.success || resp.data == null) return;
    setState(() {
      _fila = resp.data!.fila;
      _columna = resp.data!.columna;
    });
  }

  /// Especificaciones técnicas presentes (etiqueta -> valor formateado),
  /// en el mismo orden en que se muestran los campos al agregar/editar.
  List<MapEntry<String, String>> _especificaciones() {
    final d = _detalle;
    if (d == null) return [];

    String? texto(String campo) {
      final valor = d[campo];
      if (valor == null) return null;
      final t = valor.toString().trim();
      return t.isEmpty ? null : t;
    }

    final entradas = <MapEntry<String, String>>[];
    void agregar(String etiqueta, String? valor) {
      if (valor != null) entradas.add(MapEntry(etiqueta, valor));
    }

    agregar('Plancha ancho (cm)', texto('plancha_ancho_cm'));
    agregar('Plancha alto (cm)', texto('plancha_alto_cm'));
    agregar('Espesor (mm)', texto('espesor_mm'));
    agregar('Rebaje (mm)', texto('rebaje_mm'));
    agregar('Cara visible (mm)', texto('cara_visible_mm'));
    agregar('Canal ancho (mm)', texto('canal_ancho_mm'));
    agregar('Largo de barra (cm)', texto('barra_largo_cm'));
    agregar('Tolerancia (mm)', texto('tolerancia_mm'));
    final forma = texto('forma');
    agregar('Forma', forma != null ? (_formasProducto[forma] ?? forma) : null);
    agregar('Serie', texto('serie'));
    agregar('Uso / servicio', texto('uso_servicio'));

    return entradas;
  }

  Future<void> _confirmEliminar() async {
    setState(() => _deleting = true);
    final deleted = await _actionService.confirmarYEliminarProducto(
      context,
      widget.producto,
    );
    if (!mounted) return;
    setState(() => _deleting = false);
    if (deleted) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _editar() async {
    final refreshed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AgregarProductoUI(
          onProductoAgregado: () {},
          producto: widget.producto,
        ),
      ),
    );

    if (!mounted) return;
    if (refreshed == true) {
      Navigator.of(context).pop(true);
    }
  }

  String _ubicacionAlmacenTexto() {
    final fila = _fila?.trim() ?? '';
    final columna = _columna?.trim() ?? '';
    if (fila.isEmpty && columna.isEmpty) return 'No especificado';
    if (fila.isNotEmpty && columna.isNotEmpty) {
      return 'Fila $fila, Columna $columna';
    }
    return fila.isNotEmpty ? 'Fila $fila' : 'Columna $columna';
  }

  String _safeText(dynamic value, {String fallback = 'No especificado'}) {
    if (value == null) return fallback;
    final text = value.toString().trim();
    if (text.isEmpty) return fallback;
    return text;
  }

  String _money(double value) => 'S/ ${value.toStringAsFixed(2)}';

  @override
  Widget build(BuildContext context) {
    final p = widget.producto;
    final imageUrl = p.imagen?.trim();
    final hasImage = imageUrl != null && imageUrl.isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      appBar: AppBar(
        title: const Text('Detalle del producto'),
        actions: [
          IconButton(
            onPressed: _deleting ? null : _editar,
            tooltip: 'Editar producto',
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            onPressed: _deleting ? null : _confirmEliminar,
            tooltip: 'Eliminar producto',
            icon: _deleting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(18),
                    ),
                    child: SizedBox(
                      height: 240,
                      child: hasImage
                          ? Image.network(
                              imageUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => _imageFallback(),
                            )
                          : _imageFallback(),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _safeText(p.nombre, fallback: 'Producto sin nombre'),
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            _chipDato(
                              icon: Icons.qr_code_2,
                              texto: _safeText(p.codigo),
                            ),
                            _chipDato(
                              icon: Icons.category_outlined,
                              texto: _safeText(widget.categoriaNombre),
                            ),
                            _chipDato(
                              icon: Icons.straighten,
                              texto: _safeText(p.grosor),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: _resumenDato(
                                titulo: 'Precio del sistema',
                                valor: p.precio != null
                                    ? _money(p.precio!)
                                    : 'No especificado',
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _resumenDato(
                                titulo: 'Cantidad',
                                valor:
                                    p.cantidad?.toString() ?? 'No especificado',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _sectionCard(
              title: 'Informacion general',
              children: [
                _infoTile('Nombre', _safeText(p.nombre)),
                _infoTile('Codigo', _safeText(p.codigo)),
                _infoTile('Categoria', _safeText(widget.categoriaNombre)),
                _infoTile('Grosor', _safeText(p.grosor)),
                _infoTile(
                  'Precio del sistema',
                  p.precio != null ? _money(p.precio!) : 'No especificado',
                ),
                if (p.precioTienda != null)
                  _infoTile('Precio en tienda', _money(p.precioTienda!)),
                _infoTile(
                  'Cantidad',
                  p.cantidad?.toString() ?? 'No especificado',
                ),
                _infoTile('Ubicación en almacén', _ubicacionAlmacenTexto()),
              ],
            ),
            if (_cargandoDetalle) ...[
              const SizedBox(height: 16),
              const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ] else if (_especificaciones().isNotEmpty) ...[
              const SizedBox(height: 16),
              _sectionCard(
                title: 'Especificaciones técnicas',
                children: [
                  for (final e in _especificaciones()) _infoTile(e.key, e.value),
                ],
              ),
            ],
            const SizedBox(height: 16),
            _sectionCard(
              title: 'Descripcion',
              children: [
                Text(
                  _safeText(p.descripcion),
                  style: const TextStyle(fontSize: 14.5, height: 1.45),
                ),
              ],
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _deleting ? null : _editar,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Editar producto'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _deleting ? null : _confirmEliminar,
              icon: const Icon(Icons.delete_outline),
              label: Text(_deleting ? 'Eliminando...' : 'Eliminar producto'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _imageFallback() {
    return Container(
      color: const Color(0xFFF0F1F5),
      alignment: Alignment.center,
      child: const Icon(
        Icons.inventory_2_outlined,
        size: 72,
        color: Colors.grey,
      ),
    );
  }

  Widget _chipDato({required IconData icon, required String texto}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F1EE),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: const Color(0xFF9D2612)),
          const SizedBox(width: 8),
          Text(texto, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _resumenDato({required String titulo, required String valor}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE7EAF1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: TextStyle(
              color: Colors.grey.shade600,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            valor,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard({required String title, required List<Widget> children}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }

  Widget _infoTile(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 155,
            child: Text(
              label,
              style: TextStyle(
                color: Colors.grey.shade600,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
