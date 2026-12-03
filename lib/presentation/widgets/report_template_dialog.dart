import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../core/services/report_generator.dart';
import '../../data/models/report_template_model.dart';
import 'report_template_picker.dart';

class ReportTemplateDialog extends StatefulWidget {
  final ReportTemplateModel? template;
  final List<String> taskNames;

  const ReportTemplateDialog({super.key, this.template, this.taskNames = const []});

  static Future<ReportTemplateModel?> show(BuildContext context, {ReportTemplateModel? template, required List<String> taskNames}) => showDialog<ReportTemplateModel>(
    context: context,
    builder: (_) => ReportTemplateDialog(template: template, taskNames: taskNames),
  );

  @override
  State<ReportTemplateDialog> createState() => _ReportTemplateDialogState();
}

class _ReportTemplateDialogState extends State<ReportTemplateDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.template?.name ?? '');
  late final _pattern = TextEditingController(text: widget.template?.filenamePattern ?? '{firma}_{month}_{year}');
  late ReportType _type = widget.template?.type ?? ReportType.dailyDetail;
  late bool _showAmounts = widget.template?.showAmounts ?? false;
  late bool _showNotes = widget.template?.showNotes ?? false;
  late bool _showRates = widget.template?.showRates ?? false;
  late final _rules = [for (final rule in (widget.template?.mergeRules ?? const <String, String>{}).entries) _MergeRule(task: rule.key, reportedAs: rule.value)];

  bool get _hasMoneyColumns => _type == ReportType.projectSummary || _type == ReportType.csvTable;

  @override
  void dispose() {
    _name.dispose();
    _pattern.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final template = widget.template ?? ReportTemplateModel(id: const Uuid().v4(), name: '', typeName: _type.name, filenamePattern: '', createdAt: DateTime.now());
    Navigator.pop(
      context,
      template.copyWith(
        name: _name.text.trim(),
        type: _type,
        filenamePattern: _pattern.text.trim(),
        showAmounts: _hasMoneyColumns && _showAmounts,
        showNotes: _type == ReportType.csvTable && _showNotes,
        showRates: _hasMoneyColumns && _showRates,
        mergeRules: _type == ReportType.mergedTasks ? {for (final rule in _rules) rule.task.trim(): rule.reportedAs.trim()} : const {},
      ),
    );
  }

  String? _required(String? text) => text == null || text.trim().isEmpty ? tr('report_templates.required') : null;

  String _example() {
    final now = DateTime.now();
    final month = DateTime(now.year, now.month - 1);
    final template = ReportTemplateModel(id: '', name: '', typeName: _type.name, filenamePattern: _pattern.text.trim(), createdAt: now);
    return ReportGenerator.fileNameFor(template, ReportScope(start: month, end: month, projectIds: const [], companyName: tr('report_templates.example_company')));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr(widget.template == null ? 'report_templates.add' : 'report_templates.edit')),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: InputDecoration(labelText: tr('report_templates.name')),
                  validator: _required,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<ReportType>(
                  initialValue: _type,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: tr('report_templates.type')),
                  items: [
                    for (final type in ReportType.values)
                      DropdownMenuItem(
                        value: type,
                        child: Text(reportTypeLabel(type), overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (type) {
                    if (type != null) setState(() => _type = type);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _pattern,
                  decoration: InputDecoration(labelText: tr('report_templates.filename_pattern'), helperText: tr('report_templates.filename_hint'), helperMaxLines: 3),
                  validator: _required,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 6),
                Text(tr('report_templates.filename_example', namedArgs: {'name': _example()}), style: Theme.of(context).textTheme.bodySmall),
                if (_hasMoneyColumns) ...[
                  _option('report_templates.show_amounts', _showAmounts, (value) => setState(() => _showAmounts = value)),
                  _option('report_templates.show_rates', _showRates, (value) => setState(() => _showRates = value)),
                ],
                if (_type == ReportType.csvTable) _option('report_templates.show_notes', _showNotes, (value) => setState(() => _showNotes = value)),
                if (_type == ReportType.mergedTasks) ...[
                  const SizedBox(height: 16),
                  Text(tr('report_templates.merge_rules'), style: Theme.of(context).textTheme.titleSmall),
                  for (final rule in _rules) _ruleEditor(rule),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(onPressed: () => setState(() => _rules.add(_MergeRule())), icon: const Icon(Icons.add), label: Text(tr('report_templates.add_rule'))),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('common.cancel'))),
        FilledButton(onPressed: _save, child: Text(tr('common.save'))),
      ],
    );
  }

  Widget _option(String label, bool value, ValueChanged<bool> onChanged) =>
      SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(tr(label)), value: value, onChanged: onChanged);

  Widget _ruleEditor(_MergeRule rule) {
    return Padding(
      key: ObjectKey(rule),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          Autocomplete<String>(
            initialValue: TextEditingValue(text: rule.task),
            optionsBuilder: (value) {
              final query = value.text.trim().toLowerCase();
              return widget.taskNames.where((task) => task.toLowerCase().contains(query)).take(15);
            },
            onSelected: (task) => rule.task = task,
            fieldViewBuilder: (context, controller, focusNode, onSubmit) => TextFormField(
              controller: controller,
              focusNode: focusNode,
              decoration: InputDecoration(
                labelText: tr('report_templates.rule_task'),
                suffixIcon: IconButton(
                  tooltip: tr('report_templates.remove_rule'),
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => setState(() => _rules.remove(rule)),
                ),
              ),
              onChanged: (task) => rule.task = task,
              onFieldSubmitted: (_) => onSubmit(),
              validator: (text) {
                final task = text?.trim();
                if (_rules.any((other) => other != rule && other.task.trim() == task)) return tr('report_templates.duplicate_rule');
                return _required(text);
              },
            ),
          ),
          const SizedBox(height: 6),
          TextFormField(
            initialValue: rule.reportedAs,
            decoration: InputDecoration(labelText: tr('report_templates.rule_reported_as')),
            onChanged: (name) => rule.reportedAs = name,
            validator: _required,
          ),
        ],
      ),
    );
  }
}

class _MergeRule {
  String task;
  String reportedAs;

  _MergeRule({this.task = '', this.reportedAs = ''});
}
