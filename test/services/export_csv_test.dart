import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:trena/models/annotation.dart';
import 'package:trena/models/measurement.dart';
import 'package:trena/models/measurement_record.dart';
import 'package:trena/models/project.dart';
import 'package:trena/services/export_service.dart';

void main() {
  final project = Project(
    id: 'p1',
    name: 'Reforma 302',
    createdAt: DateTime(2026, 6, 24),
  );

  Measurement measurement({
    required String id,
    required double value,
    String? label,
    MeasurementSource source = MeasurementSource.bluetooth,
    String? device = 'Leica DISTO',
  }) {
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
      source: source,
      deviceModel: device,
      createdAt: DateTime(2026, 6, 24, 10),
    );
  }

  final record = MeasurementRecord(
    id: 'r1',
    projectId: 'p1',
    photoPath: '/x.jpg',
    measurements: [
      measurement(id: 'm1', value: 2.5, label: 'Largura'),
      measurement(
        id: 'm2',
        value: 3.1,
        label: 'Altura',
        source: MeasurementSource.manual,
        device: null,
      ),
    ],
    userId: 'mateus',
    createdAt: DateTime(2026, 6, 24, 10, 30),
  );

  group('ExportService.buildCsv', () {
    test('cabeçalho + uma linha por medição', () {
      final csv = ExportService.instance.buildCsv(project, [record]);
      final lines = csv.trim().split('\n');
      expect(lines.first,
          'Projeto;Data/Hora;Dimensão;Valor;Unidade;Origem;Trena;Usuário');
      expect(lines.length, 3); // header + 2 medições
    });

    test('decimal com vírgula e delimitador ponto-e-vírgula', () {
      final csv = ExportService.instance.buildCsv(project, [record]);
      expect(csv, contains('Reforma 302;'));
      expect(csv, contains(';2,500;m;Bluetooth;Leica DISTO;mateus'));
    });

    test('origem manual aparece corretamente', () {
      final csv = ExportService.instance.buildCsv(project, [record]);
      expect(csv, contains(';3,100;m;Manual;;mateus'));
    });

    test('projeto vazio gera apenas o cabeçalho', () {
      final csv = ExportService.instance.buildCsv(project, []);
      expect(csv.trim().split('\n').length, 1);
    });
  });
}
