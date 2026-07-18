import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../models/annotation.dart';
import '../../models/measurement.dart';
import '../../models/measurement_record.dart';
import '../../providers/project_provider.dart';
import '../../services/auth_service.dart';
import '../../services/bluetooth_measure_service.dart';
import '../../widgets/annotation_painter.dart';
import '../../widgets/magnifier_loupe.dart';

/// Passos 4 a 7: indicar a dimensão na foto, medir (BLE ou manual),
/// associar o valor à indicação e salvar. Suporta múltiplas medições.
class AnnotateScreen extends StatefulWidget {
  final String photoPath;
  final bool manualMode;

  /// Quando informado, a tela entra em modo edição/remedição: pré-carrega as
  /// medições existentes e, ao salvar, preserva id/projeto/foto/data de criação
  /// em vez de criar um novo registro.
  final MeasurementRecord? existingRecord;

  const AnnotateScreen({
    super.key,
    required this.photoPath,
    required this.manualMode,
    this.existingRecord,
  });

  @override
  State<AnnotateScreen> createState() => _AnnotateScreenState();
}

class _AnnotateScreenState extends State<AnnotateScreen> {
  final _uuid = const Uuid();
  final _bt = BluetoothMeasureService.instance;

  final List<Annotation> _annotations = [];
  final Map<String, Measurement> _values = {};

  Annotation? _draft; // dimensão sendo desenhada / aguardando medição
  Offset? _touch; // posição do dedo para a lupa
  double _imageAspect = 4 / 3;
  bool _waitingReading = false;
  StreamSubscription<TrenaReading>? _readingSub;

  @override
  void initState() {
    super.initState();
    _preloadExisting();
    _loadImageSize();
  }

  void _preloadExisting() {
    final existing = widget.existingRecord;
    if (existing == null) return;
    for (final m in existing.measurements) {
      _annotations.add(m.annotation);
      _values[m.annotation.id] = m;
    }
  }

  Future<void> _loadImageSize() async {
    final bytes = await File(widget.photoPath).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    if (!mounted) return;
    setState(() {
      _imageAspect = frame.image.width / frame.image.height;
    });
  }

  // ---------- Passo 4: desenhar a indicação ----------

  void _onPanStart(DragStartDetails d, Size size) {
    if (_waitingReading) return;
    final n = _normalize(d.localPosition, size);
    setState(() {
      _draft = Annotation(id: _uuid.v4(), start: n, end: n);
      _touch = d.localPosition;
    });
  }

  void _onPanUpdate(DragUpdateDetails d, Size size) {
    if (_draft == null) return;
    setState(() {
      _draft = _draft!.copyWith(end: _normalize(d.localPosition, size));
      _touch = d.localPosition;
    });
  }

  void _endTouch() => setState(() => _touch = null);

  Offset _normalize(Offset pos, Size size) => Offset(
        (pos.dx / size.width).clamp(0.0, 1.0),
        (pos.dy / size.height).clamp(0.0, 1.0),
      );

  // ---------- Passos 5 e 6: medir e associar ----------

  Future<void> _measureDraft() async {
    final draft = _draft;
    if (draft == null) return;

    final label = await _promptLabel();
    if (label == null) return; // cancelado
    final named = draft.copyWith(label: label.isEmpty ? null : label);

    if (widget.manualMode || !_bt.isConnected) {
      await _measureManually(named);
    } else {
      await _measureWithTrena(named);
    }
  }

  Future<void> _measureWithTrena(Annotation annotation) async {
    setState(() => _waitingReading = true);
    _readingSub?.cancel();

    final completer = Completer<TrenaReading?>();
    _readingSub = _bt.readings.listen((r) {
      if (!completer.isCompleted) completer.complete(r);
    });

    // Passo 5 — instrução ao usuário.
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Aponte a trena e pressione o botão de medir no aparelho.'),
          duration: Duration(seconds: 4),
        ),
      );
    }

    final reading = await completer.future
        .timeout(const Duration(seconds: 30), onTimeout: () => null);
    await _readingSub?.cancel();
    _readingSub = null;

    if (!mounted) return;
    setState(() => _waitingReading = false);

    if (reading == null) {
      // Sem leitura: oferece manual como fallback.
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tempo esgotado. Insira manualmente.')),
      );
      await _measureManually(annotation);
      return;
    }

    _commit(
      annotation,
      value: reading.meters,
      unit: 'm',
      source: MeasurementSource.bluetooth,
      device: reading.deviceModel,
    );
  }

  Future<void> _measureManually(Annotation annotation) async {
    final result = await _promptManualValue();
    if (result == null) return;
    _commit(
      annotation,
      value: result.$1,
      unit: result.$2,
      source: MeasurementSource.manual,
      device: null,
    );
  }

  void _commit(
    Annotation annotation, {
    required double value,
    required String unit,
    required MeasurementSource source,
    String? device,
  }) {
    final measurement = Measurement(
      id: _uuid.v4(),
      value: value,
      unit: unit,
      annotation: annotation,
      source: source,
      deviceModel: device,
      createdAt: DateTime.now(),
    );
    setState(() {
      _annotations.add(annotation);
      _values[annotation.id] = measurement;
      _draft = null; // pronto para medir mais dimensões
    });
  }

  // ---------- Passo 7: salvar ----------

  Future<void> _save() async {
    final existing = widget.existingRecord;
    final measurements = _annotations.map((a) => _values[a.id]!).toList();

    final MeasurementRecord record;
    if (existing != null) {
      // Modo edição: foto já é permanente; preserva identidade e data.
      record = existing.copyWith(measurements: measurements);
    } else {
      // Novo registro: copia a foto para um local permanente.
      final dir = await getApplicationDocumentsDirectory();
      final photosDir = Directory(p.join(dir.path, 'photos'));
      if (!photosDir.existsSync()) photosDir.createSync(recursive: true);
      final destPath = p.join(
          photosDir.path, '${_uuid.v4()}${p.extension(widget.photoPath)}');
      await File(widget.photoPath).copy(destPath);

      final provider = context.read<ProjectProvider>();
      record = MeasurementRecord(
        id: _uuid.v4(),
        projectId: provider.project!.id,
        photoPath: destPath,
        measurements: measurements,
        userId: AuthService.instance.currentUserId,
        createdAt: DateTime.now(),
      );
    }

    if (!mounted) return;
    Navigator.pop(context, record);
  }

  // ---------- Diálogos ----------

  Future<String?> _promptLabel() {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nome da dimensão'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'ex.: Largura, Altura (opcional)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
  }

  Future<(double, String)?> _promptManualValue() {
    final controller = TextEditingController();
    String unit = 'm';
    return showDialog<(double, String)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Inserir medição'),
          content: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                      decimal: true),
                  decoration: const InputDecoration(labelText: 'Valor'),
                ),
              ),
              const SizedBox(width: 12),
              DropdownButton<String>(
                value: unit,
                items: const ['m', 'cm', 'mm', 'ft']
                    .map((u) =>
                        DropdownMenuItem(value: u, child: Text(u)))
                    .toList(),
                onChanged: (v) => setLocal(() => unit = v ?? 'm'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final v = double.tryParse(
                    controller.text.replaceAll(',', '.'));
                if (v != null && v > 0) Navigator.pop(ctx, (v, unit));
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _readingSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canMeasure = _draft != null && !_waitingReading;
    final canSave = _values.isNotEmpty && !_waitingReading;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existingRecord != null
            ? 'Editar / remedir'
            : 'Indicar e medir'),
        actions: [
          if (widget.manualMode)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: Center(child: Text('Modo manual')),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: _imageAspect,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final size = constraints.biggest;
                    return GestureDetector(
                      onPanStart: (d) => _onPanStart(d, size),
                      onPanUpdate: (d) => _onPanUpdate(d, size),
                      onPanEnd: (_) => _endTouch(),
                      onPanCancel: _endTouch,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.file(File(widget.photoPath),
                              fit: BoxFit.cover),
                          CustomPaint(
                            painter: AnnotationPainter(
                              annotations: _annotations,
                              valuesByAnnotation: _values,
                              draft: _draft,
                            ),
                          ),
                          if (_waitingReading)
                            Container(
                              color: Colors.black54,
                              alignment: Alignment.center,
                              child: const Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircularProgressIndicator(),
                                  SizedBox(height: 12),
                                  Text(
                                    'Aguardando medição da trena…',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                ],
                              ),
                            ),
                          if (!_waitingReading)
                            MagnifierLoupe(position: _touch, viewport: size),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          _instructionBar(),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: canMeasure ? _measureDraft : null,
                      icon: Icon(widget.manualMode
                          ? Icons.keyboard
                          : Icons.straighten),
                      label: Text(widget.manualMode
                          ? 'Inserir valor'
                          : 'Medir dimensão'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: canSave ? _save : null,
                      icon: const Icon(Icons.save),
                      label: Text('Salvar (${_values.length})'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _instructionBar() {
    final String text;
    if (_draft != null) {
      text = 'Toque em "Medir dimensão" para registrar o valor desta linha.';
    } else if (_values.isEmpty) {
      text = 'Passo 4: arraste sobre a foto para indicar a dimensão.';
    } else {
      text = 'Desenhe outra linha para medir mais dimensões, ou salve.';
    }
    return Container(
      width: double.infinity,
      color: Theme.of(context).colorScheme.secondaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Text(text, textAlign: TextAlign.center),
    );
  }
}
