import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../data/models/invoice_version_model.dart';
import '../../data/models/report_template_model.dart';
import '../../data/models/standalone_invoice_model.dart';
import '../../data/repositories/client_repository.dart';
import '../../data/repositories/invoice_version_repository.dart';
import '../../data/repositories/report_template_repository.dart';
import '../../data/repositories/standalone_invoice_repository.dart';
import 'pocketbase_sync_service.dart';
import 'report_generator.dart';

/// `<Documents>/Timer Counter/Faktury`, where invoice versions are archived unless the user picked another folder.
Future<String> defaultInvoiceArchiveRoot() async {
  final docs = await getApplicationDocumentsDirectory();
  return [docs.path, 'Timer Counter', 'Faktury'].join(Platform.pathSeparator);
}

/// Drafts, issuing, versions and cancellation of invoices, with the rendered files archived per version.
class InvoiceArchiveService {
  final StandaloneInvoiceRepository invoices;
  final InvoiceVersionRepository versions;
  final ReportTemplateRepository templates;
  final ClientRepository clients;
  final ReportGenerator generator;
  final Future<Uint8List> Function(StandaloneInvoiceModel invoice) renderInvoicePdf;

  /// Pattern of the invoice PDF's file name (`{month}`, `{year}`, `{firma}`), without extension.
  final String Function() invoiceFilenamePattern;

  /// Folder under which `<company>/<year>/<number>/v<N>/` is created.
  final Future<String> Function() archiveRoot;
  final PocketBaseSyncService? Function() sync;
  final DateTime Function() now;

  InvoiceArchiveService({
    required this.invoices,
    required this.versions,
    required this.templates,
    required this.clients,
    required this.generator,
    required this.renderInvoicePdf,
    required this.invoiceFilenamePattern,
    required this.archiveRoot,
    required this.sync,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;

  /// Stores [invoice] as a draft: no number, no version, freely editable.
  Future<StandaloneInvoiceModel> saveDraft(StandaloneInvoiceModel invoice) async {
    final stored = invoices.getById(invoice.id);
    if (stored != null && !stored.isDraft) throw StateError('An issued invoice cannot go back to a draft');
    final draft = invoice.copyWith(status: InvoiceStatus.draft, invoiceNumber: 0, updatedAt: now());
    await invoices.add(draft);
    await sync()?.pushInvoice(draft);
    return draft;
  }

  /// Deletes a draft. Issued and cancelled invoices are never deleted.
  Future<void> deleteDraft(StandaloneInvoiceModel invoice) async {
    final stored = invoices.getById(invoice.id);
    if (stored != null && !stored.isDraft) throw StateError('Only drafts can be deleted');
    await invoices.delete(invoice.id);
    await sync()?.deleteInvoice(invoice.id);
  }

  /// Issues a draft (assigning the next number) or records a new version of an issued invoice.
  ///
  /// The number and the customer of an issued invoice never change here, whatever [invoice] carries.
  Future<StandaloneInvoiceModel> issue(StandaloneInvoiceModel invoice, {String note = ''}) async {
    final stored = invoices.getById(invoice.id);
    if (stored != null && stored.isCancelled) throw StateError('A cancelled invoice cannot be changed');
    final wasIssued = stored != null && !stored.isDraft;
    final number = wasIssued ? stored.invoiceNumber : invoices.nextIssueNumber();
    final saved = invoice.copyWith(
      status: InvoiceStatus.issued,
      invoiceNumber: number,
      clientId: wasIssued ? stored.clientId : invoice.clientId,
      customerJson: wasIssued ? stored.customerJson : invoice.customerJson,
      currentVersion: (stored?.currentVersion ?? 0) + 1,
      updatedAt: now(),
    );
    if (!wasIssued) await invoices.setInvoiceNumberCounter(number);
    await _archive(saved, note: note);
    await invoices.add(saved);
    await sync()?.pushInvoice(saved);
    return saved;
  }

  /// Cancels (storno) an issued invoice: it keeps its number and versions, and a final version records the cancel.
  Future<StandaloneInvoiceModel> cancel(StandaloneInvoiceModel invoice, {String note = ''}) async {
    final stored = invoices.getById(invoice.id) ?? invoice;
    if (stored.isDraft) throw StateError('A draft is deleted, not cancelled');
    if (stored.isCancelled) return stored;
    final cancelled = stored.copyWith(status: InvoiceStatus.cancelled, currentVersion: stored.currentVersion + 1, updatedAt: now());
    await _archive(cancelled, note: note, renderFiles: false);
    await invoices.add(cancelled);
    await sync()?.pushInvoice(cancelled);
    return cancelled;
  }

  /// The invoice PDF followed by every attachment template that still exists.
  Future<List<GeneratedFile>> renderFiles(StandaloneInvoiceModel invoice) async {
    final scope = scopeOf(invoice);
    final invoiceName = ReportGenerator.fileNameFor(
      ReportTemplateModel(id: '', name: '', typeName: ReportType.dailyDetail.name, filenamePattern: invoiceFilenamePattern(), createdAt: invoice.createdAt),
      scope,
    );
    final files = [GeneratedFile(invoiceName, await renderInvoicePdf(invoice))];
    for (final id in invoice.attachmentTemplateIds) {
      final template = templates.getById(id);
      if (template == null) continue;
      final file = await generator.render(template, scope);
      if (files.any((f) => f.fileName == file.fileName)) continue;
      files.add(file);
    }
    return files;
  }

  /// The period and projects an invoice covers; without a period, the month of its tax date.
  ReportScope scopeOf(StandaloneInvoiceModel invoice) {
    final start = invoice.periodStart ?? DateTime(invoice.taxDate.year, invoice.taxDate.month, 1);
    final end = invoice.periodEnd ?? DateTime(start.year, start.month + 1, 0, 23, 59, 59);
    final company = invoice.clientId == null ? null : clients.getById(invoice.clientId!);
    return ReportScope(start: start, end: end, projectIds: invoice.sourceProjectIds, companyName: company?.name ?? (invoice.customerJson['name'] as String? ?? ''));
  }

  /// Folder of one version: `<root>/<company>/<year>/<number>/v<N>`.
  Future<String> versionDir(StandaloneInvoiceModel invoice, int version) async {
    final companyName = scopeOf(invoice).companyName;
    final company = ReportGenerator.safeFileName(companyName.isEmpty ? 'bez-firmy' : companyName);
    return [await archiveRoot(), company, '${invoice.issueDate.year}', invoice.invoiceNumberFormatted, 'v$version'].join(Platform.pathSeparator);
  }

  Future<void> _archive(StandaloneInvoiceModel invoice, {required String note, bool renderFiles = true}) async {
    final dir = await versionDir(invoice, invoice.currentVersion);
    final files = renderFiles ? await this.renderFiles(invoice) : const <GeneratedFile>[];
    await Directory(dir).create(recursive: true);
    for (final file in files) {
      await File('$dir${Platform.pathSeparator}${file.fileName}').writeAsBytes(file.bytes);
    }
    final version = InvoiceVersionModel(
      id: const Uuid().v4(),
      invoiceId: invoice.id,
      version: invoice.currentVersion,
      createdAt: now(),
      note: note,
      invoiceJson: invoice.toJson(),
      fileNames: [for (final f in files) f.fileName],
      localDir: dir,
    );
    await versions.add(version);
    await sync()?.pushInvoiceVersion(version);
  }
}
