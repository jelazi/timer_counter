import 'package:hive_ce/hive.dart';

import '../../core/constants/app_constants.dart';
import '../models/invoice_version_model.dart';

/// Archived invoice versions. Versions are never deleted through the app; [replaceAll] only mirrors the server.
class InvoiceVersionRepository {
  late Box<InvoiceVersionModel> _box;

  Future<void> init() async {
    _box = await Hive.openBox<InvoiceVersionModel>(AppConstants.invoiceVersionsBox);
  }

  List<InvoiceVersionModel> getAll() => _box.values.toList();

  InvoiceVersionModel? getById(String id) => _box.get(id);

  /// Versions of [invoiceId], oldest first.
  List<InvoiceVersionModel> getByInvoice(String invoiceId) => _box.values.where((v) => v.invoiceId == invoiceId).toList()..sort((a, b) => a.version.compareTo(b.version));

  InvoiceVersionModel? latestOf(String invoiceId) {
    final versions = getByInvoice(invoiceId);
    return versions.isEmpty ? null : versions.last;
  }

  Future<void> add(InvoiceVersionModel version) => _box.put(version.id, version);

  Future<void> update(InvoiceVersionModel version) => _box.put(version.id, version);

  /// Only for mirroring the server or switching accounts; the app itself never removes a version.
  Future<void> remove(String id) => _box.delete(id);

  Future<void> clear() => _box.clear();
}
