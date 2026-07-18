import 'package:flutter/material.dart';

import '../models/annotation.dart';
import '../models/measurement.dart';

/// Desenha as linhas indicadas sobre a foto. As coordenadas das anotações são
/// normalizadas (0..1) e convertidas para o tamanho atual de exibição.
class AnnotationPainter extends CustomPainter {
  final List<Annotation> annotations;
  final Map<String, Measurement> valuesByAnnotation;

  /// Anotação ainda em construção (usuário tocou no início, arrastando p/ fim).
  final Annotation? draft;

  AnnotationPainter({
    required this.annotations,
    required this.valuesByAnnotation,
    this.draft,
  });

  @override
  void paint(Canvas canvas, Size size) {
    for (final a in annotations) {
      final m = valuesByAnnotation[a.id];
      _drawAnnotation(
        canvas,
        size,
        a,
        label: m?.formattedValue ?? a.label,
        color: m == null ? Colors.orange : Colors.lightGreenAccent.shade700,
      );
    }
    if (draft != null) {
      _drawAnnotation(canvas, size, draft!,
          label: null, color: Colors.cyanAccent);
    }
  }

  void _drawAnnotation(
    Canvas canvas,
    Size size,
    Annotation a, {
    String? label,
    required Color color,
  }) {
    final p1 = Offset(a.start.dx * size.width, a.start.dy * size.height);
    final p2 = Offset(a.end.dx * size.width, a.end.dy * size.height);

    final line = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(p1, p2, line);

    // Marcadores nas extremidades.
    final dot = Paint()..color = color;
    canvas.drawCircle(p1, 6, dot);
    canvas.drawCircle(p2, 6, dot);

    if (label != null && label.isNotEmpty) {
      final mid = Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2);
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final rect = Rect.fromCenter(
        center: mid,
        width: tp.width + 12,
        height: tp.height + 8,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(6)),
        Paint()..color = Colors.black.withOpacity(0.6),
      );
      tp.paint(canvas, Offset(rect.left + 6, rect.top + 4));
    }
  }

  @override
  bool shouldRepaint(covariant AnnotationPainter oldDelegate) => true;
}
