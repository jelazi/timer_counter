import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/utils/company_directory.dart';
import '../../data/models/client_model.dart';
import '../../data/models/standalone_invoice_model.dart';
import '../blocs/billing/billing_bloc.dart';
import '../blocs/billing/billing_event.dart';
import '../blocs/billing/billing_state.dart';
import '../blocs/client/client_bloc.dart';
import '../blocs/client/client_state.dart';
import '../widgets/billing_files.dart';
import '../widgets/billing_invoice_summary.dart';
import '../widgets/company_marks.dart';
import 'invoice_detail_screen.dart';
import 'invoice_wizard_screen.dart';
import 'report_generator_screen.dart';
import 'report_templates_screen.dart';

class BillingScreen extends StatelessWidget {
  const BillingScreen({super.key});

  Future<void> _newInvoice(BuildContext context) async {
    final invoice = await Navigator.of(context).push<StandaloneInvoiceModel>(MaterialPageRoute(builder: (_) => const InvoiceWizardScreen()));
    if (context.mounted && invoice != null) _openInvoice(context, invoice);
  }

  void _openInvoice(BuildContext context, StandaloneInvoiceModel invoice) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => InvoiceDetailScreen(invoice: invoice)));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<BillingBloc>().state;
    final clientState = context.watch<ClientBloc>().state;
    final companies = clientState is ClientLoaded ? clientState.directory : CompanyDirectory.empty;
    final listedClientIds = state is BillingLoaded ? state.invoices.map((invoice) => invoice.clientId).toSet() : <String?>{};
    final clients = clientState is ClientLoaded ? clientState.clients.where((client) => !client.isArchived || listedClientIds.contains(client.id)) : const <ClientModel>[];
    final invoices = state is BillingLoaded ? state.visibleInvoices : const <StandaloneInvoiceModel>[];
    final canEdit = canCreateInvoice(context);
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(tr('nav.billing'), style: Theme.of(context).textTheme.headlineSmall),
                if (canEdit)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ReportGeneratorScreen())),
                        icon: const Icon(Icons.summarize_outlined),
                        label: Text(billingText('report_generator')),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ReportTemplatesScreen())),
                        icon: const Icon(Icons.description_outlined),
                        label: Text(billingText('report_templates')),
                      ),
                      FilledButton.icon(
                        onPressed: state is BillingLoaded && !state.busy ? () => _newInvoice(context) : null,
                        icon: const Icon(Icons.add),
                        label: Text(billingText('new_invoice')),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          if (state is BillingLoaded)
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                itemCount: invoices.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    void filter(String? id) => context.read<BillingBloc>().add(FilterBillingByClient(id));
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          ChoiceChip(label: Text(billingText('all_companies')), selected: state.filterClientId == null, onSelected: state.busy ? null : (_) => filter(null)),
                          for (final client in clients)
                            ChoiceChip(
                              key: ValueKey(client.id),
                              label: Text(client.name),
                              avatar: CircleAvatar(backgroundColor: companies.colorOfClient(client.id), radius: 5),
                              selectedColor: companies.colorOfClient(client.id).withValues(alpha: 0.22),
                              selected: state.filterClientId == client.id,
                              onSelected: state.busy ? null : (_) => filter(client.id),
                            ),
                          if (invoices.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(billingText('no_invoices'))),
                        ],
                      ),
                    );
                  }
                  final invoice = invoices[index - 1];
                  return Card(
                    key: ValueKey(invoice.id),
                    child: ListTile(
                      leading: CompanyBar(color: companies.colorOfClient(invoice.clientId)),
                      title: Text(billingInvoiceTitle(invoice), style: Theme.of(context).textTheme.titleMedium),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(billingCompanyName(invoice, companies)),
                          Text(billingInvoicePeriod(context, invoice)),
                          Padding(
                            padding: const EdgeInsets.only(top: 4, bottom: 4),
                            child: BillingStatusBadge(invoice: invoice),
                          ),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(billingAmount(context, invoice.totalAmount)),
                          BillingInvoicePreviewButton(invoice: invoice, versions: state.versionsOf(invoice.id)),
                        ],
                      ),
                      onTap: () => _openInvoice(context, invoice),
                    ),
                  );
                },
              ),
            )
          else
            const Expanded(child: Center(child: CircularProgressIndicator())),
        ],
      ),
    );
  }
}
