import 'package:flutter/material.dart';
import 'package:flutter_application_1/models/notificacion_model.dart';

/// Calendario mensual de operaciones (entregas/servicios). Marca con un punto
/// de color los días que tienen entregas y/o servicios; al tocar un día
/// muestra solo nombre y hora de cada operación de ese día (sin detalle
/// adicional, ni siquiera para entregas).
class CalendarioOperacionesScreen extends StatefulWidget {
  final List<NotificacionModel> notificaciones;

  const CalendarioOperacionesScreen({super.key, required this.notificaciones});

  @override
  State<CalendarioOperacionesScreen> createState() =>
      _CalendarioOperacionesScreenState();
}

class _CalendarioOperacionesScreenState
    extends State<CalendarioOperacionesScreen> {
  static const Color rojo = Color(0xFF9D2612);
  static const Color colorEntrega = Color(0xFFCC0000);
  static const Color colorServicio = Color(0xFFFFA500);

  static const _meses = [
    'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
    'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
  ];
  static const _diasSemana = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];

  late DateTime _mesActual;
  DateTime? _diaSeleccionado;

  @override
  void initState() {
    super.initState();
    final hoy = DateTime.now();
    _mesActual = DateTime(hoy.year, hoy.month);
    _diaSeleccionado = DateTime(hoy.year, hoy.month, hoy.day);
  }

  Map<DateTime, List<NotificacionModel>> get _porDia {
    final mapa = <DateTime, List<NotificacionModel>>{};
    for (final n in widget.notificaciones) {
      final f = n.fecha;
      if (f == null) continue;
      final clave = DateTime(f.year, f.month, f.day);
      mapa.putIfAbsent(clave, () => []).add(n);
    }
    return mapa;
  }

  void _cambiarMes(int delta) {
    setState(() {
      _mesActual = DateTime(_mesActual.year, _mesActual.month + delta);
    });
  }

  String _hora(DateTime? fecha) {
    if (fecha == null) return '';
    final hora = fecha.hour % 12 == 0 ? 12 : fecha.hour % 12;
    final minuto = fecha.minute.toString().padLeft(2, '0');
    final ampm = fecha.hour < 12 ? 'AM' : 'PM';
    return '$hora:$minuto $ampm';
  }

  @override
  Widget build(BuildContext context) {
    final porDia = _porDia;
    final primerDiaMes = DateTime(_mesActual.year, _mesActual.month, 1);
    final diasEnMes = DateTime(_mesActual.year, _mesActual.month + 1, 0).day;
    final offset = primerDiaMes.weekday - 1; // grilla empieza en lunes

    final eventosDia = _diaSeleccionado == null
        ? const <NotificacionModel>[]
        : (porDia[_diaSeleccionado] ?? const <NotificacionModel>[]);

    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: rojo,
          foregroundColor: Colors.white,
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: const Text('Calendario de operaciones'),
          actions: [
            TextButton(
              onPressed: _diaSeleccionado == null
                  ? null
                  : () => Navigator.of(context).pop(_diaSeleccionado),
              child: const Text(
                'FILTRAR',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => _cambiarMes(-1),
                  ),
                  Text(
                    '${_meses[_mesActual.month - 1]} ${_mesActual.year}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () => _cambiarMes(1),
                  ),
                ],
              ),
            ),
            Row(
              children: _diasSemana
                  .map(
                    (d) => Expanded(
                      child: Center(
                        child: Text(
                          d,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.black54,
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 4),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
              ),
              itemCount: offset + diasEnMes,
              itemBuilder: (context, index) {
                if (index < offset) return const SizedBox.shrink();
                final dia = index - offset + 1;
                final fecha = DateTime(_mesActual.year, _mesActual.month, dia);
                final eventos = porDia[fecha] ?? const <NotificacionModel>[];
                final tieneEntrega =
                    eventos.any((e) => e.tipoNormalizado == 'entrega');
                final tieneServicio =
                    eventos.any((e) => e.tipoNormalizado == 'servicio');
                final seleccionado = _diaSeleccionado != null &&
                    _diaSeleccionado!.year == fecha.year &&
                    _diaSeleccionado!.month == fecha.month &&
                    _diaSeleccionado!.day == fecha.day;
                final hoy = DateTime.now();
                final esHoy = fecha.year == hoy.year &&
                    fecha.month == hoy.month &&
                    fecha.day == hoy.day;

                return GestureDetector(
                  onTap: () => setState(() => _diaSeleccionado = fecha),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        margin: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: seleccionado ? rojo : Colors.transparent,
                          shape: BoxShape.circle,
                          border: (esHoy && !seleccionado)
                              ? Border.all(color: rojo)
                              : null,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '$dia',
                              style: TextStyle(
                                color:
                                    seleccionado ? Colors.white : Colors.black87,
                                fontWeight: seleccionado
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                            SizedBox(
                              height: 6,
                              child: (tieneEntrega || tieneServicio)
                                  ? Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (tieneEntrega)
                                          Container(
                                            width: 5,
                                            height: 5,
                                            margin: const EdgeInsets.symmetric(
                                              horizontal: 1,
                                            ),
                                            decoration: const BoxDecoration(
                                              color: colorEntrega,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        if (tieneServicio)
                                          Container(
                                            width: 5,
                                            height: 5,
                                            margin: const EdgeInsets.symmetric(
                                              horizontal: 1,
                                            ),
                                            decoration: const BoxDecoration(
                                              color: colorServicio,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                      ],
                                    )
                                  : null,
                            ),
                          ],
                        ),
                      ),

                      // Burbuja con el número total de operaciones del día
                      // (aparte de los puntitos, que solo indican el tipo).
                      if (eventos.isNotEmpty)
                        Positioned(
                          top: -2,
                          right: -2,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            height: 14,
                            constraints: const BoxConstraints(minWidth: 14),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: rojo,
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(color: Colors.white, width: 1),
                            ),
                            child: Text(
                              '${eventos.length}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
            const Divider(height: 20),
            Expanded(
              child: eventosDia.isEmpty
                  ? const Center(child: Text('Sin operaciones ese día'))
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: eventosDia.length,
                      itemBuilder: (context, i) {
                        final n = eventosDia[i];
                        final esEntrega = n.tipoNormalizado == 'entrega';
                        final color = esEntrega ? colorEntrega : colorServicio;
                        final icono = esEntrega
                            ? Icons.local_shipping_outlined
                            : Icons.build_outlined;
                        return ListTile(
                          dense: true,
                          leading: Icon(icono, color: color, size: 20),
                          title: Text(
                            n.nombre ?? 'Sin nombre',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          trailing: Text(
                            _hora(n.fecha),
                            style: const TextStyle(color: Colors.black54),
                          ),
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
