import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/models/notificacion_model.dart';
import 'package:flutter_application_1/services/notificacion_service.dart';
import 'package:flutter_application_1/services/pusher_config.dart';
import 'package:flutter_application_1/services/ubicacion_service.dart';
import 'package:flutter_application_1/widgets/tarjeta_notificacion.dart';
import 'calendario_operaciones_screen.dart';
import 'realizar_entrega_screen.dart';
import 'realizar_servicio_screen.dart';

class ServiciosScreen extends StatefulWidget {
  const ServiciosScreen({super.key});

  @override
  State<ServiciosScreen> createState() => _ServiciosScreenState();
}

class _ServiciosScreenState extends State<ServiciosScreen> {
  // ── Colores ──────────────────────────────────────────────
  static const Color rojo = Color(0xFF9D2612);
  static const Color grisFondo = Color(0xFFF4F6F8);
  static const Color verdeNuevo = Color(0xFF1B8A4C);
  static const Color azulActual = Color(0xFF1565C0);

  // ── Pusher & notificaciones ──────────────────────────────
  final PusherConfig _pusherConfig = PusherConfig();
  final NotificacionService _notifService = NotificacionService();
  final UbicacionService _ubicacionService = UbicacionService();

  List<NotificacionModel> _notificaciones = [];
  String textoBusqueda = "";

  // ── Filtros ──────────────────────────────────────────────
  /// null = todas, 'entrega' o 'servicio'
  String? _filtroTipo;
  DateTime? _fechaFiltro;

  // ─────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _cargarNotificaciones();
    _escucharPusher();
  }

  @override
  void dispose() {
    _pusherConfig.disconnect();
    super.dispose();
  }

  // ── Pusher ───────────────────────────────────────────────

  void _escucharPusher() {
    _pusherConfig.initPusher(
      channelName: 'my-channel',
      eventName: 'my-event',
      onEventTriggered: (event) {
        if (!mounted) return;

        Map<String, dynamic> data = {};
        try {
          final raw = event.data;
          data = raw is String
              ? jsonDecode(raw) as Map<String, dynamic>
              : Map<String, dynamic>.from(raw as Map);
        } catch (_) {
          data = {'mensaje': event.data.toString()};
        }

        // Solo procesar eventos de notificaciones de servicios
        final tipo = data['tipo']?.toString() ?? '';
        if (!tipo.startsWith('notificacion_')) return;

        final evento = NotificacionPusherEvento.fromJson(data);
        _cargarNotificaciones();
        _mostrarBanner(evento);
      },
    );
  }

  // ── Datos ────────────────────────────────────────────────

  Future<void> _cargarNotificaciones() async {
    final lista = await _notifService.obtenerNotificaciones(limit: 50);
    if (mounted) setState(() => _notificaciones = lista);
  }

  // ── Banner de notificación coloreado ─────────────────────

  void _mostrarBanner(NotificacionPusherEvento evento) {
    final esNuevo = evento.accion == AccionNotificacion.nuevoServicio;
    final color = esNuevo ? verdeNuevo : azulActual;
    final icono = esNuevo ? Icons.notifications_active : Icons.update;
    final label = esNuevo ? 'NUEVO SERVICIO' : 'SERVICIO ACTUALIZADO';

    showDialog(
      context: context,
      builder: (_) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Cabecera coloreada
            Container(
              width: double.infinity,
              color: color,
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 20),
              child: Row(
                children: [
                  Icon(icono, color: Colors.white, size: 26),
                  const SizedBox(width: 10),
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            // Cuerpo
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (evento.cliente != null)
                    _InfoFila(label: 'Cliente', value: evento.cliente!),
                  if (evento.nombre != null)
                    _InfoFila(label: 'Servicio', value: evento.nombre!),
                  if (evento.tipoServicio != null)
                    _InfoFila(label: 'Tipo', value: evento.tipoServicio!),
                  if (evento.descripcion != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      evento.descripcion!,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                  if (evento.estado != null)
                    _InfoFila(label: 'Estado', value: evento.estado!),
                  const SizedBox(height: 6),
                  Text(
                    evento.mensaje,
                    style: const TextStyle(fontSize: 12, color: Colors.black45),
                  ),
                ],
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 12, bottom: 10),
                child: TextButton(
                  style: TextButton.styleFrom(foregroundColor: color),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text(
                    'CERRAR',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── BUILD PRINCIPAL ──────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: grisFondo,
      body: Stack(
        children: [
          // Fondo superior con imagen
          SizedBox(
            height: 260,
            width: double.infinity,
            child: Image.asset("assets/images/celeste.png", fit: BoxFit.cover),
          ),

          // Difuminado en el borde inferior de la imagen: sin esto se ve un
          // corte duro entre la foto y el fondo gris de la lista.
          Positioned(
            left: 0,
            right: 0,
            top: 190,
            height: 90,
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      grisFondo.withValues(alpha: 0),
                      grisFondo,
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Contenido principal (scroll)
          ListView(
            padding: const EdgeInsets.fromLTRB(20, 200, 20, 20),
            children: [
              // Buscador
              TextField(
                onChanged: (v) => setState(() => textoBusqueda = v),
                decoration: InputDecoration(
                  hintText: "Buscar cliente...",
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Selector Todas / Entregas / Servicios
              Row(
                children: [
                  _chipFiltroTipo(label: 'Todas', valor: null),
                  const SizedBox(width: 8),
                  _chipFiltroTipo(label: 'Entregas', valor: 'entrega'),
                  const SizedBox(width: 8),
                  _chipFiltroTipo(label: 'Servicios', valor: 'servicio'),
                ],
              ),

              if (_fechaFiltro != null) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Chip(
                    avatar: const Icon(Icons.event, size: 16, color: rojo),
                    label: Text(
                      '${_fechaFiltro!.day.toString().padLeft(2, '0')}/'
                      '${_fechaFiltro!.month.toString().padLeft(2, '0')}/'
                      '${_fechaFiltro!.year}',
                    ),
                    onDeleted: () => setState(() => _fechaFiltro = null),
                  ),
                ),
              ],

              const SizedBox(height: 20),

              // Notificaciones reales (servicios/entregas) agrupadas por tipo
              ..._obtenerTareasPorTipo(),
            ],
          ),

          // Logo + botones superiores. Va DESPUÉS del ListView en el Stack
          // (no solo visualmente encima, sino con prioridad de hit-test):
          // un ListView, aunque no pinte nada en su padding superior, sigue
          // siendo opaco a los toques en toda su área (lo necesita para
          // detectar el scroll), así que si quedara pintado después se
          // comía los taps del ícono de calendario sin que pasara nada.
          SafeArea(
            child: Stack(
              children: [
                // Logo centrado (decorativo: no debe robar taps al
                // ListView que queda debajo en esta zona)
                Positioned(
                  top: 10,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: Image.asset(
                        "assets/images/rojo.png",
                        height: 160,
                      ),
                    ),
                  ),
                ),

                // 📅 Filtrar por fecha (derecha)
                Positioned(
                  top: 18,
                  right: 10,
                  child: IconButton(
                    icon: Icon(
                      _fechaFiltro == null
                          ? Icons.calendar_today_outlined
                          : Icons.event_available,
                    ),
                    color: rojo,
                    iconSize: 28,
                    tooltip: _fechaFiltro == null
                        ? 'Filtrar por fecha'
                        : 'Quitar filtro de fecha',
                    onPressed: _elegirFechaFiltro,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Tarjetas a partir de las notificaciones reales ───────

  String _fechaCompleta(DateTime? fecha) {
    if (fecha == null) return 'Sin fecha';
    final dia = fecha.day.toString().padLeft(2, '0');
    final mes = fecha.month.toString().padLeft(2, '0');
    final hora = fecha.hour % 12 == 0 ? 12 : fecha.hour % 12;
    final minuto = fecha.minute.toString().padLeft(2, '0');
    final ampm = fecha.hour < 12 ? 'AM' : 'PM';
    return '$dia/$mes/${fecha.year} · $hora:$minuto $ampm';
  }

  Future<void> _elegirFechaFiltro() async {
    if (_fechaFiltro != null) {
      setState(() => _fechaFiltro = null);
      return;
    }
    final seleccionada = await showDialog<DateTime>(
      context: context,
      builder: (_) => CalendarioOperacionesScreen(
        notificaciones: _notificaciones,
      ),
    );
    if (seleccionada != null) {
      setState(() => _fechaFiltro = seleccionada);
    }
  }

  void _realizar(NotificacionModel n) {
    if (n.tipoNormalizado == 'entrega') {
      final carritoId = n.carritoId;
      if (carritoId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Esta entrega no tiene carrito asociado')),
        );
        return;
      }
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => RealizarEntregaScreen(
            carritoId: carritoId,
            nombreCliente: n.nombre,
          ),
        ),
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RealizarServicioScreen(
          notificacionId: n.idNotificacion,
          nombreCliente: n.nombre,
        ),
      ),
    );
  }

  Widget _chipFiltroTipo({required String label, required String? valor}) {
    final activo = _filtroTipo == valor;
    final color = valor == null
        ? rojo
        : _getColorPorTipo(valor);
    return GestureDetector(
      onTap: () => setState(() => _filtroTipo = valor),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: activo ? color : Colors.white,
          border: Border.all(color: activo ? color : Colors.grey.shade300),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: activo ? Colors.white : Colors.black87,
            fontWeight: activo ? FontWeight.bold : FontWeight.normal,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  List<Widget> _obtenerTareasPorTipo() {
    final filtradas = _notificaciones.where((n) {
      if (_filtroTipo != null && n.tipoNormalizado != _filtroTipo) {
        return false;
      }
      if (_fechaFiltro != null) {
        final f = n.fecha;
        if (f == null ||
            f.year != _fechaFiltro!.year ||
            f.month != _fechaFiltro!.month ||
            f.day != _fechaFiltro!.day) {
          return false;
        }
      }
      final q = textoBusqueda.toLowerCase();
      if (q.isEmpty) return true;
      return (n.nombre ?? '').toLowerCase().contains(q) ||
          (n.descripcion ?? '').toLowerCase().contains(q);
    }).toList();

    if (filtradas.isEmpty) {
      return [
        const Center(
          child: Padding(
            padding: EdgeInsets.only(top: 50),
            child: Text("No hay operaciones pendientes"),
          ),
        ),
      ];
    }

    // Agrupar por tipo real (entrega / servicio)
    final porTipo = <String, List<NotificacionModel>>{};
    for (final n in filtradas) {
      porTipo.putIfAbsent(n.tipoNormalizado, () => []).add(n);
    }
    for (final lista in porTipo.values) {
      lista.sort((a, b) {
        if (a.fecha == null || b.fecha == null) return 0;
        return b.fecha!.compareTo(a.fecha!); // más reciente primero
      });
    }

    final orden = ['entrega', 'servicio', 'desconocido'];
    final etiquetas = {
      'entrega': 'ENTREGAS',
      'servicio': 'SERVICIOS',
      'desconocido': 'OTRAS',
    };

    final widgets = <Widget>[];
    for (final tipo in orden) {
      final lista = porTipo[tipo];
      if (lista == null || lista.isEmpty) continue;

      final color = _getColorPorTipo(tipo);
      widgets.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 24,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                etiquetas[tipo]!,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: color,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '${lista.length}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      );

      // Grilla de 2 columnas: cada tarjeta con ancho fijo para que quepan
      // dos por fila (las alturas pueden variar libremente entre ellas).
      final anchoTarjeta = _anchoTarjeta();
      widgets.add(
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final n in lista)
              SizedBox(
                width: anchoTarjeta,
                child: TarjetaNotificacion(
                  color: color,
                  margin: EdgeInsets.zero,
                  child: _contenidoTarjeta(n),
                ),
              ),
          ],
        ),
      );
      widgets.add(const SizedBox(height: 16));
    }

    return widgets;
  }

  /// Ancho de cada tarjeta para que entren 2 por fila, considerando el
  /// padding horizontal de la lista (20 a cada lado) y el espacio entre
  /// columnas del Wrap (12).
  double _anchoTarjeta() {
    final anchoPantalla = MediaQuery.of(context).size.width;
    return (anchoPantalla - 40 - 12) / 2;
  }

  Color _getColorPorTipo(String tipo) {
    switch (tipo) {
      case 'entrega':
        return const Color(0xFFCC0000); // Rojo intenso
      case 'servicio':
        return const Color(0xFFFFA500); // Naranja
      default:
        return Colors.grey;
    }
  }

  // ── Contenido de la tarjeta de notificación (servicio/entrega real) ──
  // Nota: no envuelve en TarjetaNotificacion — el Wrap de 2 columnas en
  // _obtenerTareasPorTipo() se encarga de eso, para controlar el ancho.

  Widget _contenidoTarjeta(NotificacionModel n) {
    final color = _getColorPorTipo(n.tipoNormalizado);
    final etiquetaTipo = n.tipoNormalizado == 'entrega'
        ? 'ENTREGA'
        : n.tipoNormalizado == 'servicio'
        ? 'SERVICIO'
        : 'OTRO';
    final icono = n.tipoNormalizado == 'entrega'
        ? Icons.local_shipping_outlined
        : Icons.build_outlined;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icono, color: color, size: 18),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                n.nombre ?? 'Cliente sin nombre',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          n.descripcionLegible,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            etiquetaTipo,
            style: const TextStyle(color: Colors.white, fontSize: 10),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Estado: ${n.estadoLegible}',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Colors.black54,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _fechaCompleta(n.fecha),
          style: const TextStyle(fontSize: 11, color: Colors.black54),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.location_on_outlined,
              size: 15,
              color: Colors.black45,
            ),
            const SizedBox(width: 4),
            Expanded(child: _lugarEntrega(n)),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: rojo,
              padding: const EdgeInsets.symmetric(vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            onPressed: () => _realizar(n),
            child: const Text(
              "REALIZAR",
              style: TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
        ),
      ],
    );
  }

  /// Dirección de entrega/servicio real, resuelta a partir del carrito o
  /// presupuesto asociado a la notificación (mismo dato que usa el mapa de
  /// rutas del sitio web).
  Widget _lugarEntrega(NotificacionModel n) {
    Future<String?>? future;
    final carritoId = n.carritoId;
    final presupuestoId = n.presupuestoId;

    if (carritoId != null) {
      future = _ubicacionService.obtenerDireccionEntrega(carritoId);
    } else if (presupuestoId != null) {
      future = _ubicacionService.obtenerDireccionServicio(presupuestoId);
    }

    if (future == null) {
      return const Text(
        'Sin ubicación registrada',
        style: TextStyle(fontSize: 11, color: Colors.black45),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    }

    return FutureBuilder<String?>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Text(
            'Buscando dirección...',
            style: TextStyle(fontSize: 11, color: Colors.black45),
          );
        }
        final direccion = snapshot.data;
        return Text(
          (direccion == null || direccion.trim().isEmpty)
              ? 'Sin ubicación registrada'
              : direccion,
          style: const TextStyle(fontSize: 11, color: Colors.black87),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Widget auxiliar: fila label + valor
// ─────────────────────────────────────────────────────────────
class _InfoFila extends StatelessWidget {
  final String label;
  final String value;
  const _InfoFila({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Text(
            '$label: ',
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
              color: Colors.black54,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, color: Colors.black87),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

