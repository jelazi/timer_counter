import '../../data/models/client_model.dart';
import '../../data/models/report_template_model.dart';
import '../../data/models/standalone_invoice_model.dart';

/// What the invoice wizard starts with for one company.
class InvoiceDraftDefaults {
  final DateTime periodStart;
  final DateTime periodEnd;
  final List<String> projectIds;
  final List<String> attachmentTemplateIds;

  /// The company's latest invoice, the source of texts, bank details, due days and line mode; null for a first one.
  final StandaloneInvoiceModel? previous;

  const InvoiceDraftDefaults({required this.periodStart, required this.periodEnd, required this.projectIds, required this.attachmentTemplateIds, this.previous});

  /// Days between issue and due date of the previous invoice, 14 without one.
  int get dueDays => previous == null ? 14 : previous!.dueDate.difference(previous!.issueDate).inDays;
}

/// Defaults for invoicing [client]: the previous calendar month, the projects and attachments of the company's latest
/// invoice (the company's own default attachments win when it has any).
InvoiceDraftDefaults invoiceDefaultsFor(ClientModel client, Iterable<StandaloneInvoiceModel> invoices, DateTime today) {
  final ofClient = invoices.where((i) => i.clientId == client.id && !i.isCancelled).toList()
    ..sort((a, b) {
      final byIssue = b.issueDate.compareTo(a.issueDate);
      return byIssue != 0 ? byIssue : b.updatedAt.compareTo(a.updatedAt);
    });
  final previous = ofClient.firstOrNull;
  final start = DateTime(today.year, today.month - 1, 1);
  return InvoiceDraftDefaults(
    periodStart: start,
    periodEnd: DateTime(start.year, start.month + 1, 0, 23, 59, 59),
    projectIds: previous?.sourceProjectIds ?? const [],
    attachmentTemplateIds: client.defaultTemplateIds.isNotEmpty ? client.defaultTemplateIds : previous?.attachmentTemplateIds ?? const [],
    previous: previous,
  );
}

/// Ids of the seeded templates are fixed so two devices seeding at the same time create the same records.
const dailyTemplateId = 'tpl-daily-detail';
const overheadTemplateId = 'tpl-overhead';

/// Today's two monthly reports as templates, with the file name patterns the user already has.
List<ReportTemplateModel> seedTemplates({required String reportPattern, required String overheadPattern, required DateTime now}) => [
  ReportTemplateModel(id: dailyTemplateId, name: 'Výkaz po dnech', typeName: ReportType.dailyDetail.name, filenamePattern: reportPattern, createdAt: now),
  ReportTemplateModel(
    id: overheadTemplateId,
    name: 'Výkaz – režijní',
    typeName: ReportType.mergedTasks.name,
    filenamePattern: overheadPattern,
    mergeRules: const {'Angličtina': 'Režijní čas'},
    createdAt: now,
  ),
];

/// Companies that were invoiced before and have no default attachments get the seeded templates.
List<ClientModel> clientsWithSeededDefaults(Iterable<ClientModel> clients, Iterable<StandaloneInvoiceModel> invoices) {
  final invoiced = {for (final i in invoices) i.clientId};
  return [
    for (final c in clients)
      if (c.defaultTemplateIds.isEmpty && invoiced.contains(c.id)) c.copyWith(defaultTemplateIds: const [dailyTemplateId, overheadTemplateId]),
  ];
}
