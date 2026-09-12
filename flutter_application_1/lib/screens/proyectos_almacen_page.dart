import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

import 'package:flutter_application_1/models/proyecto_model.dart';
import 'package:flutter_application_1/services/proyecto_service.dart';

const Color _rojo = Color(0xFF9D2612);
const int _kTipoDescripcionMaxLen = 50;
const int _kImagenMaxBytes = 10 * 1024 * 1024;

void _snack(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

// ─────────────────────────────────────────────────────────────
// Página principal: lista de proyectos/servicios por categoría
// ─────────────────────────────────────────────────────────────
class ProyectosAlmacenPage extends StatefulWidget {
  const ProyectosAlmacenPage({super.key});

  @override
  State<ProyectosAlmacenPage> createState() => _ProyectosAlmacenPageState();
}

class _ProyectosAlmacenPageState extends State<ProyectosAlmacenPage> {
  final ProyectoService _service = ProyectoService();
  List<Proyecto> _proyectos = [];
  List<TipoServicio> _tipos = [];
  bool _cargando = true;
  String? _categoriaSeleccionada;

  @override
  void initState() {
    super.initState();
    _cargarTodo();
  }

  Future<void> _cargarTodo() async {
    setState(() => _cargando = true);
    final proyectos = await _service.obtenerProyectos();
    final tipos = await _service.obtenerTiposServicio();
    if (!mounted) return;
    setState(() {
      _proyectos = proyectos;
      _tipos = tipos;
      _cargando = false;
    });
  }

  List<Proyecto> get _filtrados {
    if (_categoriaSeleccionada == null) return _proyectos;
    return _proyectos
        .where((p) => p.categoria == _categoriaSeleccionada)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final categorias = _proyectos
        .map((p) => p.categoria)
        .whereType<String>()
        .toSet()
        .toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      appBar: AppBar(
        title: const Text(
          'PROYECTOS',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: _rojo,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Tipos de servicio',
            icon: const Icon(Icons.category_outlined, color: Colors.white),
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const TiposServicioPage()),
              );
              _cargarTodo();
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: _rojo,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Nuevo proyecto', style: TextStyle(color: Colors.white)),
        onPressed: () async {
          final creado = await Navigator.of(context).push<bool>(
            MaterialPageRoute(
              builder: (_) => ProyectoFormPage(tipos: _tipos),
            ),
          );
          if (creado == true) _cargarTodo();
        },
      ),
      body: RefreshIndicator(
        onRefresh: _cargarTodo,
        child: _cargando
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  if (categorias.isNotEmpty)
                    SizedBox(
                      height: 44,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        children: [
                          _CategoriaChip(
                            label: 'Todas',
                            selected: _categoriaSeleccionada == null,
                            onTap: () => setState(() => _categoriaSeleccionada = null),
                          ),
                          ...categorias.map(
                            (c) => _CategoriaChip(
                              label: c,
                              selected: _categoriaSeleccionada == c,
                              onTap: () => setState(() => _categoriaSeleccionada = c),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: _filtrados.isEmpty
                        ? ListView(
                            children: const [
                              SizedBox(height: 120),
                              Center(child: Text('No hay proyectos registrados')),
                            ],
                          )
                        : GridView.builder(
                            padding: const EdgeInsets.fromLTRB(10, 6, 10, 90),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                              childAspectRatio: 0.8,
                            ),
                            itemCount: _filtrados.length,
                            itemBuilder: (context, index) {
                              final p = _filtrados[index];
                              return _ProyectoCard(
                                proyecto: p,
                                onTap: () async {
                                  final actualizado = await Navigator.of(context).push<bool>(
                                    MaterialPageRoute(
                                      builder: (_) => ProyectoDetallePage(
                                        proyecto: p,
                                        tipos: _tipos,
                                      ),
                                    ),
                                  );
                                  if (actualizado == true) _cargarTodo();
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _ProyectoCard extends StatelessWidget {
  final Proyecto proyecto;
  final VoidCallback onTap;

  const _ProyectoCard({required this.proyecto, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final tieneImagen = (proyecto.imagen ?? '').startsWith('http');
    return GestureDetector(
      onTap: onTap,
      child: Card(
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned.fill(
              child: tieneImagen
                  ? Image.network(
                      proyecto.imagen!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _placeholder(),
                    )
                  : _placeholder(),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Color(0xDD000000), Colors.transparent],
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(8, 24, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      proyecto.nombre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    if (proyecto.categoria != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        proyecto.categoria!,
                        style: const TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _placeholder() => Container(
        color: const Color(0xFFF0F0F0),
        child: const Icon(Icons.photo_outlined, size: 44, color: Colors.grey),
      );
}

class _CategoriaChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _CategoriaChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? _rojo : Colors.white,
          border: Border.all(color: selected ? _rojo : Colors.grey.shade300),
          borderRadius: BorderRadius.circular(20),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : Colors.black87,
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Detalle de proyecto + botón editar
// ─────────────────────────────────────────────────────────────
class ProyectoDetallePage extends StatelessWidget {
  final Proyecto proyecto;
  final List<TipoServicio> tipos;

  const ProyectoDetallePage({super.key, required this.proyecto, required this.tipos});

  @override
  Widget build(BuildContext context) {
    final tieneImagen = (proyecto.imagen ?? '').startsWith('http');
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      appBar: AppBar(
        title: const Text('DETALLE DEL PROYECTO', style: TextStyle(color: Colors.white)),
        backgroundColor: _rojo,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined, color: Colors.white),
            onPressed: () async {
              final editado = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => ProyectoFormPage(tipos: tipos, proyecto: proyecto),
                ),
              );
              if (editado == true && context.mounted) {
                Navigator.of(context).pop(true);
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: tieneImagen
                ? Image.network(proyecto.imagen!, height: 220, width: double.infinity, fit: BoxFit.cover)
                : Container(
                    height: 220,
                    color: const Color(0xFFE9EDF2),
                    child: const Icon(Icons.photo_outlined, size: 56, color: Colors.grey),
                  ),
          ),
          const SizedBox(height: 18),
          Text(proyecto.nombre, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          if (proyecto.categoria != null)
            Chip(
              label: Text(proyecto.categoria!),
              backgroundColor: _rojo.withOpacity(0.1),
              labelStyle: const TextStyle(color: _rojo, fontWeight: FontWeight.w600),
            ),
          const SizedBox(height: 14),
          if (proyecto.precioEstimado != null) ...[
            _InfoTile(
              icono: Icons.attach_money,
              titulo: 'Precio estimado',
              valor: 'S/ ${proyecto.precioEstimado!.toStringAsFixed(2)}',
            ),
            const SizedBox(height: 10),
          ],
          if (proyecto.descripcion.isNotEmpty)
            _InfoTile(
              icono: Icons.notes,
              titulo: 'Descripción',
              valor: proyecto.descripcion,
            ),
        ],
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final String valor;

  const _InfoTile({required this.icono, required this.titulo, required this.valor});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, color: _rojo, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.grey)),
                const SizedBox(height: 4),
                Text(valor, style: const TextStyle(fontSize: 14)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Formulario: agregar o editar proyecto/servicio
// ─────────────────────────────────────────────────────────────
class ProyectoFormPage extends StatefulWidget {
  final List<TipoServicio> tipos;
  final Proyecto? proyecto;

  const ProyectoFormPage({super.key, required this.tipos, this.proyecto});

  @override
  State<ProyectoFormPage> createState() => _ProyectoFormPageState();
}

class _ProyectoFormPageState extends State<ProyectoFormPage> {
  final ProyectoService _service = ProyectoService();
  late TextEditingController _nombreController;
  late TextEditingController _descripcionController;
  String? _tipoSeleccionado;
  Uint8List? _imagenBytes;
  String? _imagenFilename;
  bool _cargando = false;

  bool get _editando => widget.proyecto != null;

  @override
  void initState() {
    super.initState();
    _nombreController = TextEditingController(text: widget.proyecto?.nombre ?? '');
    _descripcionController = TextEditingController(text: widget.proyecto?.descripcion ?? '');
    _tipoSeleccionado = widget.proyecto?.tipoServicioId;
  }

  @override
  void dispose() {
    _nombreController.dispose();
    _descripcionController.dispose();
    super.dispose();
  }

  Future<void> _seleccionarImagen() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    if (result != null && result.files.isNotEmpty) {
      final bytes = result.files.first.bytes;
      if (bytes != null) {
        setState(() {
          _imagenBytes = bytes;
          _imagenFilename = result.files.first.name;
        });
      }
    }
  }

  Future<void> _tomarFoto() async {
    final picker = ImagePicker();
    final foto = await picker.pickImage(source: ImageSource.camera, imageQuality: 80);
    if (foto != null) {
      final bytes = await foto.readAsBytes();
      setState(() {
        _imagenBytes = bytes;
        _imagenFilename = foto.name;
      });
    }
  }

  Future<void> _guardar() async {
    if (_cargando) return;

    final nombre = _nombreController.text.trim();
    final descripcion = _descripcionController.text.trim();

    if (nombre.isEmpty) {
      _snack(context, 'Ingresa el nombre del proyecto');
      return;
    }

    if (_imagenBytes != null && _imagenBytes!.lengthInBytes > _kImagenMaxBytes) {
      _snack(context, 'La imagen supera el límite de 10MB. Elige una imagen más liviana.');
      return;
    }

    setState(() => _cargando = true);
    try {
      String? imagenUrl;
      if (_imagenBytes != null && _imagenFilename != null) {
        final subida = await _service.subirImagen(
          bytes: _imagenBytes!,
          filename: _imagenFilename!,
          tipo: _tipoSeleccionado,
        );
        if (!subida.success) {
          if (mounted) _snack(context, subida.message ?? 'Error al subir la imagen');
          return;
        }
        imagenUrl = subida.data;
      }

      if (_editando) {
        final resultado = await _service.editarProyecto(
          idServicio: widget.proyecto!.idServicio,
          nombre: nombre,
          descripcion: descripcion,
          tipoServicioId: _tipoSeleccionado ?? '',
          imagenUrl: imagenUrl,
        );
        if (!mounted) return;
        if (resultado.success) {
          _snack(context, 'Proyecto actualizado correctamente');
          Navigator.of(context).pop(true);
        } else {
          _snack(context, resultado.message ?? 'Error al actualizar el proyecto');
        }
      } else {
        final resultado = await _service.crearProyecto(
          nombre: nombre,
          descripcion: descripcion,
          tipoServicioId: _tipoSeleccionado,
          imagenUrl: imagenUrl,
        );
        if (!mounted) return;
        if (resultado.success) {
          _snack(context, 'Proyecto registrado correctamente');
          Navigator.of(context).pop(true);
        } else {
          _snack(context, resultado.message ?? 'Error al registrar el proyecto');
        }
      }
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      appBar: AppBar(
        title: Text(
          _editando ? 'EDITAR PROYECTO' : 'NUEVO PROYECTO',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: _rojo,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SeccionImagenProyecto(
              imagenBytes: _imagenBytes,
              imagenUrl: _editando ? widget.proyecto?.imagen : null,
              onGaleria: _seleccionarImagen,
              onCamara: _tomarFoto,
            ),
            const SizedBox(height: 16),
            const Text('Nombre del proyecto *', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            TextField(
              controller: _nombreController,
              decoration: const InputDecoration(
                hintText: 'Ej. Fachada con ventanas de aluminio',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            const Text('Categoría (tipo de servicio)', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              initialValue: _tipoSeleccionado,
              decoration: const InputDecoration(border: OutlineInputBorder()),
              hint: const Text('Selecciona una categoría'),
              items: widget.tipos
                  .map(
                    (t) => DropdownMenuItem(
                      value: t.idTipo,
                      child: Text(
                        t.precioEstimado > 0
                            ? '${t.descripcion} · S/ ${t.precioEstimado.toStringAsFixed(2)}'
                            : t.descripcion,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _tipoSeleccionado = v),
            ),
            const SizedBox(height: 14),
            const Text('Descripción (opcional)', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            TextField(
              controller: _descripcionController,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: 'Describe el proyecto...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _cargando ? null : _guardar,
                icon: _cargando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : Icon(_editando ? Icons.save_outlined : Icons.add_circle_outline, color: Colors.white),
                label: Text(
                  _editando ? 'Guardar cambios' : 'Registrar proyecto',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _rojo,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SeccionImagenProyecto extends StatelessWidget {
  final Uint8List? imagenBytes;
  final String? imagenUrl;
  final VoidCallback onGaleria;
  final VoidCallback onCamara;

  const _SeccionImagenProyecto({
    required this.imagenBytes,
    required this.imagenUrl,
    required this.onGaleria,
    required this.onCamara,
  });

  @override
  Widget build(BuildContext context) {
    final tieneImagen = imagenBytes != null || (imagenUrl ?? '').isNotEmpty;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: tieneImagen
                ? (imagenBytes != null
                    ? Image.memory(imagenBytes!, width: double.infinity, height: 180, fit: BoxFit.cover)
                    : Image.network(imagenUrl!, width: double.infinity, height: 180, fit: BoxFit.cover))
                : Container(
                    width: double.infinity,
                    height: 160,
                    color: const Color(0xFFF4F6F9),
                    child: const Icon(Icons.add_photo_alternate_outlined, size: 44, color: Color(0xFFBBCCDA)),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onGaleria,
                    icon: const Icon(Icons.image_outlined, size: 18, color: _rojo),
                    label: const Text('Galería', style: TextStyle(color: _rojo)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onCamara,
                    icon: const Icon(Icons.camera_alt_outlined, size: 18, color: _rojo),
                    label: const Text('Cámara', style: TextStyle(color: _rojo)),
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              'Máximo 10MB por imagen',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Gestión de tipos de servicio (categoría + precio estimado)
// ─────────────────────────────────────────────────────────────
class TiposServicioPage extends StatefulWidget {
  const TiposServicioPage({super.key});

  @override
  State<TiposServicioPage> createState() => _TiposServicioPageState();
}

class _TiposServicioPageState extends State<TiposServicioPage> {
  final ProyectoService _service = ProyectoService();
  final TextEditingController _descripcionController = TextEditingController();
  final TextEditingController _precioController = TextEditingController();
  List<TipoServicio> _tipos = [];
  bool _cargando = true;
  bool _guardando = false;
  String? _editandoId;
  final TextEditingController _editPrecioController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _descripcionController.dispose();
    _precioController.dispose();
    _editPrecioController.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    final tipos = await _service.obtenerTiposServicio();
    if (!mounted) return;
    setState(() {
      _tipos = tipos;
      _cargando = false;
    });
  }

  Future<void> _agregar() async {
    final descripcion = _descripcionController.text.trim();
    if (descripcion.isEmpty) {
      _snack(context, 'Ingresa una descripción');
      return;
    }
    if (descripcion.length > _kTipoDescripcionMaxLen) {
      _snack(context, 'La descripción no puede superar $_kTipoDescripcionMaxLen caracteres');
      return;
    }
    final precio = double.tryParse(_precioController.text.trim()) ?? 0;

    setState(() => _guardando = true);
    final resultado = await _service.crearTipoServicio(descripcion: descripcion, precioEstimado: precio);
    if (!mounted) return;
    setState(() => _guardando = false);
    if (resultado.success) {
      _descripcionController.clear();
      _precioController.clear();
      _snack(context, 'Tipo de servicio agregado correctamente');
      _cargar();
    } else {
      _snack(context, resultado.message ?? 'Error al agregar el tipo de servicio');
    }
  }

  Future<void> _guardarEdicion(String id) async {
    final precio = double.tryParse(_editPrecioController.text.trim()) ?? 0;
    final resultado = await _service.editarTipoServicio(idTipo: id, precioEstimado: precio);
    if (!mounted) return;
    if (resultado.success) {
      setState(() => _editandoId = null);
      _snack(context, 'Tipo de servicio actualizado correctamente');
      _cargar();
    } else {
      _snack(context, resultado.message ?? 'Error al actualizar el tipo de servicio');
    }
  }

  Future<void> _eliminar(String id) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Eliminar tipo de servicio'),
        content: const Text('¿Seguro que deseas eliminarlo?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Eliminar')),
        ],
      ),
    );
    if (confirmar != true) return;
    final resultado = await _service.eliminarTipoServicio(id);
    if (!mounted) return;
    if (resultado.success) {
      _snack(context, 'Tipo de servicio eliminado correctamente');
      _cargar();
    } else {
      _snack(context, resultado.message ?? 'Error al eliminar el tipo de servicio');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      appBar: AppBar(
        title: const Text('TIPOS DE SERVICIO', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: _rojo,
        elevation: 0,
      ),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8, offset: const Offset(0, 2))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Nuevo tipo de servicio', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _descripcionController,
                    inputFormatters: [LengthLimitingTextInputFormatter(_kTipoDescripcionMaxLen)],
                    decoration: const InputDecoration(
                      labelText: 'Descripción',
                      hintText: 'Ej. Instalación (máx. 50 caracteres)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _precioController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      LengthLimitingTextInputFormatter(12),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Precio estimado (S/)',
                      hintText: '0.00',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _guardando ? null : _agregar,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _rojo,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: _guardando
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : const Text('Agregar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (_cargando)
              const Padding(
                padding: EdgeInsets.only(top: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_tipos.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 40),
                child: Center(child: Text('Sin tipos de servicio registrados')),
              )
            else
              ..._tipos.map((t) {
                final editando = _editandoId == t.idTipo;
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 6, offset: const Offset(0, 2))],
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(t.descripcion, style: const TextStyle(fontWeight: FontWeight.w600)),
                            const SizedBox(height: 4),
                            editando
                                ? SizedBox(
                                    width: 140,
                                    child: TextField(
                                      controller: _editPrecioController,
                                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                                      decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
                                    ),
                                  )
                                : Text(
                                    'S/ ${t.precioEstimado.toStringAsFixed(2)}',
                                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                                  ),
                          ],
                        ),
                      ),
                      if (editando) ...[
                        IconButton(
                          icon: const Icon(Icons.check, color: Colors.green),
                          onPressed: () => _guardarEdicion(t.idTipo),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.grey),
                          onPressed: () => setState(() => _editandoId = null),
                        ),
                      ] else ...[
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, color: _rojo),
                          onPressed: () {
                            _editPrecioController.text = t.precioEstimado.toStringAsFixed(2);
                            setState(() => _editandoId = t.idTipo);
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                          onPressed: () => _eliminar(t.idTipo),
                        ),
                      ],
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
