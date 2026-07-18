import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../services/bluetooth_measure_service.dart';

/// Resultado da etapa de conexão.
class ConnectResult {
  /// true quando o usuário optou por inserção manual (fluxo alternativo).
  final bool manual;
  const ConnectResult({required this.manual});
}

/// Passo 2 — Conectar Trena.
/// Lista dispositivos próximos e conecta. Em caso de falha, oferece tentar
/// novamente ou seguir com inserção manual (fluxo "Falha na Conexão").
class BluetoothConnectSheet extends StatefulWidget {
  const BluetoothConnectSheet({super.key});

  @override
  State<BluetoothConnectSheet> createState() => _BluetoothConnectSheetState();
}

class _BluetoothConnectSheetState extends State<BluetoothConnectSheet> {
  final _bt = BluetoothMeasureService.instance;
  List<ScanResult> _results = [];
  bool _scanning = false;
  bool _connecting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<bool> _ensurePermissions() async {
    final statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();
    return statuses.values.every((s) => s.isGranted || s.isLimited);
  }

  Future<void> _scan() async {
    setState(() {
      _error = null;
      _scanning = true;
      _results = [];
    });
    try {
      if (!await _ensurePermissions()) {
        throw StateError('Permissões de Bluetooth negadas.');
      }
      if (!await _bt.isBluetoothOn()) {
        throw StateError('Ative o Bluetooth do dispositivo.');
      }
      final found = await _bt.scan();
      if (!mounted) return;
      setState(() => _results = found);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _connect(ScanResult r) async {
    setState(() {
      _connecting = true;
      _error = null;
    });
    try {
      await _bt.connect(r.device);
      if (!mounted) return;
      Navigator.pop(context, const ConnectResult(manual: false));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _connecting = false;
        _error = 'Falha ao conectar. Tente novamente ou insira manualmente.';
      });
    }
  }

  void _useManual() =>
      Navigator.pop(context, const ConnectResult(manual: true));

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.bluetooth_searching),
                const SizedBox(width: 8),
                Text('Conectar trena',
                    style: Theme.of(context).textTheme.titleLarge),
                const Spacer(),
                IconButton(
                  onPressed: _scanning ? null : _scan,
                  icon: const Icon(Icons.refresh),
                  tooltip: 'Procurar novamente',
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_error != null)
              Container(
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: Colors.red),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_error!)),
                  ],
                ),
              ),
            SizedBox(
              height: 240,
              child: _scanning
                  ? const Center(child: CircularProgressIndicator())
                  : _results.isEmpty
                      ? const Center(child: Text('Nenhuma trena encontrada.'))
                      : ListView.builder(
                          itemCount: _results.length,
                          itemBuilder: (_, i) {
                            final r = _results[i];
                            return ListTile(
                              leading: const Icon(Icons.straighten),
                              title: Text(r.device.platformName),
                              subtitle: Text('Sinal: ${r.rssi} dBm'),
                              trailing: _connecting
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
                                  : const Icon(Icons.link),
                              onTap:
                                  _connecting ? null : () => _connect(r),
                            );
                          },
                        ),
            ),
            const Divider(),
            TextButton.icon(
              onPressed: _connecting ? null : _useManual,
              icon: const Icon(Icons.keyboard),
              label: const Text('Inserir medições manualmente'),
            ),
          ],
        ),
      ),
    );
  }
}
