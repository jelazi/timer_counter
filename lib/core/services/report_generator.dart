import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:intl/intl.dart';

import '../../data/models/project_model.dart';
import '../../data/models/report_template_model.dart';
import '../../data/models/task_model.dart';
import '../../data/models/time_entry_model.dart';
import 'pdf_report_service.dart';
import 'summary_report_pdf.dart';

/// What a report covers: the period (both ends inclusive), the projects and the company it is for.
class ReportScope {
  final DateTime start;
  final DateTime end;
  final List<String> projectIds;
  final String companyName;

  const ReportScope({required this.start, required this.end, required this.projectIds, this.companyName = ''});
}

class GeneratedFile {
  final String fileName;
  final Uint8List bytes;

  const GeneratedFile(this.fileName, this.bytes);
}

class TaskTotal {
  final String taskName;
  final int minutes;

  const TaskTotal(this.taskName, this.minutes);
}

class ProjectTotal {
  final String projectId;
  final String projectName;
  final int minutes;
  final double hourlyRate;

  /// Billable time × rate, the same rule as [Earnings].
  final double amount;

  const ProjectTotal({required this.projectId, required this.projectName, required this.minutes, required this.hourlyRate, required this.amount});
}

/// Renders a [ReportTemplateModel] for a [ReportScope] into a file.
class ReportGenerator {
  final PdfReportService pdf;
  final List<TimeEntryModel> Function(DateTime start, DateTime end) entriesBetween;
  final ProjectModel? Function(String id) projectOf;
  final TaskModel? Function(String id) taskOf;
  final SummaryReportPdf summaryPdf;

  ReportGenerator({required this.pdf, required this.entriesBetween, required this.projectOf, required this.taskOf, SummaryReportPdf? summaryPdf})
    : summaryPdf = summaryPdf ?? SummaryReportPdf();

  Future<GeneratedFile> render(ReportTemplateModel template, ReportScope scope) async {
    final name = fileNameFor(template, scope);
    switch (template.type) {
      case ReportType.dailyDetail:
        return GeneratedFile(name, await pdf.generateReportPdf(scope.start, scope.end, projectIds: scope.projectIds));
      case ReportType.mergedTasks:
        return GeneratedFile(name, await pdf.generateReportPdf(scope.start, scope.end, taskRenames: template.mergeRules, projectIds: scope.projectIds));
      case ReportType.taskSummary:
        return GeneratedFile(name, await summaryPdf.tasks(title: template.name, scope: scope, rows: taskTotals(scope, template.mergeRules)));
      case ReportType.projectSummary:
        return GeneratedFile(
          name,
          await summaryPdf.projects(title: template.name, scope: scope, rows: projectTotals(scope), showAmounts: template.showAmounts, showRates: template.showRates),
        );
      case ReportType.csvTable:
        return GeneratedFile(name, Uint8List.fromList(utf8.encode(csvTable(scope, template))));
    }
  }

  /// The template's pattern with `{month}`, `{year}` and `{firma}` filled in, plus the extension.
  static String fileNameFor(ReportTemplateModel template, ReportScope scope) {
    final month = PdfReportService.czechMonthsLower[scope.start.month] ?? '${scope.start.month}';
    final base = template.filenamePattern.replaceAll('{month}', month).replaceAll('{year}', '${scope.start.year}').replaceAll('{firma}', safeFileName(scope.companyName));
    return '${safeFileName(base)}.${template.type.isCsv ? 'csv' : 'pdf'}';
  }

  /// Keeps a name usable as a file name on every platform.
  static String safeFileName(String name) => name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-').replaceAll(RegExp(r'\s+'), '_').trim();

  List<TimeEntryModel> _entries(ReportScope scope) {
    final wanted = scope.projectIds.toSet();
    return entriesBetween(scope.start, scope.end).where((e) => wanted.isEmpty || wanted.contains(e.projectId)).toList()..sort((a, b) => a.startTime.compareTo(b.startTime));
  }

  String _taskName(TimeEntryModel entry, Map<String, String> renames) {
    final name = taskOf(entry.taskId)?.name ?? 'Unknown';
    return renames[name] ?? name;
  }

  List<TaskTotal> taskTotals(ReportScope scope, [Map<String, String> renames = const {}]) {
    final minutes = <String, int>{};
    for (final entry in _entries(scope)) {
      minutes.update(_taskName(entry, renames), (m) => m + entry.actualDurationSeconds ~/ 60, ifAbsent: () => entry.actualDurationSeconds ~/ 60);
    }
    return [for (final e in minutes.entries) TaskTotal(e.key, e.value)]..sort((a, b) => b.minutes.compareTo(a.minutes));
  }

  List<ProjectTotal> projectTotals(ReportScope scope) {
    final minutes = <String, int>{};
    final amounts = <String, double>{};
    for (final entry in _entries(scope)) {
      minutes.update(entry.projectId, (m) => m + entry.actualDurationSeconds ~/ 60, ifAbsent: () => entry.actualDurationSeconds ~/ 60);
      final rate = projectOf(entry.projectId)?.hourlyRate ?? 0;
      final amount = entry.isBillable ? entry.actualDurationSeconds / 3600 * rate : 0.0;
      amounts.update(entry.projectId, (a) => a + amount, ifAbsent: () => amount);
    }
    return [
      for (final id in minutes.keys)
        ProjectTotal(projectId: id, projectName: projectOf(id)?.name ?? id, minutes: minutes[id]!, hourlyRate: projectOf(id)?.hourlyRate ?? 0, amount: amounts[id] ?? 0),
    ]..sort((a, b) => b.minutes.compareTo(a.minutes));
  }

  /// One row per entry; columns for amounts, rates and notes only when the template asks for them.
  String csvTable(ReportScope scope, ReportTemplateModel template) {
    final date = DateFormat('yyyy-MM-dd');
    final time = DateFormat('HH:mm');
    final rows = <List<Object>>[
      ['Datum', 'Začátek', 'Konec', 'Projekt', 'Úkol', 'Hodiny', if (template.showRates) 'Sazba', if (template.showAmounts) 'Částka', if (template.showNotes) 'Poznámka'],
    ];
    for (final entry in _entries(scope)) {
      final project = projectOf(entry.projectId);
      final hours = entry.actualDurationSeconds / 3600;
      final rate = project?.hourlyRate ?? 0;
      rows.add([
        date.format(entry.startTime),
        time.format(entry.startTime),
        entry.endTime == null ? '' : time.format(entry.endTime!),
        project?.name ?? entry.projectId,
        _taskName(entry, template.mergeRules),
        hours.toStringAsFixed(2),
        if (template.showRates) rate.toStringAsFixed(2),
        if (template.showAmounts) (entry.isBillable ? hours * rate : 0).toStringAsFixed(2),
        if (template.showNotes) entry.notes,
      ]);
    }
    return const CsvEncoder(fieldDelimiter: ';').convert(rows);
  }
}
