import 'package:hive_ce/hive.dart';

import '../../core/constants/app_constants.dart';
import '../../core/services/deletion_journal_service.dart';
import '../models/report_template_model.dart';

class ReportTemplateRepository {
  late Box<ReportTemplateModel> _box;
  DeletionJournalService? _journal;

  Future<void> init() async {
    _box = await Hive.openBox<ReportTemplateModel>(AppConstants.reportTemplatesBox);
  }

  void attachJournal(DeletionJournalService journal) => _journal = journal;

  List<ReportTemplateModel> getAll() => _box.values.toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  List<ReportTemplateModel> getActive() => getAll().where((t) => !t.isArchived).toList();

  ReportTemplateModel? getById(String id) => _box.get(id);

  Future<void> add(ReportTemplateModel template) => _box.put(template.id, template);

  Future<void> update(ReportTemplateModel template) => _box.put(template.id, template);

  Future<void> delete(String id) async {
    final template = _box.get(id);
    if (template != null) {
      _journal?.record(AppConstants.reportTemplatesBox, id, template.toJson());
    }
    await _box.delete(id);
  }

  Future<void> deleteAll() async {
    for (final template in _box.values.toList()) {
      _journal?.record(AppConstants.reportTemplatesBox, template.id, template.toJson(), source: DeleteSource.bulkClear);
    }
    await _box.clear();
  }
}
