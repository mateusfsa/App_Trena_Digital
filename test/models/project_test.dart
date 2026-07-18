import 'package:flutter_test/flutter_test.dart';
import 'package:trena/models/project.dart';

void main() {
  group('Project', () {
    test('round-trip toMap/fromMap', () {
      final project = Project(
        id: 'p1',
        name: 'Reforma Apto 302',
        client: 'Cliente X',
        createdAt: DateTime(2026, 6, 24, 9),
      );
      final restored = Project.fromMap(project.toMap());
      expect(restored.id, project.id);
      expect(restored.name, project.name);
      expect(restored.client, project.client);
      expect(restored.createdAt, project.createdAt);
    });

    test('client opcional pode ser nulo', () {
      final project = Project(
        id: 'p2',
        name: 'Sem cliente',
        createdAt: DateTime(2026, 6, 24),
      );
      final restored = Project.fromMap(project.toMap());
      expect(restored.client, isNull);
    });
  });
}
