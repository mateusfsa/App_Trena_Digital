import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:trena/models/annotation.dart';
import 'package:trena/models/measurement.dart';

void main() {
  const annotation = Annotation(
    id: 'a1',
    start: Offset(0.1, 0.1),
    end: Offset(0.5, 0.5),
    label: 'Largura',
  );

  Measurement build({
    MeasurementSource source = MeasurementSource.bluetooth,
    String? device = 'Leica DISTO',
    double value = 2.345,
  }) {
    return Measurement(
      id: 'm1',
      value: value,
      unit: 'm',
      annotation: annotation,
      source: source,
      deviceModel: device,
      createdAt: DateTime(2026, 6, 24, 10, 30),
    );
  }

  group('Measurement', () {
    test('round-trip toMap/fromMap preserva valor e anotação', () {
      final m = build();
      final restored = Measurement.fromMap(m.toMap());
      expect(restored.id, m.id);
      expect(restored.value, m.value);
      expect(restored.unit, m.unit);
      expect(restored.source, MeasurementSource.bluetooth);
      expect(restored.deviceModel, 'Leica DISTO');
      expect(restored.annotation.id, annotation.id);
      expect(restored.annotation.label, 'Largura');
      expect(restored.createdAt, m.createdAt);
    });

    test('preserva a precisão do valor (sem arredondar)', () {
      final m = build(value: 1.23456789);
      final restored = Measurement.fromMap(m.toMap());
      expect(restored.value, 1.23456789);
    });

    test('formattedValue usa 3 casas decimais e unidade', () {
      expect(build(value: 2.3).formattedValue, '2.300 m');
    });

    test('isManual reflete a origem', () {
      expect(build(source: MeasurementSource.manual, device: null).isManual,
          isTrue);
      expect(build().isManual, isFalse);
    });
  });
}
