import 'package:flutter/material.dart';

/// Tarjeta con forma de "hoja de papel" (esquina superior derecha doblada),
/// fondo translúcido tipo vidrio (sin desenfoque real — un `BackdropFilter`
/// por tarjeta es costoso y, con varias apiladas, el desenfoque se "filtra"
/// y termina difuminando toda la pantalla) y sombra propia — usada para
/// mostrar notificaciones de servicios/entregas en toda la app.
class TarjetaNotificacion extends StatelessWidget {
  const TarjetaNotificacion({
    super.key,
    required this.color,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(14, 16, 16, 16),
    this.margin = const EdgeInsets.only(bottom: 16),
    this.foldSize = 26,
    this.radius = 18,
  });

  final Color color;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double foldSize;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final clipper = _EsquinaDobladaClipper(foldSize: foldSize, radius: radius);

    return Padding(
      padding: margin,
      child: Stack(
        children: [
          // Sombra explícita (BoxShadow) detrás de la forma recortada: más
          // confiable/visible que la sombra de elevación de PhysicalShape.
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.22),
                  blurRadius: 16,
                  spreadRadius: 1,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: ClipPath(
              clipper: clipper,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.92),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.7),
                    width: 1,
                  ),
                ),
                // IntrinsicHeight es necesario porque este Row vive dentro de
                // un Stack (sin alto acotado): sin él, crossAxisAlignment
                // .stretch pide "estirarse" a una altura infinita y el layout
                // falla en silencio (la tarjeta no se dibuja).
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(width: 4, color: color),
                      Expanded(child: Padding(padding: padding, child: child)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Triángulo que simula el doblez de la esquina.
          Positioned(
            top: 0,
            right: 0,
            child: IgnorePointer(
              child: CustomPaint(
                size: Size(foldSize, foldSize),
                painter: _EsquinaDobladaPainter(color: color),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EsquinaDobladaClipper extends CustomClipper<Path> {
  const _EsquinaDobladaClipper({required this.foldSize, required this.radius});

  final double foldSize;
  final double radius;

  @override
  Path getClip(Size size) {
    final w = size.width;
    final h = size.height;
    return Path()
      ..moveTo(radius, 0)
      ..lineTo(w - foldSize, 0)
      ..lineTo(w, foldSize)
      ..lineTo(w, h - radius)
      ..quadraticBezierTo(w, h, w - radius, h)
      ..lineTo(radius, h)
      ..quadraticBezierTo(0, h, 0, h - radius)
      ..lineTo(0, radius)
      ..quadraticBezierTo(0, 0, radius, 0)
      ..close();
  }

  @override
  bool shouldReclip(covariant _EsquinaDobladaClipper oldClipper) =>
      oldClipper.foldSize != foldSize || oldClipper.radius != radius;
}

class _EsquinaDobladaPainter extends CustomPainter {
  const _EsquinaDobladaPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..close();

    canvas.drawShadow(path, Colors.black, 2, false);

    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [color.withValues(alpha: 0.9), color.withValues(alpha: 0.5)],
      ).createShader(Offset.zero & size);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _EsquinaDobladaPainter oldDelegate) =>
      oldDelegate.color != color;
}
