import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

import 'package:flutter_application_1/services/almacen_service.dart';
import 'package:flutter_application_1/services/categoria_service.dart';
import 'package:flutter_application_1/models/almacen_model.dart';
import 'package:flutter_application_1/models/categoria_model.dart';

// ── Límites y formatos de entrada por campo ─────────────────────────────────
// Se aplican mientras el usuario escribe (evitan tipear caracteres inválidos,
// p.ej. guiones en campos numéricos) y se re-verifican antes de guardar.
const int _kCodigoMaxLen = 50;
const int _kDescripcionMaxLen = 500;
const int _kSerieMaxLen = 50;
// Ancho/alto de plancha (vidrio) y largo de barra (aluminio): máximo 5 metros.
const double _kMedidaLargaMaxCm = 500;
// El resto de campos técnicos (y grosor) se guardan en columnas numeric(6,2):
// el máximo absoluto que aceptan es 9999.99. Validar esto antes de guardar
// evita el error crudo de la base de datos ("numeric field overflow").
const double _kMedidaCortaMax = 9999.99;

// Número válido: admite 0, pero rechaza ceros redundantes a la izquierda
// (ej. "000000", "007"). Sí admite decimales (ej. "0.5").
final RegExp _kFormatoNumero = RegExp(r'^(0|[1-9]\d*)(\.\d+)?$');

final List<TextInputFormatter> _fCodigo = [
  FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9._-]')),
  LengthLimitingTextInputFormatter(_kCodigoMaxLen),
];
final List<TextInputFormatter> _fCantidad = [
  FilteringTextInputFormatter.digitsOnly,
  LengthLimitingTextInputFormatter(9),
];
final List<TextInputFormatter> _fPrecio = [
  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
  LengthLimitingTextInputFormatter(12),
];
// Grosor en milímetros: número desde 0, sin guiones ni letras.
final List<TextInputFormatter> _fGrosor = [
  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
  LengthLimitingTextInputFormatter(10),
];
final List<TextInputFormatter> _fDescripcion = [
  LengthLimitingTextInputFormatter(_kDescripcionMaxLen),
];
// Fila/columna del almacén: identificadores cortos (ej. "A", "3", "B2").
final List<TextInputFormatter> _fUbicacion = [
  FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
  LengthLimitingTextInputFormatter(10),
];
final List<TextInputFormatter> _fNumeroTecnico = [
  // Números positivos con decimales; sin signo negativo.
  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
  LengthLimitingTextInputFormatter(10),
];
final List<TextInputFormatter> _fSerie = [
  LengthLimitingTextInputFormatter(_kSerieMaxLen),
];

class AgregarProductoUI extends StatefulWidget {
  final VoidCallback onProductoAgregado;
  final Producto? producto;

  const AgregarProductoUI({
    super.key,
    required this.onProductoAgregado,
    this.producto,
  });

  @override
  State<AgregarProductoUI> createState() => _AgregarProductoUIState();
}

class _AgregarProductoUIState extends State<AgregarProductoUI> {
  late TextEditingController _nombreController;
  late TextEditingController _codigoController;
  late TextEditingController _cantidadController;
  late TextEditingController _precioController;
  late TextEditingController _precioTiendaController;
  late TextEditingController _grosorController;
  late TextEditingController _descripcionController;
  late TextEditingController _filaController;
  late TextEditingController _columnaController;

  // Especificaciones técnicas (vidrio/aluminio) — misma lógica que el sitio web
  late TextEditingController _planchaAnchoController;
  late TextEditingController _planchaAltoController;
  late TextEditingController _espesorController;
  late TextEditingController _toleranciaController;
  late TextEditingController _rebajeController;
  late TextEditingController _largoBarraController;
  late TextEditingController _serieController;
  String? _formaSeleccionada;

  String? _categoriaSeleccionada;
  List<Categoria> _categorias = [];
  bool _cargandoCategorias = false;
  Uint8List? _imagenBytes;
  String? _imagenFilename;
  bool _cargando = false;
  bool _editing = false;
  String? _productId;

  final AlmacenService _almacenService = AlmacenService();
  final CategoriaService _categoriaService = CategoriaService();

  @override
  void initState() {
    super.initState();
    _nombreController = TextEditingController();
    _codigoController = TextEditingController();
    _cantidadController = TextEditingController(text: '1');
    _precioController = TextEditingController();
    _precioTiendaController = TextEditingController();
    _grosorController = TextEditingController();
    _descripcionController = TextEditingController();
    _filaController = TextEditingController();
    _columnaController = TextEditingController();
    _planchaAnchoController = TextEditingController();
    _planchaAltoController = TextEditingController();
    _espesorController = TextEditingController();
    _toleranciaController = TextEditingController();
    _rebajeController = TextEditingController();
    _largoBarraController = TextEditingController();
    _serieController = TextEditingController();
    _categoriaSeleccionada = null;
    // si hay producto, entrar en modo edición y rellenar campos
    if (widget.producto != null) {
      _editing = true;
      final p = widget.producto!;
      _productId = p.id;
      _nombreController.text = p.nombre;
      _codigoController.text = p.codigo ?? '';
      _cantidadController.text = (p.cantidad ?? 1).toString();
      _precioController.text = p.precio != null ? p.precio.toString() : '';
      _precioTiendaController.text =
          p.precioTienda != null ? p.precioTienda.toString() : '';
      _grosorController.text = p.grosor ?? '';
      _descripcionController.text = p.descripcion ?? '';
      // Nota: _categoriaSeleccionada se establece después de cargar categorías
      // imagen is shown from URL when editing; user can choose new one
      _cargarDetalleTecnico(p.id);
      _cargarUbicacionAlmacen(p.id);
    }
    _cargarCategorias();
    // Se agrega después de precargar edición para no disparar el recálculo
    // con el valor ya guardado en base de datos.
    _precioTiendaController.addListener(_actualizarPrecioSistemaDesdeTienda);
  }

  /// El precio del sistema se recalcula solo a partir del precio de tienda +
  /// la comisión de Mercado Pago (3.49% + S/ 1.00), para que la empresa
  /// reciba el precio de tienda íntegro tras la comisión.
  void _actualizarPrecioSistemaDesdeTienda() {
    final valor = double.tryParse(_precioTiendaController.text.trim());
    if (valor != null && valor > 0) {
      final calculado = (valor * 1.0349 + 1).toStringAsFixed(2);
      if (_precioController.text != calculado) {
        _precioController.text = calculado;
      }
    }
  }

  /// El objeto `Producto` recibido al entrar en modo edición viene de un
  /// listado/búsqueda, que no trae fila/columna (solo `/obtener/{id}` las
  /// incluye). Se pide el producto completo para precargar esos campos.
  Future<void> _cargarUbicacionAlmacen(String? productoId) async {
    if (productoId == null) return;
    final resp = await _almacenService.obtenerProductoporId(productoId);
    if (!mounted || !resp.success || resp.data == null) return;
    setState(() {
      _filaController.text = resp.data!.fila ?? '';
      _columnaController.text = resp.data!.columna ?? '';
    });
  }

  Future<void> _cargarDetalleTecnico(String? productoId) async {
    if (productoId == null) return;
    final detalle = await _almacenService.obtenerDetalleProducto(productoId);
    if (detalle == null || !mounted) return;
    setState(() {
      _planchaAnchoController.text = detalle['plancha_ancho_cm']?.toString() ?? '';
      _planchaAltoController.text = detalle['plancha_alto_cm']?.toString() ?? '';
      _espesorController.text = detalle['espesor_mm']?.toString() ?? '';
      _toleranciaController.text = detalle['tolerancia_mm']?.toString() ?? '';
      _rebajeController.text = detalle['rebaje_mm']?.toString() ?? '';
      _largoBarraController.text = detalle['barra_largo_cm']?.toString() ?? '';
      _serieController.text = detalle['serie']?.toString() ?? '';
      _formaSeleccionada = detalle['forma']?.toString();
    });
  }

  void _limpiarCamposTecnicos() {
    _planchaAnchoController.clear();
    _planchaAltoController.clear();
    _espesorController.clear();
    _toleranciaController.clear();
    _rebajeController.clear();
    _largoBarraController.clear();
    _serieController.clear();
    _formaSeleccionada = null;
  }

  Categoria? get _categoriaObj {
    for (final c in _categorias) {
      if (c.id == _categoriaSeleccionada) return c;
    }
    return null;
  }

  String get _categoriaNombreNormalizado =>
      _categoriaObj?.descripcion.toLowerCase() ?? '';
  bool get _esVidrio => _categoriaNombreNormalizado.contains('vidrio');
  bool get _esAluminio => _categoriaNombreNormalizado.contains('aluminio');

  Future<void> _cargarCategorias() async {
    setState(() => _cargandoCategorias = true);
    final cats = await _categoriaService.obtenerCategorias();
    // ignore: avoid_print
    print('categorias recibidas: $cats');
    if (cats.isNotEmpty) {
      setState(() {
        _categorias = cats;
        // Si estamos en modo edición, ahora establecer la categoría correcta
        if (_editing && widget.producto != null) {
          final categoriaId = widget.producto!.categoriaId;
          if (categoriaId != null && cats.any((c) => c.id == categoriaId)) {
            _categoriaSeleccionada = categoriaId;
          } else {
            _categoriaSeleccionada = null;
          }
        }
      });
    } else {
      // si falla la obtención, mostrar mensaje de error
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudieron cargar categorías')),
        );
      }
    }
    setState(() => _cargandoCategorias = false);
  }

  @override
  void dispose() {
    _nombreController.dispose();
    _codigoController.dispose();
    _cantidadController.dispose();
    _precioController.dispose();
    _precioTiendaController.removeListener(_actualizarPrecioSistemaDesdeTienda);
    _precioTiendaController.dispose();
    _grosorController.dispose();
    _descripcionController.dispose();
    _filaController.dispose();
    _columnaController.dispose();
    _planchaAnchoController.dispose();
    _planchaAltoController.dispose();
    _espesorController.dispose();
    _toleranciaController.dispose();
    _rebajeController.dispose();
    _largoBarraController.dispose();
    _serieController.dispose();
    super.dispose();
  }

  Future<void> _seleccionarImagen() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: false,
      withData: true,
    );

    if (result != null && result.files.isNotEmpty) {
      final file = result.files.first;
      final bytes = file.bytes;
      if (bytes != null) {
        setState(() {
          _imagenBytes = bytes;
          _imagenFilename = file.name;
        });
      }
    }
  }

  Future<void> _tomarFoto() async {
    final picker = ImagePicker();
    final XFile? pickedFile = await picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 80,
    );

    if (pickedFile != null) {
      final bytes = await pickedFile.readAsBytes();
      setState(() {
        _imagenBytes = bytes;
        _imagenFilename = pickedFile.name;
      });
    }
  }

  void _limpiarFormulario() {
    _nombreController.clear();
    _codigoController.clear();
    _cantidadController.text = '1';
    _precioController.clear();
    _precioTiendaController.clear();
    _grosorController.clear();
    _descripcionController.clear();
    _filaController.clear();
    _columnaController.clear();
    _limpiarCamposTecnicos();
    setState(() {
      // No se resetea la categoría: al registrar varios productos seguidos
      // (caso más común) se mantiene seleccionada para no forzar a
      // elegirla de nuevo en cada alta.
      _imagenBytes = null;
      _imagenFilename = null;
    });
  }

  /// Valida un campo numérico de medida (mm/cm): admite 0, rechaza formatos
  /// con ceros redundantes (ej. "000000") y, si se indica [maximo], lo respeta.
  String? _validarNumeroMedida(
    String etiqueta,
    TextEditingController controller, {
    double? maximo,
    String? maximoDesc,
  }) {
    final texto = controller.text.trim();
    if (texto.isEmpty) return null;
    if (!_kFormatoNumero.hasMatch(texto)) {
      return '$etiqueta tiene un formato inválido';
    }
    if (maximo != null && double.parse(texto) > maximo) {
      final detalle = maximoDesc != null ? ' ($maximoDesc)' : '';
      final maximoTxt = maximo == maximo.roundToDouble()
          ? maximo.toStringAsFixed(0)
          : maximo.toString();
      return '$etiqueta no puede superar $maximoTxt$detalle';
    }
    return null;
  }

  /// Valida los campos técnicos (vidrio/aluminio) que estén visibles según
  /// la categoría seleccionada. Devuelve el mensaje de error o null si todo
  /// está bien.
  String? _validarCamposTecnicos() {
    // Ancho/alto de plancha (vidrio) y largo de barra (aluminio): mismo
    // límite de 5 metros.
    final camposLargos = <String, TextEditingController>{};
    final camposCortos = <String, TextEditingController>{};

    if (_esVidrio) {
      camposLargos.addAll({
        'Plancha ancho': _planchaAnchoController,
        'Plancha alto': _planchaAltoController,
      });
      camposCortos.addAll({
        'Espesor': _espesorController,
        'Tolerancia': _toleranciaController,
      });
    } else if (_esAluminio) {
      camposLargos.addAll({'Largo barra': _largoBarraController});
      camposCortos.addAll({
        'Rebaje': _rebajeController,
        'Tolerancia': _toleranciaController,
      });
    }

    for (final entry in camposLargos.entries) {
      final error = _validarNumeroMedida(
        entry.key,
        entry.value,
        maximo: _kMedidaLargaMaxCm,
        maximoDesc: '5 metros',
      );
      if (error != null) return error;
    }
    for (final entry in camposCortos.entries) {
      final error = _validarNumeroMedida(
        entry.key,
        entry.value,
        maximo: _kMedidaCortaMax,
      );
      if (error != null) return error;
    }

    if (_esAluminio) {
      final serie = _serieController.text.trim();
      if (serie.length > _kSerieMaxLen) {
        return 'La serie no puede superar $_kSerieMaxLen caracteres';
      }
    }

    return null;
  }

  Future<void> _agregarProducto() async {
    // Evita envíos duplicados: si el usuario toca el botón varias veces muy
    // rápido, cada toque puede invocar este método antes de que la UI
    // alcance a repintarse con el botón deshabilitado (onPressed se resuelve
    // en el build anterior). Sin este guard, eso genera productos repetidos.
    if (_cargando) return;

    final nombre = _nombreController.text.trim();
    final codigo = _codigoController.text.trim();
    final descripcion = _descripcionController.text.trim();
    final grosor = _grosorController.text.trim();

    if (nombre.isEmpty) {
      _snack("Ingresa el nombre del producto");
      return;
    }

    final tieneImagenExistente =
        _editing && (widget.producto?.imagen?.isNotEmpty ?? false);
    if (_imagenBytes == null && !tieneImagenExistente) {
      _snack("Selecciona una imagen del producto");
      return;
    }

    if (_categoriaSeleccionada == null) {
      _snack("Selecciona una categoría");
      return;
    }

    final cantidadTexto = _cantidadController.text.trim();
    final cantidad = int.tryParse(cantidadTexto);
    if (cantidadTexto.isEmpty || cantidad == null || cantidad < 1) {
      _snack("La cantidad debe ser un número entero mayor o igual a 1");
      return;
    }

    final precioTexto = _precioController.text.trim();
    final precio = double.tryParse(precioTexto);
    if (precioTexto.isEmpty || precio == null || precio <= 0) {
      _snack("El precio debe ser un número mayor a 0");
      return;
    }

    final precioTiendaTexto = _precioTiendaController.text.trim();
    double? precioTienda;
    if (precioTiendaTexto.isNotEmpty) {
      precioTienda = double.tryParse(precioTiendaTexto);
      if (precioTienda == null || precioTienda <= 0) {
        _snack("El precio en tienda debe ser un número mayor a 0");
        return;
      }
    }

    if (codigo.isNotEmpty && !RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(codigo)) {
      _snack(
        "El código solo puede contener letras, números, puntos, guiones y guiones bajos",
      );
      return;
    }
    if (codigo.length > _kCodigoMaxLen) {
      _snack("El código no puede superar $_kCodigoMaxLen caracteres");
      return;
    }

    if (grosor.isNotEmpty) {
      if (!_kFormatoNumero.hasMatch(grosor)) {
        _snack("El grosor tiene un formato inválido");
        return;
      }
      if (double.parse(grosor) > _kMedidaCortaMax) {
        _snack("El grosor no puede superar ${_kMedidaCortaMax.toStringAsFixed(2)}");
        return;
      }
    }

    if (descripcion.length > _kDescripcionMaxLen) {
      _snack("La descripción no puede superar $_kDescripcionMaxLen caracteres");
      return;
    }

    final errorTecnico = _validarCamposTecnicos();
    if (errorTecnico != null) {
      _snack(errorTecnico);
      return;
    }

    setState(() => _cargando = true);

    try {
      if (codigo.isNotEmpty) {
        final existeCodigo = await _almacenService.existeCodigoProducto(
          codigo,
          excluirProductoId: _editing ? _productId : null,
        );
        if (existeCodigo) {
          _snack('El codigo "$codigo" ya existe. Usa otro codigo.');
          return;
        }
      }

      String? campo(TextEditingController c) =>
          c.text.trim().isEmpty ? null : c.text.trim();

      final request = CrearProductoRequest(
        nombre: nombre,
        descripcion: descripcion.isEmpty ? null : descripcion,
        categoriaId: _categoriaSeleccionada,
        precio: precio,
        precioTienda: precioTienda,
        cantidad: cantidad,
        codigo: codigo.isEmpty ? null : codigo,
        grosor: grosor.isEmpty ? null : grosor,
        planchaAnchoCm: _esVidrio ? campo(_planchaAnchoController) : null,
        planchaAltoCm: _esVidrio ? campo(_planchaAltoController) : null,
        espesorMm: _esVidrio ? campo(_espesorController) : null,
        toleranciaMm: (_esVidrio || _esAluminio) ? campo(_toleranciaController) : null,
        rebajeMm: _esAluminio ? campo(_rebajeController) : null,
        barraLargoCm: _esAluminio ? campo(_largoBarraController) : null,
        serie: _esAluminio ? campo(_serieController) : null,
        forma: _esAluminio ? _formaSeleccionada : null,
        fila: campo(_filaController),
        columna: campo(_columnaController),
      );
      if (_editing && _productId != null) {
        final resp = await _almacenService.actualizarProductoConImagen(
          _productId!,
          request,
          imageBytes: _imagenBytes,
          filename: _imagenFilename,
        );

        if (resp.success) {
          widget.onProductoAgregado();
          _snack("Producto actualizado correctamente");
          // si venimos por navegación, volver con true
          if (Navigator.canPop(context)) Navigator.of(context).pop(true);
        } else {
          _snack("Error al actualizar producto: ${resp.message}");
        }
      } else {
        final resp = await _almacenService.crearProducto(
          request,
          imageBytes: _imagenBytes,
          filename: _imagenFilename,
        );

        if (resp.success) {
          _limpiarFormulario();
          widget.onProductoAgregado();
          _snack("Producto agregado correctamente");
        } else {
          _snack("Error al agregar producto: ${resp.message}");
        }
      }
    } catch (e) {
      _snack("Error al agregar producto");
    } finally {
      if (mounted) {
        setState(() => _cargando = false);
      }
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = _editing;
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      body: SafeArea(
        child: Column(
          children: [
            // ── Header ──────────────────────────────────────────────
            Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: Color(0xFF9D2612),
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(28),
                  bottomRight: Radius.circular(28),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
              child: Row(
                children: [
                  const Icon(
                    Icons.inventory_2_outlined,
                    color: Colors.white,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEditing ? 'EDITAR PRODUCTO' : 'NUEVO PRODUCTO',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 17,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isEditing
                              ? 'Modifica los datos del producto'
                              : 'Completa los datos para registrar',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // ── Formulario ──────────────────────────────────────────
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 18,
                ),
                child: Column(
                  children: [
                    // Sección imagen (arriba, grande)
                    _SeccionImagen(
                      imagenBytes: _imagenBytes,
                      imagenUrl: isEditing ? widget.producto?.imagen : null,
                      onGaleria: _seleccionarImagen,
                      onCamara: _tomarFoto,
                    ),

                    const SizedBox(height: 16),

                    // Sección datos principales
                    _Seccion(
                      titulo: 'Información del producto',
                      icono: Icons.info_outline,
                      children: [
                        _Campo(
                          label: 'Nombre del Producto *',
                          hint: 'Ej. Vidrio Templado',
                          controller: _nombreController,
                          icono: Icons.label_outline,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _Campo(
                                label: 'Código',
                                hint: 'VT-001',
                                controller: _codigoController,
                                icono: Icons.qr_code,
                                inputFormatters: _fCodigo,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _Campo(
                                label: 'Grosor (mm)',
                                hint: 'Ej. 6',
                                controller: _grosorController,
                                icono: Icons.straighten,
                                tipo: const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                inputFormatters: _fGrosor,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _Campo(
                                label: 'Cantidad *',
                                hint: '1',
                                controller: _cantidadController,
                                icono: Icons.numbers,
                                tipo: TextInputType.number,
                                inputFormatters: _fCantidad,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _Campo(
                                label: 'Precio del sistema *',
                                hint: '0.00',
                                controller: _precioController,
                                icono: Icons.attach_money,
                                tipo: const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                inputFormatters: _fPrecio,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _Campo(
                          label: 'Precio en tienda (opcional)',
                          hint: '0.00',
                          controller: _precioTiendaController,
                          icono: Icons.storefront_outlined,
                          tipo: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: _fPrecio,
                        ),
                      ],
                    ),

                    const SizedBox(height: 14),

                    // Sección categoría
                    _Seccion(
                      titulo: 'Clasificación',
                      icono: Icons.category_outlined,
                      children: [_dropdown()],
                    ),

                    if (_esVidrio || _esAluminio) ...[
                      const SizedBox(height: 14),
                      // Sección especificaciones técnicas (según categoría)
                      _Seccion(
                        titulo: _esVidrio
                            ? 'Especificaciones (vidrio)'
                            : 'Especificaciones (aluminio)',
                        icono: Icons.straighten,
                        children: [_camposTecnicos()],
                      ),
                    ],

                    const SizedBox(height: 14),

                    // Sección ubicación en almacén
                    _Seccion(
                      titulo: 'Ubicación en almacén',
                      icono: Icons.grid_view_outlined,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _Campo(
                                label: 'Fila',
                                hint: 'Ej. A',
                                controller: _filaController,
                                icono: Icons.table_rows_outlined,
                                inputFormatters: _fUbicacion,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _Campo(
                                label: 'Columna',
                                hint: 'Ej. 3',
                                controller: _columnaController,
                                icono: Icons.view_column_outlined,
                                inputFormatters: _fUbicacion,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),

                    const SizedBox(height: 14),

                    // Sección descripción
                    _Seccion(
                      titulo: 'Descripción',
                      icono: Icons.notes,
                      children: [
                        _Campo(
                          label: 'Descripción (opcional)',
                          hint: 'Escribe una descripción...',
                          controller: _descripcionController,
                          icono: Icons.text_fields,
                          maxLines: 3,
                          inputFormatters: _fDescripcion,
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),

                    // Botones
                    Row(
                      children: [
                        // Limpiar (solo en modo crear)
                        if (!isEditing) ...[
                          Expanded(
                            flex: 2,
                            child: OutlinedButton.icon(
                              onPressed: _limpiarFormulario,
                              icon: const Icon(
                                Icons.refresh,
                                color: Color(0xFF9D2612),
                              ),
                              label: const Text(
                                'Limpiar',
                                style: TextStyle(color: Color(0xFF9D2612)),
                              ),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                side: const BorderSide(
                                  color: Color(0xFF9D2612),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          flex: 3,
                          child: ElevatedButton.icon(
                            onPressed: _cargando ? null : _agregarProducto,
                            icon: _cargando
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Icon(
                                    isEditing
                                        ? Icons.save_outlined
                                        : Icons.add_circle_outline,
                                    color: Colors.white,
                                  ),
                            label: Text(
                              isEditing ? 'Guardar cambios' : 'Agregar',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF9D2612),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              elevation: 3,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dropdown() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFDDE3EC)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _categoriaSeleccionada,
          isExpanded: true,
          icon: const Icon(Icons.expand_more, color: Color(0xFF9D2612)),
          hint: const Text(
            'Seleccionar categoría',
            style: TextStyle(color: Colors.grey),
          ),
          items: [
            if (_cargandoCategorias)
              const DropdownMenuItem(value: '', child: Text('Cargando...'))
            else
              ..._categorias.map((c) {
                return DropdownMenuItem(
                  value: c.id,
                  child: Text(c.descripcion),
                );
              }).toList(),
          ],
          onChanged: (v) => setState(() => _categoriaSeleccionada = v),
        ),
      ),
    );
  }

  Widget _campoTecnico({
    required String label,
    required String hint,
    required TextEditingController controller,
  }) {
    return _Campo(
      label: label,
      hint: hint,
      controller: controller,
      icono: Icons.straighten,
      tipo: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: _fNumeroTecnico,
    );
  }

  Widget _camposTecnicos() {
    final campos = <Widget>[];

    if (_esVidrio) {
      campos.addAll([
        _campoTecnico(
          label: 'Plancha ancho (cm) · máx. 500',
          hint: 'Ej. 250',
          controller: _planchaAnchoController,
        ),
        _campoTecnico(
          label: 'Plancha alto (cm) · máx. 500',
          hint: 'Ej. 180',
          controller: _planchaAltoController,
        ),
        _campoTecnico(
          label: 'Espesor (mm)',
          hint: 'Ej. 6',
          controller: _espesorController,
        ),
        _campoTecnico(
          label: 'Tolerancia (mm)',
          hint: 'Ej. 1',
          controller: _toleranciaController,
        ),
      ]);
    } else if (_esAluminio) {
      campos.addAll([
        _campoTecnico(
          label: 'Rebaje (mm)',
          hint: 'Ej. 2',
          controller: _rebajeController,
        ),
        _campoTecnico(
          label: 'Largo barra (cm) · máx. 500',
          hint: 'Ej. 250',
          controller: _largoBarraController,
        ),
        _campoTecnico(
          label: 'Tolerancia (mm)',
          hint: 'Ej. 1',
          controller: _toleranciaController,
        ),
        _Campo(
          label: 'Serie',
          hint: 'Ej. Serie 20',
          controller: _serieController,
          icono: Icons.tag,
          inputFormatters: _fSerie,
        ),
        _formaDropdown(),
      ]);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final campo in campos) ...[
          campo,
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _formaDropdown() {
    const opciones = {
      'L': 'L (Ángulo)',
      'U': 'U (Canal)',
      'H': 'H (Cruceta)',
      'riel': 'Riel',
      'otro': 'Otro',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Forma',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Color(0xFF4A5568),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFF7F9FC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFDDE3EC)),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: _formaSeleccionada,
              isExpanded: true,
              icon: const Icon(Icons.expand_more, color: Color(0xFF9D2612)),
              hint: const Text('--', style: TextStyle(color: Colors.grey)),
              items: opciones.entries
                  .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                  .toList(),
              onChanged: (v) => setState(() => _formaSeleccionada = v),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Widgets auxiliares ────────────────────────────────────────────────────────

class _Seccion extends StatelessWidget {
  const _Seccion({
    required this.titulo,
    required this.icono,
    required this.children,
  });

  final String titulo;
  final IconData icono;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icono, size: 16, color: const Color(0xFF9D2612)),
              const SizedBox(width: 6),
              Text(
                titulo.toUpperCase(),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF9D2612),
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFEEF1F5)),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

class _Campo extends StatelessWidget {
  const _Campo({
    required this.label,
    required this.hint,
    required this.controller,
    required this.icono,
    this.tipo = TextInputType.text,
    this.maxLines = 1,
    this.inputFormatters,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final IconData icono;
  final TextInputType tipo;
  final int maxLines;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Color(0xFF4A5568),
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: tipo,
          maxLines: maxLines,
          inputFormatters: inputFormatters,
          style: const TextStyle(fontSize: 14),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: Color(0xFFB0BAC9), fontSize: 13),
            prefixIcon: Icon(icono, size: 18, color: const Color(0xFF9D2612)),
            filled: true,
            fillColor: const Color(0xFFF7F9FC),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFDDE3EC)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFDDE3EC)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: Color(0xFF9D2612),
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SeccionImagen extends StatelessWidget {
  const _SeccionImagen({
    required this.imagenBytes,
    required this.imagenUrl,
    required this.onGaleria,
    required this.onCamara,
  });

  final Uint8List? imagenBytes;
  final String? imagenUrl;
  final VoidCallback onGaleria;
  final VoidCallback onCamara;

  @override
  Widget build(BuildContext context) {
    final bool tieneImagen = imagenBytes != null || imagenUrl != null;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          // Área de previsualización / placeholder
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: tieneImagen
                ? Stack(
                    children: [
                      imagenBytes != null
                          ? Image.memory(
                              imagenBytes!,
                              width: double.infinity,
                              height: 190,
                              fit: BoxFit.cover,
                            )
                          : Image.network(
                              imagenUrl!,
                              width: double.infinity,
                              height: 190,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => _placeholder(),
                            ),
                      // Overlay etiqueta
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          color: Colors.black.withOpacity(0.4),
                          child: const Text(
                            'Imagen del producto',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : _placeholder(),
          ),

          // Botones galería / cámara
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: _BtnImagen(
                    icono: Icons.image_outlined,
                    texto: 'Galería',
                    onTap: onGaleria,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _BtnImagen(
                    icono: Icons.camera_alt_outlined,
                    texto: 'Cámara',
                    onTap: onCamara,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _placeholder() {
    return Container(
      width: double.infinity,
      height: 160,
      color: const Color(0xFFF4F6F9),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.add_photo_alternate_outlined,
            size: 44,
            color: Color(0xFFBBCCDA),
          ),
          SizedBox(height: 8),
          Text(
            'Agrega una foto del producto',
            style: TextStyle(color: Color(0xFFAABDCC), fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _BtnImagen extends StatelessWidget {
  const _BtnImagen({
    required this.icono,
    required this.texto,
    required this.onTap,
  });

  final IconData icono;
  final String texto;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xFF9D2612).withOpacity(0.5)),
          borderRadius: BorderRadius.circular(12),
          color: const Color(0xFF9D2612).withOpacity(0.05),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icono, size: 18, color: const Color(0xFF9D2612)),
            const SizedBox(width: 6),
            Text(
              texto,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF9D2612),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
