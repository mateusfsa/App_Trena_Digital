import 'dart:typed_data';

/// Estratégias de decodificação do payload BLE das trenas laser.
///
/// Diferentes fabricantes/modelos enviam a distância de formas distintas:
/// - Leica DISTO: float32 IEEE-754 little-endian, em metros.
/// - Vários modelos chineses (Mileseey/Sndway/UNI-T): texto ASCII (ex.: "3.521")
///   ou inteiro de milímetros (uint16/uint32).
///
/// Como os UUIDs/formato exatos da Mileseey M120-B não são públicos, usamos um
/// parser multi-estratégia + um modo diagnóstico ([interpret]) que mostra todas
/// as leituras possíveis para identificar o formato real do aparelho.
class TrenaParsers {
  TrenaParsers._();

  /// Faixa plausível para uma trena laser (metros).
  static const double minMeters = 0.03;
  static const double maxMeters = 500.0;

  static bool _plausible(double v) =>
      !v.isNaN && !v.isInfinite && v >= minMeters && v <= maxMeters;

  // ---------- estratégias individuais ----------

  /// float32 em [offset] com a [endian] dada.
  static double? float32(List<int> data, int offset, Endian endian) {
    if (offset < 0 || offset + 4 > data.length) return null;
    final bytes = Uint8List.fromList(data.sublist(offset, offset + 4));
    final v = ByteData.sublistView(bytes).getFloat32(0, endian);
    return _plausible(v) ? v : null;
  }

  /// Inteiro sem sinal de [width] bytes (2 ou 4) interpretado como milímetros.
  static double? milliInt(List<int> data, int offset, int width, Endian endian) {
    if (width != 2 && width != 4) return null;
    if (offset < 0 || offset + width > data.length) return null;
    final bytes = Uint8List.fromList(data.sublist(offset, offset + width));
    final bd = ByteData.sublistView(bytes);
    final raw = width == 2 ? bd.getUint16(0, endian) : bd.getUint32(0, endian);
    final meters = raw / 1000.0;
    return _plausible(meters) ? meters : null;
  }

  /// Texto ASCII contendo um número decimal em metros (ex.: "3.521", "3,521 m").
  static double? asciiMeters(List<int> data) {
    if (data.isEmpty) return null;
    final text = String.fromCharCodes(
      data.where((b) => b >= 0x20 && b < 0x7f),
    ).replaceAll(',', '.');
    final match = RegExp(r'\d+\.\d+').firstMatch(text);
    if (match == null) return null;
    final v = double.tryParse(match.group(0)!);
    return (v != null && _plausible(v)) ? v : null;
  }

  // ---------- auto (conservador) ----------

  /// Melhor palpite automático, em ordem de confiança. Usado durante a medição.
  /// Conservador de propósito: prefere formatos inequívocos para não inventar
  /// um valor a partir de um pacote de status.
  static double? autoMeters(List<int> data) {
    // 1) Leica e afins: float32 LE no início.
    final f = float32(data, 0, Endian.little);
    if (f != null) return f;
    // 2) Texto ASCII com casa decimal.
    final a = asciiMeters(data);
    if (a != null) return a;
    // 3) Inteiro de milímetros (uint32 LE no início é comum).
    final m = milliInt(data, 0, 4, Endian.little);
    if (m != null) return m;
    return null;
  }

  // ---------- diagnóstico ----------

  /// Todas as interpretações plausíveis do payload, para identificar o formato
  /// real do aparelho durante a captura de diagnóstico.
  static List<TrenaInterpretation> interpret(List<int> data) {
    final out = <TrenaInterpretation>[];

    final ascii = asciiMeters(data);
    if (ascii != null) out.add(TrenaInterpretation('ASCII decimal', ascii));

    for (var off = 0; off + 4 <= data.length; off++) {
      final le = float32(data, off, Endian.little);
      if (le != null) {
        out.add(TrenaInterpretation('float32 LE @$off', le));
      }
      final be = float32(data, off, Endian.big);
      if (be != null) {
        out.add(TrenaInterpretation('float32 BE @$off', be));
      }
    }
    for (var off = 0; off + 2 <= data.length; off++) {
      final le = milliInt(data, off, 2, Endian.little);
      if (le != null) out.add(TrenaInterpretation('uint16 mm LE @$off', le));
      final be = milliInt(data, off, 2, Endian.big);
      if (be != null) out.add(TrenaInterpretation('uint16 mm BE @$off', be));
    }
    for (var off = 0; off + 4 <= data.length; off++) {
      final le = milliInt(data, off, 4, Endian.little);
      if (le != null) out.add(TrenaInterpretation('uint32 mm LE @$off', le));
    }
    return out;
  }

  /// Representação hexadecimal do payload (para o diagnóstico).
  static String hex(List<int> data) =>
      data.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
}

/// Uma interpretação possível de um payload, com o método e o valor em metros.
class TrenaInterpretation {
  final String method;
  final double meters;
  TrenaInterpretation(this.method, this.meters);

  @override
  String toString() => '$method = ${meters.toStringAsFixed(3)} m';
}
