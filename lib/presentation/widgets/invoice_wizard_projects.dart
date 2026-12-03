import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/utils/company_directory.dart';
import '../../data/models/project_model.dart';
import 'billing_invoice_summary.dart';
import 'company_marks.dart';

class InvoiceWizardProjects extends StatelessWidget {
  final CompanyDirectory companies;
  final List<ProjectModel> projects;
  final String? clientId;
  final Set<String> selected;
  final double Function(String id)? hours;
  final void Function(String id, bool enabled) onChanged;

  const InvoiceWizardProjects({super.key, required this.companies, required this.projects, required this.clientId, required this.selected, this.hours, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final mainIds = clientId == null ? const <String>{} : companies.projectIdsOfClient(clientId!);
    final visible = sortProjectsByCompany(projects.where((project) => selected.contains(project.id) || (!project.isArchived && mainIds.contains(project.id))), companies);
    final others = sortProjectsByCompany(projects.where((project) => !project.isArchived && !mainIds.contains(project.id) && !selected.contains(project.id)), companies);
    final missing = selected.difference(projects.map((project) => project.id).toSet());
    final number = NumberFormat.decimalPatternDigits(locale: context.locale.languageCode, decimalDigits: 2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (visible.isEmpty && missing.isEmpty) Text(billingText('no_projects')),
        for (final project in visible)
          CheckboxListTile(
            key: ValueKey(project.id),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: ProjectWithCompanyLabel(
              project: project,
              companies: companies,
              trailingText: hours == null ? null : tr('billing.hours', namedArgs: {'hours': number.format(hours!(project.id))}),
            ),
            value: selected.contains(project.id),
            onChanged: (value) => onChanged(project.id, value ?? false),
          ),
        for (final id in missing)
          CheckboxListTile(
            key: ValueKey(id),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(tr('billing.unknown_project', namedArgs: {'id': id})),
            value: true,
            onChanged: (_) => onChanged(id, false),
          ),
        if (others.isNotEmpty) OutlinedButton.icon(onPressed: () => _addOther(context, others), icon: const Icon(Icons.add), label: Text(billingText('add_project'))),
      ],
    );
  }

  Future<void> _addOther(BuildContext context, List<ProjectModel> others) async {
    final id = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(billingText('add_project')),
        children: [
          for (final project in others)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, project.id),
              child: ProjectWithCompanyLabel(project: project, companies: companies),
            ),
        ],
      ),
    );
    if (context.mounted && id != null) onChanged(id, true);
  }
}
