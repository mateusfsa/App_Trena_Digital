import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:trena/models/annotation.dart';
import 'package:trena/models/measurement.dart';
import 'package:trena/models/measurement_record.dart';

void main() {
  Measurement measurement(String id, double value, String? label) {
    return Measurement(
      id: id,
      value: value,
      unit: 'm',
      annotation: Annotation(
        id: 'an_$id',
        start: const Offset(0, 0),
        end: const Offset(1, 1),
        label: label,
      ),
      source: MeasurementSource.bluetooth,
      deviceModel: 'Leica DISTO',
      createdAt: DateTime(2026, 6, 24),
    );
  }

  group('MeasurementRecord', () {
    test('round-trip com múltiplas medições', () {
      final record = MeasurementRecord(
        id: 'r1',
        projectId: 'p1',
        photoPath: '/data/photos/r1.jpg',
        measurements: [
          measurement('m1', 2.0, 'Largura'),
          measurement('m2', 3.0, 'Altura'),
        ],
        userId: 'mateus',
        createdAt: DateTime(2026, 6, 24, 12),
      );

      final restored = MeasurementRecord.fromMap(record.toMap());
      expect(restored.id, 'r1');
      expect(restored.projectId, 'p1');
      expect(restored.photoPath, '/data/photos/r1.jpg');
      expect(restored.userId, 'mateus');
      expect(restored.measurements.length, 2);
      expect(restored.measurements[0].annotation.label, 'Largura');
      expect(restored.measurements[1].value, 3.0);
    });

    test('copyWith substitui apenas as medições', () {
      final record = MeasurementRecord(
        id: 'r1',
        projectId: 'p1',
        photoPath: '/x.jpg',
        measurements: [measurement('m1', 1.0, null)],
        userId: 'mateus',
        createdAt: DateTime(2026, 6, 24),
      );
      final updated = record.copyWith(
        measurements: [...record.measurements, measurement('m2', 2.0, null)],
      );
      expect(record.measurements.length, 1);
      expect(updated.measurements.length, 2);
      expect(updated.id, record.id);
      expect(updated.photoPath, record.photoPath);
    });
  });
}
