import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../data/models/report_template_model.dart';

String reportTypeLabel(ReportType type) => tr('report_templates.types.${type.name}');

class ReportTemplatePicker extends StatelessWidget {
  final String label;
  final List<ReportTemplateModel> templates;
  final Set<String> selectedIds;
  final void Function(String id, bool selected) onChanged;

  const ReportTemplatePicker({super.key, required this.label, required this.templates, required this.selectedIds, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.titleSmall),
        if (templates.isEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(tr('report_templates.no_active_templates'))),
        for (final template in templates)
          CheckboxListTile(
            key: ValueKey(template.id),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(template.name),
            subtitle: Text(reportTypeLabel(template.type)),
            value: selectedIds.contains(template.id),
            onChanged: (value) => onChanged(template.id, value ?? false),
          ),
      ],
    );
  }
}
