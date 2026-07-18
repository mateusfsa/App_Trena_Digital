import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'trena_parsers.dart';

/// Resultado de uma leitura recebida da trena.
class TrenaReading {
  final double meters;
  final String deviceModel;
  TrenaReading(this.meters, this.deviceModel);
}

/// Frame bruto recebido de uma característica (para o modo diagnóstico).
class TrenaRawFrame {
  final String serviceUuid;
  final String charUuid;
  final List<int> bytes;
  final DateTime at;
  TrenaRawFrame({
    required this.serviceUuid,
    required this.charUuid,
    required this.bytes,
    required this.at,
  });
}

/// Estado de conexão exposto à UI.
enum TrenaConnectionState { idle, scanning, connecting, connected, error }

/// Serviço responsável por descobrir, conectar e receber medições de uma
/// trena laser Bluetooth (ex.: Leica DISTO, Mileseey M120-B, Sndway).
///
/// Em vez de depender de UUIDs específicos de cada fabricante, assina todas as
/// características de notificação e delega a decodificação ao parser
/// multi-estratégia [TrenaParsers]. O stream [rawFrames] e [discoveredServices]
/// alimentam o modo diagnóstico, usado para identificar o formato exato de um
/// aparelho ainda não mapeado (como a Mileseey M120-B).
class BluetoothMeasureService {
  BluetoothMeasureService._();
  static final BluetoothMeasureService instance = BluetoothMeasureService._();

  final _stateController =
      StreamController<TrenaConnectionState>.broadcast();
  final _readingController = StreamController<TrenaReading>.broadcast();
  final _rawController = StreamController<TrenaRawFrame>.broadcast();

  /// Estado da conexão (idle, scanning, connecting, connected, error).
  Stream<TrenaConnectionState> get state => _stateController.stream;

  /// Leituras de distância recebidas da trena (passo 6 do caso de uso).
  Stream<TrenaReading> get readings => _readingController.stream;

  /// Frames brutos de todas as características notify (modo diagnóstico).
  Stream<TrenaRawFrame> get rawFrames => _rawController.stream;

  BluetoothDevice? _device;
  String _deviceModel = 'Trena Bluetooth';
  final List<StreamSubscription<dynamic>> _subs = [];
  List<BluetoothService> _services = [];

  /// Serviços/características descobertos na última conexão (diagnóstico).
  List<BluetoothService> get discoveredServices => _services;

  String get deviceModel => _deviceModel;
  bool get isConnected => _device?.isConnected ?? false;

  /// Verifica se o Bluetooth está disponível e ligado.
  Future<bool> isBluetoothOn() async {
    if (!await FlutterBluePlus.isSupported) return false;
    final state = await FlutterBluePlus.adapterState.first;
    return state == BluetoothAdapterState.on;
  }

  /// Procura dispositivos por [timeout]. Retorna a lista encontrada para que
  /// o usuário escolha a sua trena na lista (passo 2 do caso de uso).
  Future<List<ScanResult>> scan({
    Duration timeout = const Duration(seconds: 6),
  }) async {
    _stateController.add(TrenaConnectionState.scanning);
    final results = <String, ScanResult>{};
    final sub = FlutterBluePlus.scanResults.listen((batch) {
      for (final r in batch) {
        // Filtra ruído: apenas dispositivos com nome.
        if (r.device.platformName.isNotEmpty) {
          results[r.device.remoteId.str] = r;
        }
      }
    });
    try {
      await FlutterBluePlus.startScan(timeout: timeout);
      await FlutterBluePlus.isScanning.where((s) => s == false).first;
    } finally {
      await sub.cancel();
    }
    _stateController.add(TrenaConnectionState.idle);
    final list = results.values.toList()
      ..sort((a, b) => b.rssi.compareTo(a.rssi));
    return list;
  }

  /// Conecta ao dispositivo escolhido e assina as notificações de medição.
  /// Lança exceção em caso de falha (tratada pela UI -> fluxo "Falha na
  /// Conexão").
  Future<void> connect(BluetoothDevice device) async {
    _stateController.add(TrenaConnectionState.connecting);
    try {
      _device = device;
      _deviceModel = device.platformName.isNotEmpty
          ? device.platformName
          : 'Trena Bluetooth';

      // Reconecta automaticamente se cair durante o uso.
      _subs.add(device.connectionState.listen((s) {
        if (s == BluetoothConnectionState.disconnected) {
          _stateController.add(TrenaConnectionState.idle);
        }
      }));

      await device.connect(timeout: const Duration(seconds: 12));
      await _subscribeToMeasurements(device);
      _stateController.add(TrenaConnectionState.connected);
    } catch (e) {
      _stateController.add(TrenaConnectionState.error);
      await disconnect();
      rethrow;
    }
  }

  Future<void> _subscribeToMeasurements(BluetoothDevice device) async {
    final services = await device.discoverServices();
    _services = services;

    var subscribed = 0;
    // Assina TODAS as características notify/indicate. Como os UUIDs exatos
    // variam por fabricante (Leica, Mileseey, Sndway…), deixamos o parser
    // multi-estratégia identificar a distância, e o modo diagnóstico vê tudo.
    for (final s in services) {
      for (final c in s.characteristics) {
        if (!c.properties.notify && !c.properties.indicate) continue;
        try {
          await c.setNotifyValue(true);
        } catch (_) {
          continue;
        }
        subscribed++;
        final serviceUuid = s.uuid.str;
        final charUuid = c.uuid.str;
        _subs.add(c.lastValueStream.listen((data) {
          if (data.isEmpty) return;
          _rawController.add(TrenaRawFrame(
            serviceUuid: serviceUuid,
            charUuid: charUuid,
            bytes: List<int>.from(data),
            at: DateTime.now(),
          ));
          final meters = TrenaParsers.autoMeters(data);
          if (meters != null) {
            _readingController.add(TrenaReading(meters, _deviceModel));
          }
        }));
      }
    }

    if (subscribed == 0) {
      throw StateError(
        'Nenhuma característica de notificação encontrada neste dispositivo.',
      );
    }
  }

  /// Interpreta o payload BLE como distância em metros.
  /// Leica DISTO entrega float IEEE-754 de 32 bits (little-endian).
  ///
  /// Pública e estática para ser testável de forma isolada (sem BLE real).
  /// Retorna `null` para pacotes curtos, NaN/infinito ou valores fora da faixa
  /// plausível (0..500 m), descartando lixo e pacotes de status.
  static double? parseDistanceMeters(List<int> data) {
    if (data.length < 4) return null;
    final bytes = Uint8List.fromList(data.sublist(0, 4));
    final value = ByteData.sublistView(bytes).getFloat32(0, Endian.little);
    if (value.isNaN || value.isInfinite || value < 0 || value > 500) {
      return null;
    }
    return value;
  }

  Future<void> disconnect() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    try {
      await _device?.disconnect();
    } catch (_) {}
    _device = null;
  }

  void dispose() {
    _stateController.close();
    _readingController.close();
    _rawController.close();
  }
}
