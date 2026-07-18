import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/annotation.dart';
import '../models/measurement.dart';
import '../models/measurement_record.dart';
import '../providers/project_provider.dart';
import '../services/export_service.dart';
import '../widgets/annotation_painter.dart';
import 'capture/annotate_screen.dart';
import 'capture/bluetooth_connect_sheet.dart';

/// Detalhe de um registro: visualizar, editar e excluir medições, excluir o
/// registro inteiro, remedir (reabrir a foto) e exportar.
class RecordDetailScreen extends StatefulWidget {
  final MeasurementRecord record;
  const RecordDetailScreen({super.key, required this.record});

  @override
  State<RecordDetailScreen> createState() => _RecordDetailScreenState();
}

class _RecordDetailScreenState extends State<RecordDetailScreen> {
  late MeasurementRecord _record = widget.record;
  double _imageAspect = 4 / 3;

  static final _df = DateFormat('dd/MM/yyyy HH:mm');

  @override
  void initState() {
    super.initState();
    _loadImageSize();
  }

  Future<void> _loadImageSize() async {
    final file = File(_record.photoPath);
    if (!file.existsSync()) return;
    final codec = await ui.instantiateImageCodec(await file.readAsBytes());
    final frame = await codec.getNextFrame();
    if (!mounted) return;
    setState(() => _imageAspect = frame.image.width / frame.image.height);
  }

  Map<String, Measurement> get _valuesByAnnotation =>
      {for (final m in _record.measurements) m.annotation.id: m};

  Future<void> _persist(MeasurementRecord updated) async {
    setState(() => _record = updated);
    await context.read<ProjectProvider>().updateRecord(updated);
  }

  // ----- Editar uma medição -----

  Future<void> _editMeasurement(Measurement m) async {
    final result = await _promptEdit(m);
    if (result == null) return;
    final updated = Measurement(
      id: m.id,
      value: result.value,
      unit: result.unit,
      annotation: m.annotation.copyWith(
        label: result.label.isEmpty ? null : result.label,
      ),
      source: m.source,
      deviceModel: m.deviceModel,
      createdAt: m.createdAt,
    );
    final list = _record.measurements
        .map((x) => x.id == m.id ? updated : x)
        .toList();
    await _persist(_record.copyWith(measurements: list));
  }

  Future<void> _deleteMeasurement(Measurement m) async {
    final ok = await _confirm('Excluir esta medição?');
    if (!ok) return;
    final list = _record.measurements.where((x) => x.id != m.id).toList();
    await _persist(_record.copyWith(measurements: list));
  }

  Future<void> _deleteRecord() async {
    final ok = await _confirm('Excluir o registro inteiro (foto e medições)?');
    if (!ok || !mounted) return;
    await context.read<ProjectProvider>().removeRecord(_record.id);
    if (mounted) Navigator.pop(context);
  }

  // ----- Remedir -----

  Future<void> _remeasure() async {
    final connect = await showModalBottomSheet<ConnectResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const BluetoothConnectSheet(),
    );
    if (connect == null || !mounted) return;

    final updated = await Navigator.of(context).push<MeasurementRecord>(
      MaterialPageRoute(
        builder: (_) => AnnotateScreen(
          photoPath: _record.photoPath,
          manualMode: connect.manual,
          existingRecord: _record,
        ),
      ),
    );
    if (updated != null) await _persist(updated);
  }

  // ----- Export -----

  Future<void> _export(bool pdf) async {
    final svc = ExportService.instance;
    final project = context.read<ProjectProvider>().project!;
    if (pdf) {
      await svc.sharePdf(project, [_record]);
    } else {
      await svc.shareCsv(project, [_record]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = File(_record.photoPath);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Registro'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) {
              switch (v) {
                case 'pdf':
                  _export(true);
                case 'csv':
                  _export(false);
                case 'delete':
                  _deleteRecord();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'pdf', child: Text('Exportar PDF')),
              PopupMenuItem(value: 'csv', child: Text('Exportar planilha')),
              PopupMenuItem(value: 'delete', child: Text('Excluir registro')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _remeasure,
        icon: const Icon(Icons.straighten),
        label: const Text('Remedir'),
      ),
      body: ListView(
        children: [
          if (file.existsSync())
            AspectRatio(
              aspectRatio: _imageAspect,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.file(file, fit: BoxFit.cover),
                  CustomPaint(
                    painter: AnnotationPainter(
                      annotations:
                          _record.measurements.map((m) => m.annotation).toList(),
                      valuesByAnnotation: _valuesByAnnotation,
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              'Registrado em ${_df.format(_record.createdAt)} • '
              'usuário ${_record.userId}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const Divider(height: 1),
          if (_record.measurements.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('Sem medições. Use "Remedir".')),
            )
          else
            ..._record.measurements.map(
              (m) => ListTile(
                leading: Icon(m.isManual ? Icons.keyboard : Icons.bluetooth),
                title: Text(m.formattedValue),
                subtitle: Text(
                  '${m.annotation.label ?? 'Dimensão'} • '
                  '${m.isManual ? 'manual' : (m.deviceModel ?? 'trena')}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _editMeasurement(m),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _deleteMeasurement(m),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  // ----- Diálogos -----

  Future<bool> _confirm(String message) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<_EditResult?> _promptEdit(Measurement m) {
    final valueCtrl =
        TextEditingController(text: m.value.toStringAsFixed(3));
    final labelCtrl = TextEditingController(text: m.annotation.label ?? '');
    String unit = m.unit;
    return showDialog<_EditResult>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Editar medição'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(labelText: 'Dimensão'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: valueCtrl,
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
                    onChanged: (v) => setLocal(() => unit = v ?? unit),
                  ),
                ],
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
                final v =
                    double.tryParse(valueCtrl.text.replaceAll(',', '.'));
                if (v != null && v > 0) {
                  Navigator.pop(
                    ctx,
                    _EditResult(v, unit, labelCtrl.text.trim()),
                  );
                }
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditResult {
  final double value;
  final String unit;
  final String label;
  _EditResult(this.value, this.unit, this.label);
}
