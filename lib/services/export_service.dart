import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../models/measurement_record.dart';
import '../models/project.dart';

/// Exporta medições para PDF (laudo com fotos anotadas) e CSV (planilha).
class ExportService {
  ExportService._();
  static final ExportService instance = ExportService._();

  static final _dateFmt = DateFormat('dd/MM/yyyy HH:mm');
  static final _fileFmt = DateFormat('yyyyMMdd_HHmm');

  // ----------------------- PDF -----------------------

  /// Gera o PDF do projeto e abre o diálogo nativo de compartilhar/imprimir.
  Future<void> sharePdf(Project project, List<MeasurementRecord> records) async {
    final bytes = await buildPdf(project, records);
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'medicoes_${_slug(project.name)}_${_fileFmt.format(DateTime.now())}.pdf',
    );
  }

  /// Constrói o documento PDF e retorna os bytes (testável/reutilizável).
  Future<Uint8List> buildPdf(
    Project project,
    List<MeasurementRecord> records,
  ) async {
    final doc = pw.Document();

    // Pré-carrega imagens e dimensões (decodificação é síncrona no isolate).
    final blocks = <pw.Widget>[];
    for (final r in records) {
      blocks.add(await _recordBlock(r));
      blocks.add(pw.SizedBox(height: 16));
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          pw.Header(
            level: 0,
            child: pw.Text(
              'Relatório de Medições — ${project.name}',
              style: pw.TextStyle(
                  fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.Text(
            'Gerado em ${_dateFmt.format(DateTime.now())} • '
            '${records.length} registro(s)',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 12),
          if (records.isEmpty)
            pw.Text('Nenhuma medição registrada.')
          else
            ...blocks,
        ],
      ),
    );

    return doc.save();
  }

  Future<pw.Widget> _recordBlock(MeasurementRecord record) async {
    final file = File(record.photoPath);
    pw.Widget photo;
    if (file.existsSync()) {
      final bytes = await file.readAsBytes();
      final decoded = img.decodeImage(bytes);
      final aspect =
          (decoded != null && decoded.height != 0)
              ? decoded.width / decoded.height
              : 4 / 3;

      double w = 480;
      double h = w / aspect;
      if (h > 340) {
        h = 340;
        w = h * aspect;
      }

      photo = pw.SizedBox(
        width: w,
        height: h,
        child: pw.Stack(
          children: [
            pw.Image(pw.MemoryImage(bytes), width: w, height: h,
                fit: pw.BoxFit.fill),
            pw.CustomPaint(
              size: PdfPoint(w, h),
              painter: (canvas, size) {
                canvas
                  ..setStrokeColor(PdfColors.orange)
                  ..setLineWidth(2);
                for (final m in record.measurements) {
                  final a = m.annotation;
                  final x1 = a.start.dx * size.x;
                  final y1 = size.y * (1 - a.start.dy);
                  final x2 = a.end.dx * size.x;
                  final y2 = size.y * (1 - a.end.dy);
                  canvas
                    ..drawLine(x1, y1, x2, y2)
                    ..strokePath();
                }
              },
            ),
          ],
        ),
      );
    } else {
      photo = pw.Container(
        width: 480,
        height: 60,
        alignment: pw.Alignment.center,
        decoration: pw.BoxDecoration(border: pw.Border.all()),
        child: pw.Text('Foto indisponível'),
      );
    }

    final rows = record.measurements.map((m) {
      return [
        m.annotation.label ?? '—',
        m.formattedValue,
        m.isManual ? 'Manual' : 'Bluetooth',
        m.deviceModel ?? '—',
      ];
    }).toList();

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          _dateFmt.format(record.createdAt),
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 4),
        photo,
        pw.SizedBox(height: 6),
        pw.TableHelper.fromTextArray(
          headers: const ['Dimensão', 'Valor', 'Origem', 'Trena'],
          data: rows,
          headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold, fontSize: 10),
          cellStyle: const pw.TextStyle(fontSize: 10),
          cellAlignment: pw.Alignment.centerLeft,
          border: pw.TableBorder.all(color: PdfColors.grey400),
        ),
      ],
    );
  }

  // ----------------------- CSV -----------------------

  /// Gera o CSV e abre o diálogo de compartilhar. Delimitador ';' e decimal
  /// com vírgula (compatível com Excel pt-BR); inclui BOM UTF-8 para acentos.
  Future<void> shareCsv(Project project, List<MeasurementRecord> records) async {
    final csv = buildCsv(project, records);
    final dir = await getTemporaryDirectory();
    final path = p.join(dir.path,
        'medicoes_${_slug(project.name)}_${_fileFmt.format(DateTime.now())}.csv');
    final file = File(path);
    const bom = '﻿';
    await file.writeAsString('$bom$csv'); // BOM para acentos no Excel
    await Share.shareXFiles([XFile(path)],
        text: 'Medições — ${project.name}');
  }

  /// Monta o conteúdo CSV (uma linha por medição). Público para teste.
  String buildCsv(Project project, List<MeasurementRecord> records) {
    final sb = StringBuffer();
    sb.writeln('Projeto;Data/Hora;Dimensão;Valor;Unidade;Origem;Trena;Usuário');
    for (final r in records) {
      for (final m in r.measurements) {
        sb.writeln([
          _csv(project.name),
          _dateFmt.format(r.createdAt),
          _csv(m.annotation.label ?? ''),
          m.value.toStringAsFixed(3).replaceAll('.', ','),
          m.unit,
          m.isManual ? 'Manual' : 'Bluetooth',
          _csv(m.deviceModel ?? ''),
          _csv(r.userId),
        ].join(';'));
      }
    }
    return sb.toString();
  }

  // ----------------------- helpers -----------------------

  String _csv(String value) =>
      value.replaceAll(';', ',').replaceAll('\n', ' ').replaceAll('\r', ' ');

  String _slug(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
}
