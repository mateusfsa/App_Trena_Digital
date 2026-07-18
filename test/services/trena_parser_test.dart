import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:trena/services/bluetooth_measure_service.dart';

/// Codifica um float32 little-endian em 4 bytes, como a trena envia.
List<int> floatLE(double value) {
  final bytes = ByteData(4)..setFloat32(0, value, Endian.little);
  return bytes.buffer.asUint8List();
}

void main() {
  group('parseDistanceMeters', () {
    test('decodifica float32 little-endian em metros', () {
      final result =
          BluetoothMeasureService.parseDistanceMeters(floatLE(2.345));
      expect(result, isNotNull);
      expect(result!, closeTo(2.345, 1e-5));
    });

    test('usa apenas os primeiros 4 bytes (ignora cauda do pacote)', () {
      final payload = [...floatLE(1.5), 0xAA, 0xBB];
      final result = BluetoothMeasureService.parseDistanceMeters(payload);
      expect(result!, closeTo(1.5, 1e-5));
    });

    test('retorna null para payload curto', () {
      expect(BluetoothMeasureService.parseDistanceMeters([0x01, 0x02]),
          isNull);
      expect(BluetoothMeasureService.parseDistanceMeters([]), isNull);
    });

    test('descarta valores negativos', () {
      expect(BluetoothMeasureService.parseDistanceMeters(floatLE(-1.0)),
          isNull);
    });

    test('descarta valores fora da faixa plausível (> 500 m)', () {
      expect(BluetoothMeasureService.parseDistanceMeters(floatLE(999.0)),
          isNull);
    });

    test('descarta NaN e infinito', () {
      expect(BluetoothMeasureService.parseDistanceMeters(floatLE(double.nan)),
          isNull);
      expect(
        BluetoothMeasureService.parseDistanceMeters(floatLE(double.infinity)),
        isNull,
      );
    });

    test('aceita zero (limite inferior válido)', () {
      expect(BluetoothMeasureService.parseDistanceMeters(floatLE(0.0)), 0.0);
    });
  });
}
