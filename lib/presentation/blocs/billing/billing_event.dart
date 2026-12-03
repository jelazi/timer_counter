import 'package:equatable/equatable.dart';

import '../../../data/models/report_template_model.dart';
import '../../../data/models/standalone_invoice_model.dart';

abstract class BillingEvent extends Equatable {
  const BillingEvent();

  @override
  List<Object?> get props => [];
}

class LoadBilling extends BillingEvent {
  const LoadBilling();
}

class BillingSyncedExternally extends BillingEvent {
  const BillingSyncedExternally();
}

/// Show only the invoices of one company; null shows all.
class FilterBillingByClient extends BillingEvent {
  final String? clientId;

  const FilterBillingByClient(this.clientId);

  @override
  List<Object?> get props => [clientId];
}

class SaveInvoiceDraft extends BillingEvent {
  final StandaloneInvoiceModel invoice;

  const SaveInvoiceDraft(this.invoice);

  @override
  List<Object?> get props => [invoice];
}

/// Issues a draft or records a new version of an issued invoice.
class IssueInvoice extends BillingEvent {
  final StandaloneInvoiceModel invoice;
  final String note;

  const IssueInvoice(this.invoice, {this.note = ''});

  @override
  List<Object?> get props => [invoice, note];
}

class CancelInvoice extends BillingEvent {
  final StandaloneInvoiceModel invoice;
  final String note;

  const CancelInvoice(this.invoice, {this.note = ''});

  @override
  List<Object?> get props => [invoice, note];
}

class DeleteInvoiceDraft extends BillingEvent {
  final StandaloneInvoiceModel invoice;

  const DeleteInvoiceDraft(this.invoice);

  @override
  List<Object?> get props => [invoice];
}

class SaveReportTemplate extends BillingEvent {
  final ReportTemplateModel template;

  const SaveReportTemplate(this.template);

  @override
  List<Object?> get props => [template];
}

/// Templates are archived, not deleted, so old invoices keep naming their attachments.
class ArchiveReportTemplate extends BillingEvent {
  final ReportTemplateModel template;
  final bool archived;

  const ArchiveReportTemplate(this.template, {this.archived = true});

  @override
  List<Object?> get props => [template, archived];
}
