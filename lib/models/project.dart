/// Projeto ao qual as medições são associadas (pré-condição: projeto aberto).
class Project {
  final String id;
  final String name;
  final String? client;
  final DateTime createdAt;

  const Project({
    required this.id,
    required this.name,
    required this.createdAt,
    this.client,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'client': client,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Project.fromMap(Map<String, dynamic> map) => Project(
        id: map['id'] as String,
        name: map['name'] as String,
        client: map['client'] as String?,
        createdAt: DateTime.parse(map['createdAt'] as String),
      );
}
