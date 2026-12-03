import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/pdf_report_service.dart';
import '../../core/services/report_generator.dart';
import '../../core/services/summary_report_pdf.dart';
import '../../core/utils/company_directory.dart';
import '../../core/utils/platform_utils.dart';
import '../../data/models/client_model.dart';
import '../../data/models/report_template_model.dart';
import '../../data/repositories/project_repository.dart';
import '../../data/repositories/task_repository.dart';
import '../../data/repositories/time_entry_repository.dart';
import '../blocs/billing/billing_bloc.dart';
import '../blocs/billing/billing_state.dart';
import '../blocs/client/client_bloc.dart';
import '../blocs/client/client_state.dart';
import '../blocs/project/project_bloc.dart';
import '../blocs/project/project_state.dart';
import '../widgets/company_marks.dart';
import '../widgets/report_template_picker.dart';
import 'report_templates_screen.dart';

class ReportGeneratorScreen extends StatefulWidget {
  const ReportGeneratorScreen({super.key});

  @override
  State<ReportGeneratorScreen> createState() => _ReportGeneratorScreenState();
}

class _ReportGeneratorScreenState extends State<ReportGeneratorScreen> {
  static final _firstDate = DateTime(1900);
  static final _lastDate = DateTime(2100, 12, 31);

  late DateTime _month = _previousMonth();
  DateTimeRange? _customRange;
  String? _companyId;
  Set<String>? _projectIds;
  Set<String>? _templateIds;
  bool _generating = false;
  String? _outputFolder;
  List<String> _outputPaths = [];

  static DateTime _previousMonth() {
    final now = DateTime.now();
    return DateTime(now.year, now.month - 1);
  }

  DateTimeRange get _period => _customRange ?? DateTimeRange(start: _month, end: DateTime(_month.year, _month.month + 1, 0));

  void _selectCompany(String? id) {
    setState(() {
      _companyId = id;
      _projectIds = null;
      _templateIds = null;
    });
  }

  Future<void> _pickMonth() async {
    final month = await showDialog<DateTime>(
      context: context,
      builder: (_) => _ReportMonthDialog(month: _month, firstYear: _firstDate.year, lastYear: _lastDate.year),
    );
    if (month == null || !mounted) return;
    setState(() {
      _month = month;
      _customRange = null;
    });
  }

  Future<void> _pickRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: _firstDate,
      lastDate: _lastDate,
      initialDateRange: _period,
      helpText: tr('report_generator.custom_period'),
    );
    if (range != null && mounted) setState(() => _customRange = range);
  }

  ReportGenerator _generator() {
    final entries = context.read<TimeEntryRepository>();
    final projects = context.read<ProjectRepository>();
    final tasks = context.read<TaskRepository>();
    return ReportGenerator(
      pdf: PdfReportService(timeEntryRepo: entries, projectRepo: projects, taskRepo: tasks),
      entriesBetween: (start, end) => entries.getByDateRange(start, end).where((entry) => !entry.startTime.isBefore(start) && !entry.startTime.isAfter(end)).toList(),
      projectOf: projects.getById,
      taskOf: tasks.getById,
      summaryPdf: SummaryReportPdf(locale: context.locale),
    );
  }

  bool _isDaily(ReportTemplateModel template) => template.type == ReportType.dailyDetail || template.type == ReportType.mergedTasks;

  Iterable<ReportScope> _scopesFor(ReportTemplateModel template, DateTimeRange period, List<String> projectIds, String companyName) sync* {
    if (!_isDaily(template)) {
      final last = period.end;
      yield ReportScope(start: period.start, end: DateTime(last.year, last.month, last.day, 23, 59, 59, 999, 999), projectIds: projectIds, companyName: companyName);
      return;
    }

    var first = period.start;
    while (!first.isAfter(period.end)) {
      final monthEnd = DateTime(first.year, first.month + 1, 0);
      final last = monthEnd.isBefore(period.end) ? monthEnd : period.end;
      // The daily renderer's repository widens both bounds by one second.
      // These bounds keep adjacent calendar months from sharing any entries.
      yield ReportScope(
        start: DateTime(first.year, first.month, first.day, 0, 0, 0, 999, 999),
        end: DateTime(last.year, last.month, last.day, 23, 59, 59),
        projectIds: projectIds,
        companyName: companyName,
      );
      first = DateTime(first.year, first.month + 1);
    }
  }

  Future<void> _generate(ClientModel company, List<String> projectIds, List<ReportTemplateModel> templates, Rect shareOrigin) async {
    if (_generating || projectIds.isEmpty || templates.isEmpty) return;
    final period = _period;
    setState(() => _generating = true);
    try {
      final generator = _generator();
      String? folder;
      if (PlatformUtils.isDesktop) {
        folder = await FilePicker.platform.getDirectoryPath(dialogTitle: tr('report_generator.select_folder'));
        if (folder == null || !mounted) return;
      }

      final generated = <GeneratedFile>[];
      for (final template in templates) {
        for (final scope in _scopesFor(template, period, projectIds, company.name)) {
          generated.add(await generator.render(template, scope));
          if (!mounted) return;
        }
      }

      final usedNames = <String>{};
      if (folder != null) {
        setState(() {
          _outputFolder = folder;
          _outputPaths = [];
        });
        for (final report in generated) {
          final name = await _availableName(report.fileName, usedNames, folder);
          final file = File('$folder${Platform.pathSeparator}$name');
          await file.create(exclusive: true);
          try {
            await file.writeAsBytes(report.bytes, flush: true);
          } catch (_) {
            await file.delete();
            rethrow;
          }
          if (!mounted) return;
          setState(() => _outputPaths.add(file.path));
        }
      } else {
        final names = [for (final report in generated) await _availableName(report.fileName, usedNames, null)];
        if (!mounted) return;
        await SharePlus.instance.share(
          ShareParams(
            files: [for (final report in generated) XFile.fromData(report.bytes, mimeType: report.fileName.endsWith('.csv') ? 'text/csv' : 'application/pdf')],
            fileNameOverrides: names,
            sharePositionOrigin: shareOrigin,
          ),
        );
      }
    } catch (error) {
      _showError('report_generator.generation_error', error);
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<String> _availableName(String name, Set<String> usedNames, String? folder) async {
    final extension = name.lastIndexOf('.');
    var candidate = name;
    var suffix = 2;
    while (usedNames.contains(candidate.toLowerCase()) ||
        (folder != null && await FileSystemEntity.type('$folder${Platform.pathSeparator}$candidate', followLinks: false) != FileSystemEntityType.notFound)) {
      candidate = '${name.substring(0, extension)}-${suffix++}${name.substring(extension)}';
    }
    usedNames.add(candidate.toLowerCase());
    return candidate;
  }

  Future<void> _openFolder(String folder) async {
    try {
      final opened = await launchUrl(Uri.file(folder));
      if (!opened) _showError('report_generator.open_folder_error');
    } catch (error) {
      _showError('report_generator.open_folder_error', error);
    }
  }

  void _showError(String key, [Object? error]) {
    if (!mounted) return;
    final message = tr(key);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error == null ? message : '$message\n$error')));
  }

  void _toggle(Set<String> ids, String id, bool selected) {
    if (selected) {
      ids.add(id);
    } else {
      ids.remove(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final clientState = context.watch<ClientBloc>().state;
    final companies = clientState is ClientLoaded ? clientState.directory : CompanyDirectory.empty;
    final clients = clientState is ClientLoaded ? clientState.clients.where((client) => !client.isArchived).toList() : const <ClientModel>[];
    final company = clients.where((client) => client.id == _companyId).firstOrNull;
    final projectState = context.watch<ProjectBloc>().state;
    final projects = sortProjectsByCompany(projectState is ProjectLoaded ? projectState.projects : [], companies);
    final billing = context.watch<BillingBloc>().state;
    final templates = billing is BillingLoaded ? billing.activeTemplates : const <ReportTemplateModel>[];
    final projectIds = company == null ? <String>{} : _projectIds ?? companies.projectIdsOfClient(company.id);
    final templateIds = company == null ? <String>{} : _templateIds ?? company.defaultTemplateIds.toSet();
    final selectedProjects = [
      for (final project in projects)
        if (projectIds.contains(project.id)) project.id,
    ];
    final selectedTemplates = [
      for (final template in templates)
        if (templateIds.contains(template.id)) template,
    ];
    final period = _period;
    final spansMonths = period.start.year != period.end.year || period.start.month != period.end.month;
    final localizations = MaterialLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('report_generator.title')),
        actions: [
          IconButton(
            tooltip: tr('report_templates.title'),
            icon: const Icon(Icons.description_outlined),
            onPressed: _generating ? null : () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ReportTemplatesScreen())),
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_generating) const LinearProgressIndicator(),
              AbsorbPointer(
                absorbing: _generating,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<String>(
                      key: ValueKey(company?.id),
                      initialValue: company?.id,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: tr('report_generator.company')),
                      disabledHint: Text(tr('report_generator.no_companies')),
                      items: [
                        for (final client in clients)
                          DropdownMenuItem(
                            value: client.id,
                            child: CompanyChip(client: client, color: companies.colorOfClient(client.id)),
                          ),
                      ],
                      onChanged: clients.isEmpty ? null : _selectCompany,
                    ),
                    const SizedBox(height: 16),
                    Text(tr('report_generator.period'), style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        OutlinedButton.icon(
                          icon: const Icon(Icons.calendar_month_outlined),
                          onPressed: _pickMonth,
                          label: Text(_customRange == null ? localizations.formatMonthYear(_month) : tr('report_generator.select_month')),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.date_range_outlined),
                          onPressed: _pickRange,
                          label: Text(
                            _customRange == null
                                ? tr('report_generator.custom_period')
                                : '${localizations.formatCompactDate(period.start)} – ${localizations.formatCompactDate(period.end)}',
                          ),
                        ),
                      ],
                    ),
                    if (company != null) ...[
                      const SizedBox(height: 16),
                      Text(tr('report_generator.projects'), style: Theme.of(context).textTheme.titleSmall),
                      if (projects.isEmpty) Text(tr('report_generator.no_projects')),
                      for (final project in projects)
                        CheckboxListTile(
                          key: ValueKey(project.id),
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: ProjectWithCompanyLabel(project: project, companies: companies),
                          value: projectIds.contains(project.id),
                          onChanged: (value) => setState(() => _toggle(_projectIds ??= {...projectIds}, project.id, value ?? false)),
                        ),
                      const SizedBox(height: 16),
                      ReportTemplatePicker(
                        label: tr('report_generator.templates'),
                        templates: templates,
                        selectedIds: templateIds,
                        onChanged: (id, selected) => setState(() => _toggle(_templateIds ??= {...templateIds}, id, selected)),
                      ),
                    ],
                    if (spansMonths && selectedTemplates.any(_isDaily)) ...[const SizedBox(height: 8), Text(tr('report_generator.split_daily_reports'))],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Builder(
                  builder: (buttonContext) => FilledButton.icon(
                    icon: const Icon(Icons.play_arrow),
                    label: Text(tr('report_generator.generate')),
                    onPressed: _generating || company == null || selectedProjects.isEmpty || selectedTemplates.isEmpty
                        ? null
                        : () {
                            final box = buttonContext.findRenderObject()! as RenderBox;
                            _generate(company, selectedProjects, selectedTemplates, box.localToGlobal(Offset.zero) & box.size);
                          },
                  ),
                ),
              ),
              if (_outputPaths.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(tr('report_generator.generated_files'), style: Theme.of(context).textTheme.titleSmall),
                for (final path in _outputPaths) Padding(padding: const EdgeInsets.only(top: 6), child: SelectableText(path)),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(icon: const Icon(Icons.folder_open), label: Text(tr('report_generator.open_folder')), onPressed: () => _openFolder(_outputFolder!)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ReportMonthDialog extends StatefulWidget {
  final DateTime month;
  final int firstYear;
  final int lastYear;

  const _ReportMonthDialog({required this.month, required this.firstYear, required this.lastYear});

  @override
  State<_ReportMonthDialog> createState() => _ReportMonthDialogState();
}

class _ReportMonthDialogState extends State<_ReportMonthDialog> {
  late int _month = widget.month.month;
  late int _year = widget.month.year;

  @override
  Widget build(BuildContext context) {
    final monthFormat = DateFormat.LLLL(context.locale.languageCode);
    return AlertDialog(
      title: Text(tr('report_generator.select_month')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<int>(
            initialValue: _month,
            isExpanded: true,
            decoration: InputDecoration(labelText: tr('report_generator.month')),
            items: [for (var month = 1; month <= 12; month++) DropdownMenuItem(value: month, child: Text(monthFormat.format(DateTime(_year, month))))],
            onChanged: (month) => setState(() => _month = month!),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: _year,
            decoration: InputDecoration(labelText: tr('report_generator.year')),
            items: [for (var year = widget.lastYear; year >= widget.firstYear; year--) DropdownMenuItem(value: year, child: Text('$year'))],
            onChanged: (year) => setState(() => _year = year!),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('common.cancel'))),
        FilledButton(onPressed: () => Navigator.pop(context, DateTime(_year, _month)), child: Text(tr('common.ok'))),
      ],
    );
  }
}
