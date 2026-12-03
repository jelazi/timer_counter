import 'package:flutter_test/flutter_test.dart';
import 'package:timer_counter/core/services/report_generator.dart';
import 'package:timer_counter/core/services/summary_report_pdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pdf = SummaryReportPdf();
  final scope = ReportScope(start: DateTime(2026, 11), end: DateTime(2026, 11, 30), projectIds: const ['project'], companyName: 'Žluťoučká firma');
  const projects = [
    ProjectTotal(projectId: 'project', projectName: 'Vývoj', minutes: 125, hourlyRate: 1200, amount: 2500),
    ProjectTotal(projectId: 'support', projectName: 'Podpora', minutes: 35, hourlyRate: 600, amount: 350),
  ];

  test('task summary renders a PDF with the bundled fonts', () async {
    final bytes = await pdf.tasks(title: 'Souhrn podle úkolů', scope: scope, rows: const [TaskTotal('Řešení požadavků', 125), TaskTotal('Porada', 35)]);
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });

  for (final showAmounts in [false, true]) {
    for (final showRates in [false, true]) {
      test('project summary renders a PDF (amounts: $showAmounts, rates: $showRates)', () async {
        final bytes = await pdf.projects(title: 'Souhrn podle projektů', scope: scope, rows: projects, showAmounts: showAmounts, showRates: showRates);
        expect(String.fromCharCodes(bytes.take(4)), '%PDF');
      });
    }
  }
}
