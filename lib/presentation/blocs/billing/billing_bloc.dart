import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/services/invoice_archive_service.dart';
import '../../../core/services/pocketbase_sync_service.dart';
import '../../../data/models/standalone_invoice_model.dart';
import '../../../data/repositories/invoice_version_repository.dart';
import '../../../data/repositories/report_template_repository.dart';
import '../../../data/repositories/standalone_invoice_repository.dart';
import 'billing_event.dart';
import 'billing_state.dart';

class BillingBloc extends Bloc<BillingEvent, BillingState> {
  final InvoiceArchiveService _archive;
  final StandaloneInvoiceRepository _invoices;
  final InvoiceVersionRepository _versions;
  final ReportTemplateRepository _templates;
  final PocketBaseSyncService? _syncService;
  StreamSubscription<SyncCollection>? _syncSubscription;

  BillingBloc({
    required InvoiceArchiveService archive,
    required StandaloneInvoiceRepository invoices,
    required InvoiceVersionRepository versions,
    required ReportTemplateRepository templates,
    PocketBaseSyncService? syncService,
  }) : _archive = archive,
       _invoices = invoices,
       _versions = versions,
       _templates = templates,
       _syncService = syncService,
       super(const BillingInitial()) {
    on<LoadBilling>(_onLoad);
    on<BillingSyncedExternally>(_onLoad);
    on<FilterBillingByClient>(_onFilter);
    on<SaveInvoiceDraft>(_onSaveDraft);
    on<IssueInvoice>(_onIssue);
    on<CancelInvoice>(_onCancel);
    on<DeleteInvoiceDraft>(_onDeleteDraft);
    on<SaveReportTemplate>(_onSaveTemplate);
    on<ArchiveReportTemplate>(_onArchiveTemplate);

    _syncSubscription = _syncService?.onCollectionChanged.listen((collection) {
      if (collection == SyncCollection.invoices || collection == SyncCollection.invoiceVersions || collection == SyncCollection.reportTemplates) {
        add(const BillingSyncedExternally());
      }
    });
  }

  @override
  Future<void> close() {
    _syncSubscription?.cancel();
    return super.close();
  }

  BillingLoaded _fresh({String? filterClientId, bool keepFilter = true}) {
    final current = state;
    final invoices = _invoices.getAll()
      ..sort((a, b) {
        if (a.isDraft != b.isDraft) return a.isDraft ? -1 : 1;
        final byIssue = b.issueDate.compareTo(a.issueDate);
        return byIssue != 0 ? byIssue : b.invoiceNumber.compareTo(a.invoiceNumber);
      });
    return BillingLoaded(
      invoices: invoices,
      versions: _versions.getAll(),
      templates: _templates.getAll(),
      filterClientId: keepFilter && current is BillingLoaded ? current.filterClientId : filterClientId,
    );
  }

  void _onLoad(BillingEvent event, Emitter<BillingState> emit) => emit(_fresh());

  void _onFilter(FilterBillingByClient event, Emitter<BillingState> emit) => emit(_fresh(filterClientId: event.clientId, keepFilter: false));

  Future<void> _run(Emitter<BillingState> emit, Future<StandaloneInvoiceModel?> Function() action) async {
    final current = state is BillingLoaded ? state as BillingLoaded : _fresh();
    emit(current.copyWith(busy: true, error: () => null, lastSaved: () => null));
    try {
      final saved = await action();
      emit(_fresh().copyWith(lastSaved: () => saved));
    } catch (e) {
      emit(_fresh().copyWith(error: () => e.toString()));
    }
  }

  Future<void> _onSaveDraft(SaveInvoiceDraft event, Emitter<BillingState> emit) => _run(emit, () => _archive.saveDraft(event.invoice));

  Future<void> _onIssue(IssueInvoice event, Emitter<BillingState> emit) => _run(emit, () => _archive.issue(event.invoice, note: event.note));

  Future<void> _onCancel(CancelInvoice event, Emitter<BillingState> emit) => _run(emit, () => _archive.cancel(event.invoice, note: event.note));

  Future<void> _onDeleteDraft(DeleteInvoiceDraft event, Emitter<BillingState> emit) => _run(emit, () async {
    await _archive.deleteDraft(event.invoice);
    return null;
  });

  Future<void> _onSaveTemplate(SaveReportTemplate event, Emitter<BillingState> emit) async {
    await _templates.add(event.template);
    emit(_fresh());
    await _syncService?.pushReportTemplate(event.template);
  }

  Future<void> _onArchiveTemplate(ArchiveReportTemplate event, Emitter<BillingState> emit) async {
    final updated = event.template.copyWith(isArchived: event.archived);
    await _templates.update(updated);
    emit(_fresh());
    await _syncService?.pushReportTemplate(updated);
  }
}
