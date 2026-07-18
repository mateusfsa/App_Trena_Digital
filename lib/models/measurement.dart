import 'annotation.dart';

/// Origem do valor medido — usado pelas regras de negócio de rastreabilidade.
enum MeasurementSource { bluetooth, manual }

/// Uma única dimensão medida e associada a uma indicação visual na foto.
///
/// A integridade (regra de negócio) é garantida porque o valor numérico só
/// existe acoplado à sua [annotation]; ambos compartilham o mesmo registro.
class Measurement {
  final String id;

  /// Valor medido na unidade [unit]. Mantido como double para preservar a
  /// precisão entregue pelo dispositivo (regra de negócio: Precisão).
  final double value;

  /// Unidade do valor (ex.: "m", "mm", "ft").
  final String unit;

  /// Indicação visual correspondente na foto.
  final Annotation annotation;

  /// Como o valor foi obtido (trena BLE ou digitado).
  final MeasurementSource source;

  /// Modelo/identificação da trena usada (rastreabilidade). Nulo se manual.
  final String? deviceModel;

  final DateTime createdAt;

  const Measurement({
    required this.id,
    required this.value,
    required this.unit,
    required this.annotation,
    required this.source,
    required this.createdAt,
    this.deviceModel,
  });

  String get formattedValue => '${value.toStringAsFixed(3)} $unit';

  bool get isManual => source == MeasurementSource.manual;

  Map<String, dynamic> toMap() => {
        'id': id,
        'value': value,
        'unit': unit,
        'annotation': annotation.toMap(),
        'source': source.name,
        'deviceModel': deviceModel,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Measurement.fromMap(Map<String, dynamic> map) => Measurement(
        id: map['id'] as String,
        value: (map['value'] as num).toDouble(),
        unit: map['unit'] as String,
        annotation:
            Annotation.fromMap(map['annotation'] as Map<String, dynamic>),
        source: MeasurementSource.values
            .firstWhere((e) => e.name == map['source']),
        deviceModel: map['deviceModel'] as String?,
        createdAt: DateTime.parse(map['createdAt'] as String),
      );
}
