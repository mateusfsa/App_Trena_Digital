import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:trena/services/trena_parsers.dart';

List<int> f32le(double v) {
  final b = ByteData(4)..setFloat32(0, v, Endian.little);
  return b.buffer.asUint8List();
}

void main() {
  group('estratégias individuais', () {
    test('float32 LE (estilo Leica)', () {
      // [16, 88, 97, 64] == 3.521 m (verificado)
      final v = TrenaParsers.float32([16, 88, 97, 64], 0, Endian.little);
      expect(v, closeTo(3.521, 1e-4));
    });

    test('uint16 mm LE 3521 -> 3.521 m', () {
      final v = TrenaParsers.milliInt([0xC1, 0x0D], 0, 2, Endian.little);
      expect(v, closeTo(3.521, 1e-9));
    });

    test('uint32 mm LE 3521 -> 3.521 m', () {
      final v =
          TrenaParsers.milliInt([0xC1, 0x0D, 0x00, 0x00], 0, 4, Endian.little);
      expect(v, closeTo(3.521, 1e-9));
    });

    test('ASCII "3.521 m"', () {
      final v = TrenaParsers.asciiMeters('3.521 m'.codeUnits);
      expect(v, closeTo(3.521, 1e-9));
    });

    test('ASCII com vírgula decimal', () {
      final v = TrenaParsers.asciiMeters('3,521'.codeUnits);
      expect(v, closeTo(3.521, 1e-9));
    });

    test('descarta valores fora da faixa', () {
      expect(TrenaParsers.float32(f32le(999.0), 0, Endian.little), isNull);
      expect(TrenaParsers.milliInt([0x01, 0x00], 0, 2, Endian.little),
          isNull); // 1 mm < 30 mm
    });
  });

  group('autoMeters', () {
    test('prioriza float32 LE', () {
      expect(TrenaParsers.autoMeters([16, 88, 97, 64]),
          closeTo(3.521, 1e-4));
    });

    test('cai para ASCII quando não há float plausível', () {
      expect(TrenaParsers.autoMeters('1.234'.codeUnits),
          closeTo(1.234, 1e-9));
    });

    test('payload curto retorna null', () {
      expect(TrenaParsers.autoMeters([0x01]), isNull);
      expect(TrenaParsers.autoMeters([]), isNull);
    });
  });

  group('diagnóstico', () {
    test('interpret lista múltiplas leituras plausíveis', () {
      final list = TrenaParsers.interpret([16, 88, 97, 64]);
      expect(list, isNotEmpty);
      expect(list.any((i) => i.method.startsWith('float32 LE')), isTrue);
    });

    test('hex formata os bytes', () {
      expect(TrenaParsers.hex([0x0d, 0xc1]), '0d c1');
    });
  });
}
