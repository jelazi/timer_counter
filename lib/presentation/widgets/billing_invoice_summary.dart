import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/utils/company_directory.dart';
import '../../data/models/report_template_model.dart';
import '../../data/models/standalone_invoice_model.dart';
import '../../data/repositories/project_repository.dart';
import 'company_marks.dart';

String billingText(String key) => tr('billing.$key');

String billingInvoiceTitle(StandaloneInvoiceModel invoice) => invoice.isDraft ? billingText('draft') : invoice.invoiceNumberFormatted;

String billingCompanyName(StandaloneInvoiceModel invoice, CompanyDirectory companies) {
  final name = invoice.customerJson['name'] as String?;
  if (name != null && name.isNotEmpty) return name;
  return companies.clientById(invoice.clientId ?? '')?.name ?? billingText('no_company');
}

String billingAmount(BuildContext context, double amount) => NumberFormat.currency(locale: context.locale.languageCode, name: 'CZK', symbol: 'Kč').format(amount);

String billingPeriod(BuildContext context, DateTime start, DateTime end) {
  final locale = context.locale.languageCode;
  final lastDay = DateTime(start.year, start.month + 1, 0).day;
  if (start.day == 1 && start.year == end.year && start.month == end.month && end.day == lastDay) {
    return DateFormat('LLLL yyyy', locale).format(start);
  }
  final format = DateFormat.yMd(locale);
  return '${format.format(start)} – ${format.format(end)}';
}

String billingInvoicePeriod(BuildContext context, StandaloneInvoiceModel invoice) {
  final start = invoice.periodStart;
  final end = invoice.periodEnd;
  if (start != null && end != null) return billingPeriod(context, start, end);
  if (invoice.isTimeBased) return DateFormat('LLLL yyyy', context.locale.languageCode).format(invoice.taxDate);
  return billingText('no_period');
}

String? billingAttachmentProblem(StandaloneInvoiceModel invoice, List<ReportTemplateModel> templates) {
  final selected = templates.where((template) => invoice.attachmentTemplateIds.contains(template.id));
  if (selected.isNotEmpty && invoice.sourceProjectIds.isEmpty) return billingText('attachments_need_projects');
  final start = invoice.periodStart ?? invoice.taxDate;
  final end = invoice.periodEnd ?? start;
  final spansMonths = start.year != end.year || start.month != end.month;
  if (spansMonths && selected.any((template) => template.type == ReportType.dailyDetail || template.type == ReportType.mergedTasks)) {
    return billingText('daily_attachment_month');
  }
  return null;
}

class BillingStatusBadge extends StatelessWidget {
  final StandaloneInvoiceModel invoice;

  const BillingStatusBadge({super.key, required this.invoice});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (label, background, foreground) = switch (invoice.status) {
      InvoiceStatus.draft => (billingText('draft'), colors.secondaryContainer, colors.onSecondaryContainer),
      InvoiceStatus.issued => (
        invoice.currentVersion == 0 ? billingText('issued') : tr('billing.issued_version', namedArgs: {'version': '${invoice.currentVersion}'}),
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
      InvoiceStatus.cancelled => (billingText('cancelled'), colors.errorContainer, colors.onErrorContainer),
    };
    return DecoratedBox(
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: foreground)),
      ),
    );
  }
}

class BillingLineTile extends StatelessWidget {
  final InvoiceLineItem line;
  final Widget? actions;

  const BillingLineTile({super.key, required this.line, this.actions});

  @override
  Widget build(BuildContext context) {
    final number = NumberFormat.decimalPattern(context.locale.languageCode);
    final quantity = '${number.format(line.quantity)} ${line.unit} × ${billingAmount(context, line.unitPrice)}';
    final discount = line.discountPercent == 0 ? '' : ' · ${billingText('discount')} ${number.format(line.discountPercent)} %';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(line.description),
      subtitle: Text('$quantity$discount'),
      trailing: actions ?? Text(billingAmount(context, line.total)),
    );
  }
}

class BillingInvoiceSummary extends StatelessWidget {
  final StandaloneInvoiceModel invoice;
  final CompanyDirectory companies;
  final ProjectRepository projects;
  final List<ReportTemplateModel> templates;

  const BillingInvoiceSummary({super.key, required this.invoice, required this.companies, required this.projects, required this.templates});

  @override
  Widget build(BuildContext context) {
    final date = DateFormat.yMd(context.locale.languageCode);
    final titleStyle = Theme.of(context).textTheme.titleMedium;
    final templateNames = {for (final template in templates) template.id: template.name};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CompanyBar(color: companies.colorOfClient(invoice.clientId), height: 24),
            const SizedBox(width: 8),
            Expanded(child: Text(billingCompanyName(invoice, companies), style: titleStyle)),
          ],
        ),
        const SizedBox(height: 8),
        Text(billingInvoicePeriod(context, invoice)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 24,
          runSpacing: 4,
          children: [
            Text('${billingText('issue_date')} · ${date.format(invoice.issueDate)}'),
            Text('${billingText('due_date')} · ${date.format(invoice.dueDate)}'),
            Text('${billingText('tax_date')} · ${date.format(invoice.taxDate)}'),
          ],
        ),
        if (invoice.sourceProjectIds.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(billingText('projects'), style: titleStyle),
          const SizedBox(height: 4),
          for (final id in invoice.sourceProjectIds)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: switch (projects.getById(id)) {
                final project? => ProjectWithCompanyLabel(project: project, companies: companies),
                null => Text(tr('billing.unknown_project', namedArgs: {'id': id})),
              },
            ),
        ],
        if (invoice.attachmentTemplateIds.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(billingText('attachments'), style: titleStyle),
          for (final id in invoice.attachmentTemplateIds) Text(templateNames[id] ?? tr('billing.unknown_template', namedArgs: {'id': id})),
        ],
        const SizedBox(height: 16),
        Text(billingText('items'), style: titleStyle),
        if (invoice.lineItems.isEmpty) Text(billingText('no_items')),
        for (final line in invoice.lineItems) BillingLineTile(line: line),
        const Divider(),
        Text('${billingText('total')} · ${billingAmount(context, invoice.totalAmount)}', style: titleStyle),
        if (invoice.notes.isNotEmpty) ...[const SizedBox(height: 16), Text(billingText('notes'), style: titleStyle), Text(invoice.notes)],
      ],
    );
  }
}
