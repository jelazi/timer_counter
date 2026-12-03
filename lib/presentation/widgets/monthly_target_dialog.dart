import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../core/services/monthly_target_scope.dart';
import '../../core/utils/company_directory.dart';
import '../../data/models/client_model.dart';
import '../../data/models/monthly_hours_target_model.dart';
import '../../data/models/project_model.dart';
import 'company_marks.dart';
import 'monthly_target_project_chips.dart';

class MonthlyTargetDialog extends StatefulWidget {
  final MonthlyHoursTargetModel? target;
  final CompanyDirectory companies;
  final List<ClientModel> clients;
  final List<ProjectModel> projects;

  const MonthlyTargetDialog({super.key, this.target, required this.companies, required this.clients, required this.projects});

  @override
  State<MonthlyTargetDialog> createState() => _MonthlyTargetDialogState();
}

class _MonthlyTargetDialogState extends State<MonthlyTargetDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _nameController = TextEditingController(text: widget.target?.name);
  late final _hoursController = TextEditingController(text: widget.target?.targetHours.toString());
  late final _activeClients = widget.clients.where((client) => !client.isArchived).toList();
  late final _activeProjects = widget.projects.where((project) => !project.isArchived).toList();
  late final _initialProjectIds = widget.target == null ? <String>{} : targetProjectIds(widget.target!, widget.companies);
  late MonthlyTargetKind _kind = widget.target?.kind ?? MonthlyTargetKind.company;
  late String? _companyId = widget.target?.kind == MonthlyTargetKind.company ? widget.target?.clientId : null;
  late String? _projectId = widget.target?.kind == MonthlyTargetKind.project ? _initialProjectIds.firstOrNull : null;
  late Set<String> _customProjectIds = widget.target?.kind == MonthlyTargetKind.custom ? _initialProjectIds : <String>{};

  String? get _defaultName => switch (_kind) {
    MonthlyTargetKind.company => widget.clients.where((client) => client.id == _companyId).firstOrNull?.name,
    MonthlyTargetKind.project => widget.projects.where((project) => project.id == _projectId).firstOrNull?.name,
    MonthlyTargetKind.custom => null,
  };

  double? get _hours => double.tryParse(_hoursController.text.replaceAll(',', '.'));

  @override
  void dispose() {
    _nameController.dispose();
    _hoursController.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;

    final name = _nameController.text.trim();
    Navigator.pop(
      context,
      MonthlyHoursTargetModel(
        id: widget.target?.id ?? const Uuid().v4(),
        name: name.isEmpty ? _defaultName! : name,
        targetHours: _hours!,
        projectIds: switch (_kind) {
          MonthlyTargetKind.company => [],
          MonthlyTargetKind.project => [_projectId!],
          MonthlyTargetKind.custom => _customProjectIds.toList(),
        },
        createdAt: widget.target?.createdAt ?? DateTime.now(),
        kindName: _kind.name,
        clientId: _kind == MonthlyTargetKind.company ? _companyId : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vertical = MediaQuery.sizeOf(context).width < MediaQuery.textScalerOf(context).scale(280) + 128;
    return AlertDialog(
      title: Text(tr(widget.target == null ? 'monthly_targets.add_target' : 'monthly_targets.edit_target')),
      scrollable: true,
      content: SizedBox(
        width: 450,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SegmentedButton<MonthlyTargetKind>(
                direction: vertical ? Axis.vertical : Axis.horizontal,
                showSelectedIcon: false,
                segments: [
                  for (final kind in [MonthlyTargetKind.company, MonthlyTargetKind.project, MonthlyTargetKind.custom])
                    ButtonSegment(value: kind, label: Text(tr('monthly_targets.kind_${kind.name}'))),
                ],
                selected: {_kind},
                onSelectionChanged: (selection) => setState(() => _kind = selection.single),
              ),
              const SizedBox(height: 16),
              switch (_kind) {
                MonthlyTargetKind.company => _buildCompanyDropdown(),
                MonthlyTargetKind.project => _buildProjectDropdown(),
                MonthlyTargetKind.custom => _buildCustomProjects(context),
              },
              const SizedBox(height: 16),
              TextFormField(
                controller: _nameController,
                decoration: InputDecoration(labelText: tr('monthly_targets.target_name'), hintText: _defaultName),
                validator: (_) => _nameController.text.trim().isEmpty && _defaultName == null ? tr('monthly_targets.required_name') : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _hoursController,
                decoration: InputDecoration(labelText: tr('monthly_targets.target_hours'), suffixText: 'h'),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                validator: (_) {
                  final hours = _hours;
                  return hours == null || !hours.isFinite || hours <= 0 ? tr('monthly_targets.positive_hours') : null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('common.cancel'))),
        FilledButton(onPressed: _save, child: Text(tr('common.save'))),
      ],
    );
  }

  Widget _buildCompanyDropdown() {
    final isActiveSelection = _activeClients.any((client) => client.id == _companyId);
    return DropdownButtonFormField<String>(
      key: const ValueKey(MonthlyTargetKind.company),
      initialValue: isActiveSelection ? _companyId : null,
      hint: _companyId != null && !isActiveSelection ? Text(_defaultName ?? widget.target!.name, overflow: TextOverflow.ellipsis) : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: tr('monthly_targets.kind_company')),
      items: [
        for (final client in _activeClients)
          DropdownMenuItem(
            value: client.id,
            child: Row(
              children: [
                CompanyBar(color: widget.companies.colorOfClient(client.id), height: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(client.name, overflow: TextOverflow.ellipsis)),
              ],
            ),
          ),
      ],
      onChanged: (id) => setState(() => _companyId = id),
      validator: (_) => _companyId == null ? tr('monthly_targets.select_company') : null,
    );
  }

  Widget _buildProjectDropdown() {
    final isActiveSelection = _activeProjects.any((project) => project.id == _projectId);
    return DropdownButtonFormField<String>(
      key: const ValueKey(MonthlyTargetKind.project),
      initialValue: isActiveSelection ? _projectId : null,
      hint: _projectId != null && !isActiveSelection ? Text(_defaultName ?? widget.target!.name, overflow: TextOverflow.ellipsis) : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: tr('monthly_targets.kind_project')),
      items: [
        for (final project in sortProjectsByCompany(_activeProjects, widget.companies))
          DropdownMenuItem(
            value: project.id,
            child: ProjectWithCompanyLabel(project: project, companies: widget.companies),
          ),
      ],
      onChanged: (id) => setState(() => _projectId = id),
      validator: (_) => _projectId == null ? tr('monthly_targets.select_project') : null,
    );
  }

  Widget _buildCustomProjects(BuildContext context) {
    return FormField<Set<String>>(
      initialValue: _customProjectIds,
      validator: (ids) => ids!.isEmpty ? tr('monthly_targets.required_projects') : null,
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('monthly_targets.select_projects'), style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          MonthlyTargetProjectChips(
            projects: _activeProjects,
            companies: widget.companies,
            selectedProjectIds: _customProjectIds,
            onChanged: (ids) {
              _customProjectIds = ids;
              field.didChange(ids);
            },
          ),
          if (field.hasError) Text(field.errorText!, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error)),
        ],
      ),
    );
  }
}
