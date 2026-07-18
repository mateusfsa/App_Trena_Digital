/// Origem da distância focal usada para converter pixels em metros.
enum CalibrationSource { exif, manual, reference }

/// Parâmetros de calibração de escala de uma foto.
///
/// Combina a geometria da câmera ([focalPixels], derivada da distância focal)
/// com a distância medida pela trena ([distanceMeters]) ao plano. Juntas, elas
/// definem a escala metros-por-pixel daquele plano.
class Calibration {
  /// Distância focal em pixels (relativa à largura da imagem).
  final double focalPixels;

  /// Largura e altura da imagem em pixels.
  final double imageWidthPx;
  final double imageHeightPx;

  /// Distância D (m) da câmera ao plano, lida pela trena (ou manual).
  final double distanceMeters;

  final CalibrationSource source;

  const Calibration({
    required this.focalPixels,
    required this.imageWidthPx,
    required this.imageHeightPx,
    required this.distanceMeters,
    required this.source,
  });

  bool get isComplete => focalPixels > 0 && distanceMeters > 0;

  double get metersPerPixel =>
      distanceMeters > 0 && focalPixels > 0 ? distanceMeters / focalPixels : 0;

  Calibration copyWith({
    double? focalPixels,
    double? distanceMeters,
    CalibrationSource? source,
  }) {
    return Calibration(
      focalPixels: focalPixels ?? this.focalPixels,
      imageWidthPx: imageWidthPx,
      imageHeightPx: imageHeightPx,
      distanceMeters: distanceMeters ?? this.distanceMeters,
      source: source ?? this.source,
    );
  }

  String get sourceLabel {
    switch (source) {
      case CalibrationSource.exif:
        return 'EXIF (automático)';
      case CalibrationSource.manual:
        return 'Focal manual';
      case CalibrationSource.reference:
        return 'Objeto de referência';
    }
  }
}
