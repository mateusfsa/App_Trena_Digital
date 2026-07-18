import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/measurement_record.dart';
import '../providers/project_provider.dart';
import '../services/export_service.dart';
import 'capture/bluetooth_connect_sheet.dart';
import 'capture/camera_screen.dart';
import 'capture/annotate_screen.dart';
import 'capture/trena_diagnostic_screen.dart';
import 'record_detail_screen.dart';
import 'scale/object_type_sheet.dart';
import 'scale/scale_measure_screen.dart';

/// Tela do projeto. Ponto de entrada do caso de uso (passo 1).
class ProjectDetailScreen extends StatelessWidget {
  const ProjectDetailScreen({super.key});

  /// Conecta a trena e abre o modo diagnóstico (captura de frames brutos).
  Future<void> _openDiagnostic(BuildContext context) async {
    final connect = await showModalBottomSheet<ConnectResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const BluetoothConnectSheet(),
    );
    if (connect == null || connect.manual || !context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const TrenaDiagnosticScreen()),
    );
  }

  /// Deixa o usuário escolher o modo de medição.
  Future<void> _chooseMode(BuildContext context) async {
    final mode = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_size_select_large),
              title: const Text('Medição por escala (foto)'),
              subtitle: const Text('Largura/altura/área a partir da foto + D'),
              onTap: () => Navigator.pop(context, 'scale'),
            ),
            ListTile(
              leading: const Icon(Icons.straighten),
              title: const Text('Medição direta (trena)'),
              subtitle: const Text('Cada dimensão lida diretamente da trena'),
              onTap: () => Navigator.pop(context, 'direct'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted || mode == null) return;
    if (mode == 'scale') {
      await _startScaleCapture(context);
    } else {
      await _startCapture(context);
    }
  }

  /// Fluxo por escala: tipo -> conectar trena -> foto -> calibrar/medir.
  Future<void> _startScaleCapture(BuildContext context) async {
    final provider = context.read<ProjectProvider>();

    final type = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => const ObjectTypeSheet(),
    );
    if (type == null || !context.mounted) return;

    final connect = await showModalBottomSheet<ConnectResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const BluetoothConnectSheet(),
    );
    if (connect == null || !context.mounted) return;

    final photoPath = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const CameraScreen()),
    );
    if (photoPath == null || !context.mounted) return;

    final record = await Navigator.of(context).push<MeasurementRecord>(
      MaterialPageRoute(
        builder: (_) => ScaleMeasureScreen(
          photoPath: photoPath,
          objectType: type,
          manualMode: connect.manual,
        ),
      ),
    );
    if (record != null) await provider.addRecord(record);
  }

  /// Orquestra o fluxo principal: conectar trena -> foto -> anotar/medir.
  Future<void> _startCapture(BuildContext context) async {
    final provider = context.read<ProjectProvider>();

    // Passo 2 — Conectar Trena (ou optar por inserção manual).
    final connectResult = await showModalBottomSheet<ConnectResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const BluetoothConnectSheet(),
    );
    if (connectResult == null || !context.mounted) return; // cancelado

    // Passo 3 — Capturar Foto.
    final photoPath = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const CameraScreen()),
    );
    if (photoPath == null || !context.mounted) return;

    // Passos 4..7 — Anotar, medir, associar e salvar.
    final record = await Navigator.of(context).push<MeasurementRecord>(
      MaterialPageRoute(
        builder: (_) => AnnotateScreen(
          photoPath: photoPath,
          manualMode: connectResult.manual,
        ),
      ),
    );

    if (record != null) {
      await provider.addRecord(record);
    }
  }

  @override
  Widget build(BuildContext context) {
    final df = DateFormat('dd/MM/yyyy HH:mm');
    return Consumer<ProjectProvider>(
      builder: (context, provider, _) {
        final project = provider.project;
        return Scaffold(
          appBar: AppBar(
            title: Text(project?.name ?? 'Projeto'),
            actions: [
              IconButton(
                icon: const Icon(Icons.bluetooth_searching),
                tooltip: 'Diagnóstico da trena',
                onPressed: () => _openDiagnostic(context),
              ),
              if (provider.records.isNotEmpty)
                PopupMenuButton<String>(
                  icon: const Icon(Icons.ios_share),
                  tooltip: 'Exportar',
                  onSelected: (v) async {
                    final svc = ExportService.instance;
                    if (project == null) return;
                    if (v == 'pdf') {
                      await svc.sharePdf(project, provider.records);
                    } else {
                      await svc.shareCsv(project, provider.records);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                        value: 'pdf', child: Text('Exportar tudo (PDF)')),
                    PopupMenuItem(
                        value: 'csv', child: Text('Exportar tudo (planilha)')),
                  ],
                ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _chooseMode(context),
            icon: const Icon(Icons.add_a_photo_outlined),
            label: const Text('Adicionar Medição com Foto'),
          ),
          body: provider.loading
              ? const Center(child: CircularProgressIndicator())
              : provider.records.isEmpty
                  ? const Center(
                      child: Text('Nenhuma medição registrada ainda.'),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 88),
                      itemCount: provider.records.length,
                      itemBuilder: (_, i) {
                        final record = provider.records[i];
                        return _RecordTile(
                          record: record,
                          df: df,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  RecordDetailScreen(record: record),
                            ),
                          ),
                        );
                      },
                    ),
        );
      },
    );
  }
}

class _RecordTile extends StatelessWidget {
  final MeasurementRecord record;
  final DateFormat df;
  final VoidCallback onTap;
  const _RecordTile({
    required this.record,
    required this.df,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final file = File(record.photoPath);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (file.existsSync())
            AspectRatio(
              aspectRatio: 4 / 3,
              child: Image.file(file, fit: BoxFit.cover),
            ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(df.format(record.createdAt),
                    style: Theme.of(context).textTheme.labelMedium),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: record.measurements.map((m) {
                    return Chip(
                      avatar: Icon(
                        m.isManual ? Icons.keyboard : Icons.bluetooth,
                        size: 16,
                      ),
                      label: Text(
                        '${m.annotation.label ?? 'Dim'}: ${m.formattedValue}',
                      ),
                    );
                  }).toList(),
                ),
                if (record.measurements.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Trena: ${record.measurements.first.deviceModel ?? '—'}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
        ],
        ),
      ),
    );
  }
}
