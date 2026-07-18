import 'package:flutter/foundation.dart';

import '../models/measurement_record.dart';
import '../models/project.dart';
import '../services/database_service.dart';

/// Mantém o projeto aberto e seus registros de medição.
class ProjectProvider extends ChangeNotifier {
  final DatabaseService _db = DatabaseService.instance;

  Project? _project;
  Project? get project => _project;

  List<MeasurementRecord> _records = [];
  List<MeasurementRecord> get records => List.unmodifiable(_records);

  bool _loading = false;
  bool get loading => _loading;

  Future<void> openProject(Project project) async {
    _project = project;
    _loading = true;
    notifyListeners();
    _records = await _db.getRecords(project.id);
    _loading = false;
    notifyListeners();
  }

  Future<void> addRecord(MeasurementRecord record) async {
    await _db.saveRecord(record);
    _records = [record, ..._records];
    notifyListeners();
  }

  Future<void> updateRecord(MeasurementRecord record) async {
    await _db.saveRecord(record); // INSERT OR REPLACE → atualiza
    _records = _records.map((r) => r.id == record.id ? record : r).toList();
    notifyListeners();
  }

  Future<void> removeRecord(String id) async {
    await _db.deleteRecord(id);
    _records = _records.where((r) => r.id != id).toList();
    notifyListeners();
  }
}
