import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/utils/platform_utils.dart';
import '../../data/models/invoice_version_model.dart';
import '../../data/models/report_template_model.dart';
import '../../data/models/standalone_invoice_model.dart';
import '../../data/repositories/project_repository.dart';
import '../blocs/billing/billing_bloc.dart';
import '../blocs/billing/billing_event.dart';
import '../blocs/billing/billing_state.dart';
import '../widgets/billing_files.dart';
import '../widgets/billing_invoice_summary.dart';
import '../widgets/company_marks.dart';
import 'invoice_wizard_screen.dart';

class InvoiceDetailScreen extends StatefulWidget {
  final StandaloneInvoiceModel invoice;

  const InvoiceDetailScreen({super.key, required this.invoice});

  @override
  State<InvoiceDetailScreen> createState() => _InvoiceDetailScreenState();
}

class _InvoiceDetailScreenState extends State<InvoiceDetailScreen> {
  BillingEvent? _pending;

  void _edit(StandaloneInvoiceModel invoice) {
    Navigator.of(context).push<StandaloneInvoiceModel>(MaterialPageRoute(builder: (_) => InvoiceWizardScreen(existingInvoice: invoice)));
  }

  void _submit(BillingEvent event) {
    final bloc = context.read<BillingBloc>();
    final state = bloc.state;
    if (!PlatformUtils.isDesktop || _pending != null || state is! BillingLoaded || state.busy) return;
    setState(() => _pending = event);
    bloc.add(event);
  }

  void _onBillingState(BuildContext context, BillingState state) {
    if (_pending == null || state is! BillingLoaded || state.busy) return;
    if (state.error case final error?) {
      setState(() => _pending = null);
      showBillingError(context, error);
    } else if (_pending is DeleteInvoiceDraft && !state.invoices.any((invoice) => invoice.id == widget.invoice.id)) {
      setState(() => _pending = null);
      Navigator.of(context).pop();
    } else if (state.lastSaved?.id == widget.invoice.id) {
      setState(() => _pending = null);
    }
  }

  Future<void> _delete(StandaloneInvoiceModel invoice) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(billingText('delete_draft')),
        content: Text(billingText('confirm_delete')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('common.cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('common.delete'))),
        ],
      ),
    );
    if (mounted && confirmed == true) _submit(DeleteInvoiceDraft(invoice));
  }

  Future<void> _cancel(StandaloneInvoiceModel invoice) async {
    final note = await showDialog<String>(context: context, builder: (_) => const _CancelInvoiceDialog());
    if (mounted && note != null) _submit(CancelInvoice(invoice, note: note));
  }

  Future<void> _archiveLegacy(StandaloneInvoiceModel invoice, List<ReportTemplateModel> templates) async {
    final archivedInvoice = invoice.copyWith(attachmentTemplateIds: [for (final template in templates) template.id]);
    final problem = billingAttachmentProblem(archivedInvoice, templates);
    if (problem != null) {
      showBillingError(context, problem);
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(billingText('archive_original')),
        content: Text(billingText('confirm_archive_original')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('common.cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(billingText('archive_original'))),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final state = context.read<BillingBloc>().state;
    if (state is BillingLoaded && state.invoices.contains(invoice) && state.versionsOf(invoice.id).isEmpty) {
      _submit(IssueInvoice(archivedInvoice, note: 'Archivace původní faktury'));
    }
  }

  List<ReportTemplateModel> _reportTemplates(StandaloneInvoiceModel invoice, BillingLoaded state, List<String> companyDefaults) {
    final byId = {for (final template in state.templates) template.id: template};
    final ids = invoice.attachmentTemplateIds.isNotEmpty ? invoice.attachmentTemplateIds : companyDefaults;
    final selected = ids.toSet().map((id) => byId[id]).nonNulls.toList();
    return selected.isEmpty && invoice.status == InvoiceStatus.issued && invoice.attachmentTemplateIds.isEmpty ? state.activeTemplates : selected;
  }

  @override
  Widget build(BuildContext context) {
    final companies = watchCompanies(context);
    return BlocConsumer<BillingBloc, BillingState>(
      listener: _onBillingState,
      builder: (context, state) {
        final loaded = state is BillingLoaded ? state : null;
        final invoice = loaded == null ? widget.invoice : loaded.invoices.where((invoice) => invoice.id == widget.invoice.id).firstOrNull;
        final busy = loaded?.busy == true || _pending != null;
        final versions = invoice == null ? const <InvoiceVersionModel>[] : loaded?.versionsOf(invoice.id) ?? const <InvoiceVersionModel>[];
        final legacyIssued = invoice?.status == InvoiceStatus.issued && invoice?.currentVersion == 0 && versions.isEmpty;
        final showReports = loaded != null && invoice != null && versions.isEmpty && (invoice.isDraft || legacyIssued);
        final clientId = invoice?.clientId;
        final defaults = legacyIssued && clientId != null ? companies.clientById(clientId)?.defaultTemplateIds ?? const <String>[] : const <String>[];
        final reportTemplates = showReports ? _reportTemplates(invoice, loaded, defaults) : const <ReportTemplateModel>[];
        return PopScope(
          canPop: !busy,
          child: Scaffold(
            appBar: AppBar(title: Text(billingInvoiceTitle(invoice ?? widget.invoice))),
            body: invoice == null
                ? Center(child: Text(billingText('invoice_unavailable')))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                    children: [
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          BillingStatusBadge(invoice: invoice),
                          BillingInvoicePreviewButton(invoice: invoice, versions: versions, enabled: !busy),
                          if (PlatformUtils.isDesktop && !invoice.isCancelled) ...[
                            if (legacyIssued && loaded != null)
                              OutlinedButton(onPressed: busy ? null : () => _archiveLegacy(invoice, reportTemplates), child: Text(billingText('archive_original'))),
                            OutlinedButton(onPressed: busy ? null : () => _edit(invoice), child: Text(billingText(invoice.isDraft ? 'edit_draft' : 'correct_invoice'))),
                            if (invoice.isDraft) ...[
                              FilledButton(onPressed: busy || invoice.lineItems.isEmpty ? null : () => _issue(invoice, loaded), child: Text(billingText('issue'))),
                              TextButton(onPressed: busy ? null : () => _delete(invoice), child: Text(billingText('delete_draft'))),
                            ] else
                              TextButton(onPressed: busy ? null : () => _cancel(invoice), child: Text(billingText('cancel_invoice'))),
                          ],
                        ],
                      ),
                      if (busy) const LinearProgressIndicator(),
                      const SizedBox(height: 16),
                      BillingInvoiceSummary(invoice: invoice, companies: companies, projects: context.read<ProjectRepository>(), templates: loaded?.templates ?? const []),
                      if (showReports) ...[
                        const SizedBox(height: 24),
                        Text(billingText('reports'), style: Theme.of(context).textTheme.titleLarge),
                        if (reportTemplates.isEmpty) Text(billingText('no_reports')),
                        for (final template in reportTemplates)
                          ListTile(
                            key: ValueKey(template.id),
                            contentPadding: EdgeInsets.zero,
                            title: Text(template.name),
                            trailing: BillingReportPreviewButton(invoice: invoice, template: template, enabled: !busy),
                          ),
                      ],
                      if (!invoice.isDraft) ...[
                        const SizedBox(height: 24),
                        Text(billingText('versions'), style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 8),
                        if (versions.isEmpty) Text(billingText('no_versions')),
                        for (final version in versions) _InvoiceVersionCard(key: ValueKey(version.id), version: version),
                      ],
                    ],
                  ),
          ),
        );
      },
    );
  }

  void _issue(StandaloneInvoiceModel invoice, BillingLoaded? state) {
    final problem = billingAttachmentProblem(invoice, state?.templates ?? const []);
    if (problem != null) {
      showBillingError(context, problem);
      return;
    }
    _submit(IssueInvoice(invoice));
  }
}

class _InvoiceVersionCard extends StatelessWidget {
  final InvoiceVersionModel version;

  const _InvoiceVersionCard({super.key, required this.version});

  @override
  Widget build(BuildContext context) {
    final date = DateFormat.yMd(context.locale.languageCode).add_jm().format(version.createdAt.toLocal());
    final status = InvoiceStatus.parse(version.invoiceJson['status']);
    final label = status == InvoiceStatus.cancelled ? ' · ${billingText('cancelled')}' : '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('v${version.version} · $date$label', style: Theme.of(context).textTheme.titleMedium),
            if (version.note.isNotEmpty) Text(version.note),
            for (final name in version.fileNames) BillingVersionFileTile(key: ValueKey(name), version: version, name: name),
          ],
        ),
      ),
    );
  }
}

class _CancelInvoiceDialog extends StatefulWidget {
  const _CancelInvoiceDialog();

  @override
  State<_CancelInvoiceDialog> createState() => _CancelInvoiceDialogState();
}

class _CancelInvoiceDialogState extends State<_CancelInvoiceDialog> {
  String _note = '';

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(billingText('cancel_invoice')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(billingText('confirm_cancel')),
          const SizedBox(height: 12),
          TextField(
            decoration: InputDecoration(labelText: billingText('cancel_note')),
            onChanged: (value) => _note = value,
            maxLines: 2,
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('common.cancel'))),
        FilledButton(onPressed: () => Navigator.pop(context, _note.trim()), child: Text(billingText('cancel_invoice'))),
      ],
    );
  }
}
