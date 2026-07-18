import 'package:flutter/material.dart';

/// Lupa de precisão que segue o dedo durante a marcação de pontos na foto.
///
/// Usa [RawMagnifier], que amplia o conteúdo desenhado atrás dela no mesmo
/// Stack (a foto + as linhas). A lente é posicionada acima do dedo para não
/// ficar coberta, e [RawMagnifier.focalPointOffset] é ajustado para ampliar
/// exatamente o ponto sob o dedo. Um crosshair marca o centro.
///
/// Coloque como ÚLTIMO filho do Stack (sobre a imagem e o CustomPaint).
class MagnifierLoupe extends StatelessWidget {
  /// Posição do dedo em coordenadas locais do Stack. `null` esconde a lupa.
  final Offset? position;

  /// Tamanho do viewport (mesmo do Stack) para manter a lente dentro da área.
  final Size viewport;

  final double diameter;
  final double magnification;

  const MagnifierLoupe({
    super.key,
    required this.position,
    required this.viewport,
    this.diameter = 110,
    this.magnification = 1.8,
  });

  @override
  Widget build(BuildContext context) {
    final pos = position;
    if (pos == null) return const SizedBox.shrink();

    const gap = 28.0;
    final radius = diameter / 2;

    // Centro desejado: acima do dedo, mas mantido dentro do viewport.
    final cx = pos.dx.clamp(radius, (viewport.width - radius).clamp(radius, double.infinity));
    final cy = (pos.dy - radius - gap)
        .clamp(radius, (viewport.height - radius).clamp(radius, double.infinity));
    final center = Offset(cx.toDouble(), cy.toDouble());

    // Amplia exatamente o ponto sob o dedo (mesmo após o clamp).
    final focal = pos - center;

    return Positioned(
      left: center.dx - radius,
      top: center.dy - radius,
      child: IgnorePointer(
        child: RawMagnifier(
          size: Size(diameter, diameter),
          magnificationScale: magnification,
          focalPointOffset: focal,
          decoration: const MagnifierDecoration(
            shape: CircleBorder(
              side: BorderSide(color: Colors.white, width: 2),
            ),
            shadows: [
              BoxShadow(
                color: Colors.black45,
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CustomPaint(painter: _CrosshairPainter()),
            ),
          ),
        ),
      ),
    );
  }
}

class _CrosshairPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.redAccent
      ..strokeWidth = 1.5;
    final c = Offset(size.width / 2, size.height / 2);
    canvas.drawLine(Offset(c.dx, 0), Offset(c.dx, size.height), paint);
    canvas.drawLine(Offset(0, c.dy), Offset(size.width, c.dy), paint);
    canvas.drawCircle(c, 2, paint..style = PaintingStyle.fill);
  }

  @override
  bool shouldRepaint(covariant _CrosshairPainter oldDelegate) => false;
}
