import 'package:flutter/material.dart';

import '../models/notificacion_model.dart';
import '../services/notificacion_service.dart';
import 'tarjeta_notificacion.dart';

/// 🔔 Widget que muestra una Campana con Notificaciones (servicios/entregas
/// reales, tabla `notificacion`). Reutiliza el mismo modelo/servicio que la
/// pantalla de Servicios para que el texto y el diseño sean consistentes.
class NotificacionBell extends StatefulWidget {
  final String? clienteId; // Si tienes cliente_id para filtrar
  final Color bellColor;
  final Color badgeColor;
  final Function()? onRefresh; // Callback para recargar

  const NotificacionBell({
    this.clienteId,
    this.bellColor = const Color(0xFF79BDDD),
    this.badgeColor = Colors.red,
    this.onRefresh,
    super.key,
  });

  @override
  State<NotificacionBell> createState() => _NotificacionBellState();
}

class _NotificacionBellState extends State<NotificacionBell> {
  final NotificacionService _service = NotificacionService();

  int _notificacionesCount = 0;
  List<NotificacionModel> _notificaciones = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _cargarNotificaciones();
  }

  /// 📥 Cargar notificaciones del backend
  Future<void> _cargarNotificaciones() async {
    setState(() => _isLoading = true);

    try {
      final notificaciones = await _service.obtenerNotificaciones(
        idCliente: widget.clienteId,
      );

      if (mounted) {
        setState(() {
          _notificaciones = notificaciones;
          _notificacionesCount = notificaciones.length;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// 🔄 Refrescar manualmente
  Future<void> _refrescar() async {
    await _cargarNotificaciones();
    widget.onRefresh?.call();
  }

  /// 📋 Mostrar popup con lista de notificaciones
  void _mostrarNotificaciones(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 40),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Notificaciones',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    onPressed: _refrescar,
                    tooltip: 'Refrescar',
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: SizedBox(
                  width: double.maxFinite,
                  child: _notificaciones.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 30),
                          child: Center(child: Text('Sin notificaciones')),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          itemCount: _notificaciones.length,
                          itemBuilder: (context, index) {
                            final notif = _notificaciones[index];
                            return TarjetaNotificacion(
                              color: _getColorByTipo(notif.tipoNormalizado),
                              padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    notif.nombre ?? 'Cliente sin nombre',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    notif.descripcionLegible,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey[700],
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _getColorByTipo(
                                            notif.tipoNormalizado,
                                          ),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          notif.tipoNormalizado.toUpperCase(),
                                          style: const TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Estado: ${notif.estadoLegible}',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.grey[700],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 🎨 Color según tipo
  Color _getColorByTipo(String tipo) {
    switch (tipo) {
      case 'entrega':
        return const Color(0xFFCC0000);
      case 'servicio':
        return const Color(0xFFFFA500);
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // 🔔 Campana
        GestureDetector(
          onTap: () => _mostrarNotificaciones(context),
          onLongPress: _refrescar, // Long press para refrescar
          child: Icon(Icons.notifications, color: widget.bellColor, size: 28),
        ),

        // 🔴 Badge con número de notificaciones
        if (_notificacionesCount > 0)
          Positioned(
            top: -4,
            right: -4,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: widget.badgeColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _notificacionesCount > 99 ? '99+' : '$_notificacionesCount',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),

        // ⏳ Indicador de carga
        if (_isLoading)
          Positioned(
            bottom: -2,
            right: -2,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: const SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
      ],
    );
  }
}

/// 🎨 Widget completo - Ejemplo de uso en AppBar
class AppBarConNotificaciones extends StatelessWidget {
  final String? clienteId;

  const AppBarConNotificaciones({this.clienteId, super.key});

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: const Color(0xFF79BDDD),
      title: const Text(
        'Mi Aplicación',
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 16),
          child: Center(
            child: NotificacionBell(
              clienteId: clienteId,
              bellColor: Colors.white,
              badgeColor: Colors.red,
              onRefresh: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('✓ Notificaciones actualizadas'),
                    duration: Duration(milliseconds: 1500),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
