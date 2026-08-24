import 'package:flutter/material.dart';

double _num(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse(v?.toString() ?? '') ?? 0;
}

String _fmt(dynamic v) {
  final n = _num(v);
  return n == n.roundToDouble() ? n.toStringAsFixed(0) : n.toStringAsFixed(1);
}

/// Diagrama simple (no interactivo) de una plancha de vidrio optimizada:
/// dibuja cada corte ubicado (rectángulo con su medida) y el/los retazo(s)
/// sobrantes, igual que el diagrama de la web pero como imagen estática.
class PlanchaCorteDiagram extends StatelessWidget {
  final double planchaAncho;
  final double planchaAlto;
  final List<dynamic> cortes;
  final List<dynamic> retazos;

  const PlanchaCorteDiagram({
    super.key,
    required this.planchaAncho,
    required this.planchaAlto,
    required this.cortes,
    required this.retazos,
  });

  @override
  Widget build(BuildContext context) {
    final aspecto = (planchaAncho <= 0 || planchaAlto <= 0)
        ? 1.0
        : planchaAncho / planchaAlto;
    return AspectRatio(
      aspectRatio: aspecto,
      child: CustomPaint(
        painter: _PlanchaPainter(
          planchaAncho: planchaAncho <= 0 ? 300 : planchaAncho,
          planchaAlto: planchaAlto <= 0 ? 300 : planchaAlto,
          cortes: cortes,
          retazos: retazos,
        ),
      ),
    );
  }
}

class _PlanchaPainter extends CustomPainter {
  final double planchaAncho;
  final double planchaAlto;
  final List<dynamic> cortes;
  final List<dynamic> retazos;

  _PlanchaPainter({
    required this.planchaAncho,
    required this.planchaAlto,
    required this.cortes,
    required this.retazos,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / planchaAncho;
    final sy = size.height / planchaAlto;

    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = Colors.grey.shade200,
    );

    for (final r in retazos) {
      if (r is! Map) continue;
      final rect = Rect.fromLTWH(
        _num(r['x']) * sx,
        _num(r['y']) * sy,
        _num(r['ancho']) * sx,
        _num(r['alto']) * sy,
      );
      canvas.drawRect(rect, Paint()..color = Colors.orange.withValues(alpha: 0.30));
      canvas.drawRect(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.orange.shade700,
      );
    }

    for (final c in cortes) {
      if (c is! Map) continue;
      final x = _num(c['x']) * sx;
      final y = _num(c['y']) * sy;
      final w = (_num(c['ancho']) * sx - 2).clamp(0, double.infinity).toDouble();
      final h = (_num(c['alto']) * sy - 2).clamp(0, double.infinity).toDouble();
      final rect = Rect.fromLTWH(x + 1, y + 1, w, h);

      canvas.drawRect(rect, Paint()..color = const Color(0xFFBBDEFB));
      canvas.drawRect(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.blueGrey,
      );

      final rotado = c['rotado'] == true;
      final texto = '${_fmt(c['ancho'])}×${_fmt(c['alto'])}${rotado ? ' ↻' : ''}';
      final tp = TextPainter(
        text: TextSpan(
          text: texto,
          style: const TextStyle(fontSize: 9, color: Colors.black87),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: rect.width);
      if (tp.width <= rect.width && tp.height <= rect.height) {
        tp.paint(
          canvas,
          Offset(
            rect.left + (rect.width - tp.width) / 2,
            rect.top + (rect.height - tp.height) / 2,
          ),
        );
      }
    }

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.black87,
    );
  }

  @override
  bool shouldRepaint(covariant _PlanchaPainter oldDelegate) => true;
}

/// Diagrama simple de una barra de aluminio optimizada: segmentos
/// proporcionales a cada corte, en el orden en que vienen (el backend no
/// devuelve una posición explícita para aluminio, igual que en la web).
class BarraCorteDiagram extends StatelessWidget {
  final double largoBarra;
  final List<dynamic> cortes; // cada uno: {largo, corte_id}
  final double retazo;

  const BarraCorteDiagram({
    super.key,
    required this.largoBarra,
    required this.cortes,
    required this.retazo,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: CustomPaint(
        painter: _BarraPainter(
          largoBarra: largoBarra <= 0 ? 300 : largoBarra,
          cortes: cortes,
          retazo: retazo,
        ),
        child: Container(),
      ),
    );
  }
}

class _BarraPainter extends CustomPainter {
  final double largoBarra;
  final List<dynamic> cortes;
  final double retazo;

  _BarraPainter({
    required this.largoBarra,
    required this.cortes,
    required this.retazo,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final escala = size.width / largoBarra;
    double x = 0;

    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = Colors.grey.shade200,
    );

    for (final c in cortes) {
      if (c is! Map) continue;
      final largo = _num(c['largo']);
      if (largo <= 0) continue;
      final w = largo * escala;
      final rect = Rect.fromLTWH(x + 1, 4, (w - 2).clamp(0, double.infinity).toDouble(), size.height - 8);

      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(4)),
        Paint()..color = const Color(0xFFBBDEFB),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(4)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.blueGrey,
      );

      final tp = TextPainter(
        text: TextSpan(
          text: _fmt(largo),
          style: const TextStyle(fontSize: 9, color: Colors.black87),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: rect.width);
      if (tp.width <= rect.width) {
        tp.paint(
          canvas,
          Offset(rect.left + (rect.width - tp.width) / 2, rect.top + (rect.height - tp.height) / 2),
        );
      }

      x += w;
    }

    if (retazo > 0) {
      final w = retazo * escala;
      final rect = Rect.fromLTWH(x + 1, 4, (w - 2).clamp(0, double.infinity).toDouble(), size.height - 8);
      canvas.drawRect(rect, Paint()..color = Colors.orange.withValues(alpha: 0.30));
      canvas.drawRect(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.orange.shade700,
      );
    }

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.black87,
    );
  }

  @override
  bool shouldRepaint(covariant _BarraPainter oldDelegate) => true;
}
