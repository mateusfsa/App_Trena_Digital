import 'dart:convert';
import 'dart:ui';

/// Indicação visual desenhada sobre a foto, ligando o início e o fim
/// da dimensão que foi/será medida (passo 4 do caso de uso).
///
/// As coordenadas são armazenadas de forma NORMALIZADA (0.0..1.0) em
/// relação às dimensões da imagem, para que a anotação permaneça correta
/// independentemente do tamanho de exibição em diferentes telas.
class Annotation {
  final String id;

  /// Ponto inicial normalizado (0..1).
  final Offset start;

  /// Ponto final normalizado (0..1).
  final Offset end;

  /// Rótulo opcional dado pelo usuário (ex.: "Largura", "Altura").
  final String? label;

  const Annotation({
    required this.id,
    required this.start,
    required this.end,
    this.label,
  });

  Annotation copyWith({Offset? start, Offset? end, String? label}) {
    return Annotation(
      id: id,
      start: start ?? this.start,
      end: end ?? this.end,
      label: label ?? this.label,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'startX': start.dx,
        'startY': start.dy,
        'endX': end.dx,
        'endY': end.dy,
        'label': label,
      };

  factory Annotation.fromMap(Map<String, dynamic> map) => Annotation(
        id: map['id'] as String,
        start: Offset(
          (map['startX'] as num).toDouble(),
          (map['startY'] as num).toDouble(),
        ),
        end: Offset(
          (map['endX'] as num).toDouble(),
          (map['endY'] as num).toDouble(),
        ),
        label: map['label'] as String?,
      );

  static String encodeList(List<Annotation> items) =>
      jsonEncode(items.map((a) => a.toMap()).toList());

  static List<Annotation> decodeList(String? source) {
    if (source == null || source.isEmpty) return const [];
    final decoded = jsonDecode(source) as List<dynamic>;
    return decoded
        .map((e) => Annotation.fromMap(e as Map<String, dynamic>))
        .toList();
  }
}
