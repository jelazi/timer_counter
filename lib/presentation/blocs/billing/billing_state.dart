import 'package:equatable/equatable.dart';

import '../../../data/models/invoice_version_model.dart';
import '../../../data/models/report_template_model.dart';
import '../../../data/models/standalone_invoice_model.dart';

abstract class BillingState extends Equatable {
  const BillingState();

  @override
  List<Object?> get props => [];
}

class BillingInitial extends BillingState {
  const BillingInitial();
}

class BillingLoaded extends BillingState {
  /// All invoices, newest first (drafts on top).
  final List<StandaloneInvoiceModel> invoices;
  final List<InvoiceVersionModel> versions;
  final List<ReportTemplateModel> templates;
  final String? filterClientId;

  /// True while an invoice is being rendered and archived.
  final bool busy;

  /// The invoice the last save/issue/cancel produced, for the UI to navigate to.
  final StandaloneInvoiceModel? lastSaved;

  /// Set when the last action failed.
  final String? error;

  const BillingLoaded({required this.invoices, required this.versions, required this.templates, this.filterClientId, this.busy = false, this.lastSaved, this.error});

  List<StandaloneInvoiceModel> get visibleInvoices => filterClientId == null ? invoices : invoices.where((i) => i.clientId == filterClientId).toList();

  /// Versions of [invoiceId], oldest first.
  List<InvoiceVersionModel> versionsOf(String invoiceId) => versions.where((v) => v.invoiceId == invoiceId).toList()..sort((a, b) => a.version.compareTo(b.version));

  List<ReportTemplateModel> get activeTemplates => templates.where((t) => !t.isArchived).toList();

  BillingLoaded copyWith({
    List<StandaloneInvoiceModel>? invoices,
    List<InvoiceVersionModel>? versions,
    List<ReportTemplateModel>? templates,
    String? Function()? filterClientId,
    bool? busy,
    StandaloneInvoiceModel? Function()? lastSaved,
    String? Function()? error,
  }) => BillingLoaded(
    invoices: invoices ?? this.invoices,
    versions: versions ?? this.versions,
    templates: templates ?? this.templates,
    filterClientId: filterClientId != null ? filterClientId() : this.filterClientId,
    busy: busy ?? this.busy,
    lastSaved: lastSaved != null ? lastSaved() : this.lastSaved,
    error: error != null ? error() : this.error,
  );

  @override
  List<Object?> get props => [invoices, versions, templates, filterClientId, busy, lastSaved, error];
}
