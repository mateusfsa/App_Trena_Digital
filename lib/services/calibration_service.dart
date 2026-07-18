import 'dart:io';

import 'package:exif/exif.dart';

import 'scale_engine.dart';

/// Obtém a distância focal (em pixels) de uma foto para a calibração por escala.
class CalibrationService {
  CalibrationService._();
  static final CalibrationService instance = CalibrationService._();

  /// Tenta derivar f_pixels do EXIF da foto (`FocalLengthIn35mmFilm`).
  /// Retorna null se a tag não existir (comum em algumas câmeras).
  Future<double?> focalPixelsFromExif(
    String photoPath,
    double imageWidthPx,
  ) async {
    try {
      final bytes = await File(photoPath).readAsBytes();
      final tags = await readExifFromBytes(bytes);
      final tag = tags['EXIF FocalLengthIn35mmFilm'];
      if (tag == null) return null;
      final f35 = double.tryParse(tag.printable.trim());
      if (f35 == null || f35 <= 0) return null;
      return ScaleEngine.focalPixelsFrom35mm(f35, imageWidthPx);
    } catch (_) {
      return null;
    }
  }

  /// f_pixels a partir da distância focal equivalente a 35 mm informada
  /// manualmente pelo usuário (valor típico em smartphones: 24–28 mm).
  double focalPixelsFromManual35mm(double focal35mm, double imageWidthPx) {
    return ScaleEngine.focalPixelsFrom35mm(focal35mm, imageWidthPx);
  }
}
