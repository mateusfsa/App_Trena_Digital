import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../models/annotation.dart';
import '../../models/calibration.dart';
import '../../models/measurement.dart';
import '../../models/measurement_record.dart';
import '../../providers/project_provider.dart';
import '../../services/auth_service.dart';
import '../../services/bluetooth_measure_service.dart';
import '../../services/calibration_service.dart';
import '../../services/scale_engine.dart';
import '../../widgets/annotation_painter.dart';
import '../../widgets/magnifier_loupe.dart';

enum _Target { largura, altura }

/// Fluxo de medição por foto + escala (distância focal).
/// Passos 3 a 6 do caso de uso: foto base, ler D, calcular largura/altura/área,
/// e ajustes rápidos (refazer calibração / repetir marcação).
class ScaleMeasureScreen extends StatefulWidget {
  final String photoPath;
  final String objectType;
  final bool manualMode;

  const ScaleMeasureScreen({
    super.key,
    required this.photoPath,
    required this.objectType,
    required this.manualMode,
  });

  @override
  State<ScaleMeasureScreen> createState() => _ScaleMeasureScreenState();
}

class _ScaleMeasureScreenState extends State<ScaleMeasureScreen> {
  final _uuid = const Uuid();
  final _bt = BluetoothMeasureService.instance;

  Calibration? _calib;
  double _imageAspect = 4 / 3;
  bool _ready = false;
  bool _waitingReading = false;

  _Target _target = _Target.largura;
  Annotation? _width;
  Annotation? _height;
  Offset? _touch; // posição do dedo para a lupa

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final bytes = await File(widget.photoPath).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final w = frame.image.width.toDouble();
    final h = frame.image.height.toDouble();

    // Passo: obter a distância focal (EXIF -> manual).
    double? focal = await CalibrationService.instance
        .focalPixelsFromExif(widget.photoPath, w);
    CalibrationSource source = CalibrationSource.exif;
    if (focal == null) {
      final f35 = await _promptFocal35();
      focal = CalibrationService.instance
          .focalPixelsFromManual35mm(f35 ?? 26, w);
      source = CalibrationSource.manual;
    }

    if (!mounted) return;
    setState(() {
      _imageAspect = w / h;
      _calib = Calibration(
        focalPixels: focal!,
        imageWidthPx: w,
        imageHeightPx: h,
        distanceMeters: 0,
        source: source,
      );
      _ready = true;
    });
  }

  // ----- Distância D (escala) -----

  Future<void> _readDistance() async {
    if (widget.manualMode || !_bt.isConnected) {
      final d = await _promptDistance();
      if (d != null) _setDistance(d);
      return;
    }
    setState(() => _waitingReading = true);
    final completer = Completer<double?>();
    final sub = _bt.readings.listen((r) {
      if (!completer.isCompleted) completer.complete(r.meters);
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Aponte ao plano e pressione medir na trena.'),
        ),
      );
    }
    final d = await completer.future
        .timeout(const Duration(seconds: 30), onTimeout: () => null);
    await sub.cancel();
    if (!mounted) return;
    setState(() => _waitingReading = false);
    if (d != null) {
      _setDistance(d);
    } else {
      final manual = await _promptDistance();
      if (manual != null) _setDistance(manual);
    }
  }

  void _setDistance(double d) {
    setState(() {
      _calib = _calib?.copyWith(distanceMeters: d);
    });
  }

  // ----- Marcação de pontos -----

  void _onPanStart(DragStartDetails e, Size size) {
    final n = _norm(e.localPosition, size);
    final a = Annotation(id: _uuid.v4(), start: n, end: n);
    setState(() {
      _touch = e.localPosition;
      if (_target == _Target.largura) {
        _width = a.copyWith(label: 'Largura');
      } else {
        _height = a.copyWith(label: 'Altura');
      }
    });
  }

  void _onPanUpdate(DragUpdateDetails e, Size size) {
    final n = _norm(e.localPosition, size);
    setState(() {
      _touch = e.localPosition;
      if (_target == _Target.largura && _width != null) {
        _width = _width!.copyWith(end: n);
      } else if (_target == _Target.altura && _height != null) {
        _height = _height!.copyWith(end: n);
      }
    });
  }

  void _endTouch() => setState(() => _touch = null);

  Offset _norm(Offset pos, Size size) => Offset(
        (pos.dx / size.width).clamp(0.0, 1.0),
        (pos.dy / size.height).clamp(0.0, 1.0),
      );

  // ----- Cálculo -----

  double? _segMeters(Annotation? a) {
    final c = _calib;
    if (a == null || c == null || !c.isComplete) return null;
    return ScaleEngine.segmentMeters(
      aNorm: a.start,
      bNorm: a.end,
      imageWidthPx: c.imageWidthPx,
      imageHeightPx: c.imageHeightPx,
      distanceMeters: c.distanceMeters,
      focalPixels: c.focalPixels,
    );
  }

  double? get _widthM => _segMeters(_width);
  double? get _heightM => _segMeters(_height);
  double? get _areaM2 =>
      (_widthM != null && _heightM != null) ? _widthM! * _heightM! : null;

  // ----- Ajustes -----

  Future<void> _recalibrate() async {
    // Refaz a leitura da distância (e permite trocar a focal se manual).
    await _readDistance();
  }

  void _clearMarks() => setState(() {
        _width = null;
        _height = null;
      });

  // ----- Salvar -----

  Future<void> _save() async {
    final c = _calib!;
    final now = DateTime.now();
    final user = AuthService.instance.currentUserId;

    Measurement build(Annotation a, double meters, String unit) => Measurement(
          id: _uuid.v4(),
          value: meters,
          unit: unit,
          annotation: a,
          source: widget.manualMode
              ? MeasurementSource.manual
              : MeasurementSource.bluetooth,
          deviceModel: widget.manualMode ? null : _bt.deviceModel,
          createdAt: now,
        );

    final measurements = <Measurement>[];
    if (_width != null && _widthM != null) {
      measurements.add(build(_width!, _widthM!, 'm'));
    }
    if (_height != null && _heightM != null) {
      measurements.add(build(_height!, _heightM!, 'm'));
    }
    if (_areaM2 != null) {
      // A área reaproveita o segmento de largura apenas como âncora visual.
      measurements.add(build(
        _width!.copyWith(label: 'Área'),
        _areaM2!,
        'm²',
      ));
    }

    // Copia a foto para local permanente.
    final dir = await getApplicationDocumentsDirectory();
    final photosDir = Directory(p.join(dir.path, 'photos'));
    if (!photosDir.existsSync()) photosDir.createSync(recursive: true);
    final destPath = p.join(
        photosDir.path, '${_uuid.v4()}${p.extension(widget.photoPath)}');
    await File(widget.photoPath).copy(destPath);

    final record = MeasurementRecord(
      id: _uuid.v4(),
      projectId: context.read<ProjectProvider>().project!.id,
      photoPath: destPath,
      measurements: measurements,
      userId: user,
      createdAt: now,
      objectType: widget.objectType,
    );

    if (!mounted) return;
    Navigator.pop(context, record);
  }

  // ----- Diálogos -----

  Future<double?> _promptFocal35() {
    final ctrl = TextEditingController(text: '26');
    return showDialog<double>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Distância focal (equiv. 35 mm)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'A foto não traz a focal nos metadados. Informe a focal '
              'equivalente a 35 mm da câmera (ex.: 26 mm). Veja nas '
              'especificações do aparelho.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(suffixText: 'mm'),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(
                ctx, double.tryParse(ctrl.text.replaceAll(',', '.'))),
            child: const Text('Usar'),
          ),
        ],
      ),
    );
  }

  Future<double?> _promptDistance() {
    final ctrl = TextEditingController();
    return showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Distância ao plano (D)'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(suffixText: 'm'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final v = double.tryParse(ctrl.text.replaceAll(',', '.'));
              if (v != null && v > 0) Navigator.pop(ctx, v);
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _calib;
    final annotations = <Annotation>[
      if (_width != null) _width!,
      if (_height != null) _height!,
    ];
    final values = <String, Measurement>{};
    final now = DateTime.now();
    if (_width != null && _widthM != null) {
      values[_width!.id] = Measurement(
        id: 'w',
        value: _widthM!,
        unit: 'm',
        annotation: _width!,
        source: MeasurementSource.bluetooth,
        createdAt: now,
      );
    }
    if (_height != null && _heightM != null) {
      values[_height!.id] = Measurement(
        id: 'h',
        value: _heightM!,
        unit: 'm',
        annotation: _height!,
        source: MeasurementSource.bluetooth,
        createdAt: now,
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text('Medição por escala — ${widget.objectType}')),
      body: !_ready
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: _imageAspect,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final size = constraints.biggest;
                          return GestureDetector(
                            onPanStart: (e) => _onPanStart(e, size),
                            onPanUpdate: (e) => _onPanUpdate(e, size),
                            onPanEnd: (_) => _endTouch(),
                            onPanCancel: _endTouch,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.file(File(widget.photoPath),
                                    fit: BoxFit.cover),
                                CustomPaint(
                                  painter: AnnotationPainter(
                                    annotations: annotations,
                                    valuesByAnnotation: values,
                                  ),
                                ),
                                if (_waitingReading)
                                  Container(
                                    color: Colors.black54,
                                    alignment: Alignment.center,
                                    child: const Text(
                                      'Aguardando distância da trena…',
                                      style: TextStyle(color: Colors.white),
                                    ),
                                  ),
                                if (!_waitingReading)
                                  MagnifierLoupe(
                                      position: _touch, viewport: size),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                _panel(c!),
              ],
            ),
    );
  }

  Widget _panel(Calibration c) {
    final hasD = c.distanceMeters > 0;
    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Foco: ${c.sourceLabel} • '
              'D: ${hasD ? '${c.distanceMeters.toStringAsFixed(3)} m' : '—'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            SegmentedButton<_Target>(
              segments: const [
                ButtonSegment(value: _Target.largura, label: Text('Largura')),
                ButtonSegment(value: _Target.altura, label: Text('Altura')),
              ],
              selected: {_target},
              onSelectionChanged: (s) => setState(() => _target = s.first),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              children: [
                _result('Largura', _widthM, 'm'),
                _result('Altura', _heightM, 'm'),
                _result('Área', _areaM2, 'm²'),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _waitingReading ? null : _readDistance,
                    icon: const Icon(Icons.straighten),
                    label: Text(hasD ? 'Reler D' : 'Ler distância D'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Refazer calibração',
                  onPressed: _waitingReading ? null : _recalibrate,
                  icon: const Icon(Icons.refresh),
                ),
                IconButton(
                  tooltip: 'Repetir marcação',
                  onPressed: _clearMarks,
                  icon: const Icon(Icons.layers_clear),
                ),
              ],
            ),
            const SizedBox(height: 4),
            FilledButton.icon(
              onPressed: (_widthM != null || _heightM != null) ? _save : null,
              icon: const Icon(Icons.save),
              label: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _result(String label, double? value, String unit) {
    return Chip(
      label: Text(
        '$label: ${value != null ? '${value.toStringAsFixed(3)} $unit' : '—'}',
      ),
    );
  }
}
