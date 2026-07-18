import 'package:flutter/material.dart';

/// Passo 1 — escolha do tipo de elemento a medir.
class ObjectTypeSheet extends StatelessWidget {
  const ObjectTypeSheet({super.key});

  static const _types = <(String, IconData)>[
    ('Parede', Icons.crop_square),
    ('Porta', Icons.sensor_door_outlined),
    ('Janela', Icons.window_outlined),
    ('Objeto (plano)', Icons.category_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Tipo de medição',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            ..._types.map(
              (t) => ListTile(
                leading: Icon(t.$2),
                title: Text(t.$1),
                onTap: () => Navigator.pop(context, t.$1),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
