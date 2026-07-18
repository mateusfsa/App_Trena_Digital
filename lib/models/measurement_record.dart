import 'dart:convert';
import 'measurement.dart';

/// Conjunto persistido no passo 7 do caso de uso:
/// foto + valor(es) + indicação(ões) visual(is) + metadata.
///
/// Uma foto pode conter várias medições (fluxo alternativo "Múltiplas
/// Medições"), por isso [measurements] é uma lista.
class MeasurementRecord {
  final String id;
  final String projectId;

  /// Caminho local da foto capturada.
  final String photoPath;

  final List<Measurement> measurements;

  /// Tipo do elemento medido (Parede, Porta, Janela, Objeto). Opcional.
  final String? objectType;

  // Metadata (rastreabilidade)
  final String userId;
  final DateTime createdAt;

  const MeasurementRecord({
    required this.id,
    required this.projectId,
    required this.photoPath,
    required this.measurements,
    required this.userId,
    required this.createdAt,
    this.objectType,
  });

  MeasurementRecord copyWith({List<Measurement>? measurements}) {
    return MeasurementRecord(
      id: id,
      projectId: projectId,
      photoPath: photoPath,
      measurements: measurements ?? this.measurements,
      userId: userId,
      createdAt: createdAt,
      objectType: objectType,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'projectId': projectId,
        'photoPath': photoPath,
        'measurements':
            jsonEncode(measurements.map((m) => m.toMap()).toList()),
        'userId': userId,
        'createdAt': createdAt.toIso8601String(),
        'objectType': objectType,
      };

  factory MeasurementRecord.fromMap(Map<String, dynamic> map) {
    final raw = jsonDecode(map['measurements'] as String) as List<dynamic>;
    return MeasurementRecord(
      id: map['id'] as String,
      projectId: map['projectId'] as String,
      photoPath: map['photoPath'] as String,
      measurements: raw
          .map((e) => Measurement.fromMap(e as Map<String, dynamic>))
          .toList(),
      userId: map['userId'] as String,
      createdAt: DateTime.parse(map['createdAt'] as String),
      objectType: map['objectType'] as String?,
    );
  }
}
