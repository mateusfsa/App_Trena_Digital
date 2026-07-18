import 'dart:math' as math;
import 'dart:ui';

/// Motor de cálculo da medição por foto + escala via distância focal.
///
/// Princípio (modelo pinhole): para um plano perpendicular ao eixo óptico a uma
/// distância D, o tamanho real de um segmento é proporcional ao seu tamanho em
/// pixels:
///
///   tamanho_real = pixels * D / f_pixels
///
/// onde `f_pixels` é a distância focal expressa em pixels da imagem.
///
/// PRESSUPOSTOS (importantes para a precisão):
/// - O plano medido está perpendicular à câmera e à distância D.
/// - Pixels quadrados e distorção de lente desprezível.
/// - As coordenadas dos pontos são normalizadas (0..1): x relativo à largura e
///   y relativo à altura da imagem.
class ScaleEngine {
  ScaleEngine._();

  /// f_pixels a partir da distância focal equivalente a 35 mm (full-frame),
  /// como reportada em EXIF (`FocalLengthIn35mmFilm`). O sensor de referência
  /// 35 mm tem 36 mm de largura.
  static double focalPixelsFrom35mm(double focal35mm, double imageWidthPx) {
    assert(focal35mm > 0 && imageWidthPx > 0);
    return focal35mm * imageWidthPx / 36.0;
  }

  /// f_pixels a partir do campo de visão horizontal (radianos).
  static double focalPixelsFromHFov(double hFovRadians, double imageWidthPx) {
    assert(hFovRadians > 0 && hFovRadians < math.pi);
    return (imageWidthPx / 2) / math.tan(hFovRadians / 2);
  }

  /// f_pixels a partir de uma calibração de referência: um objeto de tamanho
  /// conhecido (em metros) que aparece com `pixels` de comprimento na imagem,
  /// fotografado à distância `distanceMeters`.
  static double focalPixelsFromReference({
    required double knownMeters,
    required double pixels,
    required double distanceMeters,
  }) {
    assert(knownMeters > 0 && pixels > 0 && distanceMeters > 0);
    return pixels * distanceMeters / knownMeters;
  }

  /// Metros por pixel para um plano à distância [distanceMeters].
  static double metersPerPixel(double distanceMeters, double focalPixels) {
    assert(focalPixels > 0);
    return distanceMeters / focalPixels;
  }

  /// Distância em pixels entre dois pontos normalizados, considerando as
  /// dimensões reais da imagem (pixels quadrados).
  static double pixelDistance(
    Offset aNorm,
    Offset bNorm,
    double imageWidthPx,
    double imageHeightPx,
  ) {
    final dx = (bNorm.dx - aNorm.dx) * imageWidthPx;
    final dy = (bNorm.dy - aNorm.dy) * imageHeightPx;
    return math.sqrt(dx * dx + dy * dy);
  }

  /// Comprimento real (m) de um segmento marcado na foto.
  static double segmentMeters({
    required Offset aNorm,
    required Offset bNorm,
    required double imageWidthPx,
    required double imageHeightPx,
    required double distanceMeters,
    required double focalPixels,
  }) {
    final px = pixelDistance(aNorm, bNorm, imageWidthPx, imageHeightPx);
    return px * metersPerPixel(distanceMeters, focalPixels);
  }

  /// Área de um retângulo a partir de largura e altura já em metros.
  static double rectangleArea(double widthMeters, double heightMeters) {
    return widthMeters * heightMeters;
  }

  /// Área (m²) de um polígono fechado de pontos normalizados (shoelace).
  static double polygonAreaMeters({
    required List<Offset> pointsNorm,
    required double imageWidthPx,
    required double imageHeightPx,
    required double distanceMeters,
    required double focalPixels,
  }) {
    if (pointsNorm.length < 3) return 0;
    double sum = 0;
    for (var i = 0; i < pointsNorm.length; i++) {
      final p1 = pointsNorm[i];
      final p2 = pointsNorm[(i + 1) % pointsNorm.length];
      final x1 = p1.dx * imageWidthPx, y1 = p1.dy * imageHeightPx;
      final x2 = p2.dx * imageWidthPx, y2 = p2.dy * imageHeightPx;
      sum += x1 * y2 - x2 * y1;
    }
    final areaPx = sum.abs() / 2;
    final mpp = metersPerPixel(distanceMeters, focalPixels);
    return areaPx * mpp * mpp;
  }
}
