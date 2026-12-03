import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/models/report_template_model.dart';
import '../../data/repositories/task_repository.dart';
import '../blocs/billing/billing_bloc.dart';
import '../blocs/billing/billing_event.dart';
import '../blocs/billing/billing_state.dart';
import '../widgets/report_template_dialog.dart';
import '../widgets/report_template_picker.dart';

class ReportTemplatesScreen extends StatefulWidget {
  const ReportTemplatesScreen({super.key});

  @override
  State<ReportTemplatesScreen> createState() => _ReportTemplatesScreenState();
}

class _ReportTemplatesScreenState extends State<ReportTemplatesScreen> {
  bool _showArchived = false;

  Future<void> _edit([ReportTemplateModel? template]) async {
    final taskNames = context.read<TaskRepository>().getAll().map((task) => task.name).where((name) => name.trim().isNotEmpty).toSet().toList();
    final edited = await ReportTemplateDialog.show(context, template: template, taskNames: taskNames);
    if (edited != null && mounted) context.read<BillingBloc>().add(SaveReportTemplate(edited));
  }

  @override
  Widget build(BuildContext context) {
    final billing = context.watch<BillingBloc>().state;
    final templates = billing is BillingLoaded ? (_showArchived ? billing.templates : billing.activeTemplates) : const <ReportTemplateModel>[];

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('report_templates.title')),
        actions: [IconButton(tooltip: tr('report_templates.add'), onPressed: _edit, icon: const Icon(Icons.add))],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              SwitchListTile(title: Text(tr('report_templates.show_archived')), value: _showArchived, onChanged: (value) => setState(() => _showArchived = value)),
              Expanded(
                child: switch (billing) {
                  BillingInitial() => const Center(child: CircularProgressIndicator()),
                  _ when templates.isEmpty => Center(child: Text(tr(_showArchived ? 'report_templates.no_templates' : 'report_templates.no_active_templates'))),
                  _ => ListView.builder(
                    itemCount: templates.length,
                    itemBuilder: (_, index) {
                      final template = templates[index];
                      final archiveAction = template.isArchived ? 'report_templates.restore' : 'report_templates.archive';
                      return ListTile(
                        key: ValueKey(template.id),
                        isThreeLine: true,
                        leading: Icon(template.isArchived ? Icons.archive_outlined : Icons.description_outlined),
                        title: Text(template.name),
                        subtitle: Text('${reportTypeLabel(template.type)}\n${template.filenamePattern}'),
                        onTap: () => _edit(template),
                        trailing: IconButton(
                          tooltip: tr(archiveAction),
                          icon: Icon(template.isArchived ? Icons.unarchive_outlined : Icons.archive_outlined),
                          onPressed: () => context.read<BillingBloc>().add(ArchiveReportTemplate(template, archived: !template.isArchived)),
                        ),
                      );
                    },
                  ),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
