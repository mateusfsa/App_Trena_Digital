import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:trena/services/scale_engine.dart';

void main() {
  // Cena de referência (verificada numericamente):
  // imagem 4000x3000, focal equiv. 35mm = 26mm, D = 3 m.
  const w = 4000.0, h = 3000.0, d = 3.0;
  final fpx = ScaleEngine.focalPixelsFrom35mm(26, w); // 2888.8889

  group('focal em pixels', () {
    test('a partir de 35mm equivalente', () {
      expect(fpx, closeTo(2888.8889, 1e-3));
    });

    test('FOV horizontal coincide com o método 35mm', () {
      final fov = 2 * math.atan(18 / 26); // mesma lente
      final fromFov = ScaleEngine.focalPixelsFromHFov(fov, w);
      expect(fromFov, closeTo(fpx, 1e-6));
    });

    test('referência de objeto conhecido', () {
      // Porta de 0,9 m que aparece com 866,667 px a 3 m.
      final f = ScaleEngine.focalPixelsFromReference(
        knownMeters: 0.9,
        pixels: 866.6666666666666,
        distanceMeters: d,
      );
      expect(f, closeTo(fpx, 1e-6));
    });
  });

  group('conversão pixels -> metros', () {
    test('segmento horizontal (largura)', () {
      final m = ScaleEngine.segmentMeters(
        aNorm: const Offset(0.25, 0.5),
        bNorm: const Offset(0.75, 0.5),
        imageWidthPx: w,
        imageHeightPx: h,
        distanceMeters: d,
        focalPixels: fpx,
      );
      expect(m, closeTo(2.076923, 1e-4));
    });

    test('segmento vertical (altura)', () {
      final m = ScaleEngine.segmentMeters(
        aNorm: const Offset(0.5, 0.25),
        bNorm: const Offset(0.5, 0.75),
        imageWidthPx: w,
        imageHeightPx: h,
        distanceMeters: d,
        focalPixels: fpx,
      );
      expect(m, closeTo(1.557692, 1e-4));
    });

    test('metros por pixel', () {
      expect(ScaleEngine.metersPerPixel(d, fpx), closeTo(0.00103846, 1e-7));
    });

    test('escala dobra quando a distância dobra', () {
      final m1 = ScaleEngine.segmentMeters(
        aNorm: const Offset(0.25, 0.5),
        bNorm: const Offset(0.75, 0.5),
        imageWidthPx: w,
        imageHeightPx: h,
        distanceMeters: d,
        focalPixels: fpx,
      );
      final m2 = ScaleEngine.segmentMeters(
        aNorm: const Offset(0.25, 0.5),
        bNorm: const Offset(0.75, 0.5),
        imageWidthPx: w,
        imageHeightPx: h,
        distanceMeters: d * 2,
        focalPixels: fpx,
      );
      expect(m2, closeTo(m1 * 2, 1e-6));
    });
  });

  group('área', () {
    test('retângulo = largura x altura', () {
      expect(ScaleEngine.rectangleArea(2.076923, 1.557692),
          closeTo(3.235207, 1e-4));
    });

    test('polígono (shoelace) coincide com o retângulo', () {
      final area = ScaleEngine.polygonAreaMeters(
        pointsNorm: const [
          Offset(0.25, 0.25),
          Offset(0.75, 0.25),
          Offset(0.75, 0.75),
          Offset(0.25, 0.75),
        ],
        imageWidthPx: w,
        imageHeightPx: h,
        distanceMeters: d,
        focalPixels: fpx,
      );
      expect(area, closeTo(3.235207, 1e-3));
    });

    test('polígono com menos de 3 pontos retorna 0', () {
      final area = ScaleEngine.polygonAreaMeters(
        pointsNorm: const [Offset(0, 0), Offset(1, 1)],
        imageWidthPx: w,
        imageHeightPx: h,
        distanceMeters: d,
        focalPixels: fpx,
      );
      expect(area, 0);
    });
  });
}
