import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/bluetooth_measure_service.dart';
import '../../services/trena_parsers.dart';

/// Modo diagnóstico: captura os frames brutos enviados pela trena conectada e
/// mostra todas as interpretações plausíveis. Serve para identificar o formato
/// exato de aparelhos ainda não mapeados (ex.: Mileseey M120-B).
///
/// Como usar: conecte a trena, abra esta tela, aponte e pressione o botão de
/// medir no aparelho algumas vezes. Compartilhe o log para que o protocolo seja
/// finalizado.
class TrenaDiagnosticScreen extends StatefulWidget {
  const TrenaDiagnosticScreen({super.key});

  @override
  State<TrenaDiagnosticScreen> createState() => _TrenaDiagnosticScreenState();
}

class _TrenaDiagnosticScreenState extends State<TrenaDiagnosticScreen> {
  final _bt = BluetoothMeasureService.instance;
  final List<TrenaRawFrame> _frames = [];
  StreamSubscription<TrenaRawFrame>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = _bt.rawFrames.listen((f) {
      setState(() {
        _frames.insert(0, f);
        if (_frames.length > 50) _frames.removeLast();
      });
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  String _buildLog() {
    final sb = StringBuffer('Trena: ${_bt.deviceModel}\n\nServiços:\n');
    for (final s in _bt.discoveredServices) {
      sb.writeln('  ${s.uuid.str}');
      for (final c in s.characteristics) {
        final p = <String>[
          if (c.properties.notify) 'notify',
          if (c.properties.indicate) 'indicate',
          if (c.properties.read) 'read',
          if (c.properties.write) 'write',
        ].join(',');
        sb.writeln('    ${c.uuid.str} [$p]');
      }
    }
    sb.writeln('\nFrames:');
    for (final f in _frames.reversed) {
      sb.writeln('  ${f.charUuid}: ${TrenaParsers.hex(f.bytes)}');
      for (final i in TrenaParsers.interpret(f.bytes)) {
        sb.writeln('      $i');
      }
    }
    return sb.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Diagnóstico da trena'),
        actions: [
          IconButton(
            tooltip: 'Copiar log',
            icon: const Icon(Icons.copy_all),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: _buildLog()));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Log copiado.')),
                );
              }
            },
          ),
          IconButton(
            tooltip: 'Limpar',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => setState(_frames.clear),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: Theme.of(context).colorScheme.secondaryContainer,
            padding: const EdgeInsets.all(12),
            child: Text(
              _bt.isConnected
                  ? 'Conectado a ${_bt.deviceModel}. Pressione "medir" no '
                      'aparelho para capturar frames.'
                  : 'Trena não conectada. Conecte antes de diagnosticar.',
            ),
          ),
          Expanded(
            child: _frames.isEmpty
                ? const Center(child: Text('Aguardando frames…'))
                : ListView.separated(
                    itemCount: _frames.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final f = _frames[i];
                      final interps = TrenaParsers.interpret(f.bytes);
                      return ListTile(
                        title: Text(TrenaParsers.hex(f.bytes),
                            style: const TextStyle(fontFamily: 'monospace')),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('char ${f.charUuid}',
                                style:
                                    Theme.of(context).textTheme.bodySmall),
                            if (interps.isEmpty)
                              const Text('sem leitura plausível')
                            else
                              ...interps.map((x) => Text('• $x')),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
