import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:trena/models/annotation.dart';

void main() {
  group('Annotation', () {
    const a = Annotation(
      id: 'a1',
      start: Offset(0.1, 0.2),
      end: Offset(0.8, 0.9),
      label: 'Largura',
    );

    test('round-trip toMap/fromMap preserva os campos', () {
      final restored = Annotation.fromMap(a.toMap());
      expect(restored.id, a.id);
      expect(restored.start, a.start);
      expect(restored.end, a.end);
      expect(restored.label, a.label);
    });

    test('copyWith substitui apenas o que foi passado', () {
      final updated = a.copyWith(label: 'Altura');
      expect(updated.id, a.id);
      expect(updated.start, a.start);
      expect(updated.label, 'Altura');
    });

    test('encodeList/decodeList faz round-trip de uma lista', () {
      const b = Annotation(
        id: 'a2',
        start: Offset(0, 0),
        end: Offset(1, 1),
      );
      final encoded = Annotation.encodeList([a, b]);
      final decoded = Annotation.decodeList(encoded);
      expect(decoded.length, 2);
      expect(decoded[0].id, 'a1');
      expect(decoded[1].end, const Offset(1, 1));
      expect(decoded[1].label, isNull);
    });

    test('decodeList lida com nulo e string vazia', () {
      expect(Annotation.decodeList(null), isEmpty);
      expect(Annotation.decodeList(''), isEmpty);
    });
  });
}
