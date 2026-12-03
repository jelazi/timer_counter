import 'dart:ui' show Locale;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../utils/time_formatter.dart';
import 'report_generator.dart';

class SummaryReportPdf {
  final Locale locale;

  const SummaryReportPdf({this.locale = const Locale('cs')});

  Future<Uint8List> tasks({required String title, required ReportScope scope, required List<TaskTotal> rows}) async {
    final labels = await _labels();
    return _render(
      title: title,
      scope: scope,
      headers: [labels['task']!, labels['hours']!],
      rows: [
        for (final row in rows) [row.taskName, _hours(row.minutes)],
      ],
      total: [labels['total']!, _hours(rows.fold(0, (sum, row) => sum + row.minutes))],
    );
  }

  Future<Uint8List> projects({required String title, required ReportScope scope, required List<ProjectTotal> rows, required bool showAmounts, required bool showRates}) async {
    final labels = await _labels();
    final currency = NumberFormat.currency(locale: locale.languageCode, name: 'CZK', symbol: 'CZK', decimalDigits: 2);
    return _render(
      title: title,
      scope: scope,
      headers: [labels['project']!, labels['hours']!, if (showRates) labels['rate']!, if (showAmounts) labels['amount']!],
      rows: [
        for (final row in rows)
          [row.projectName, _hours(row.minutes), if (showRates) currency.format(row.hourlyRate), if (showAmounts) currency.format(row.amount)],
      ],
      total: [
        labels['total']!,
        _hours(rows.fold(0, (sum, row) => sum + row.minutes)),
        if (showRates) '',
        if (showAmounts) currency.format(rows.fold<double>(0, (sum, row) => sum + row.amount)),
      ],
    );
  }

  String _hours(int minutes) => TimeFormatter.formatDuration(minutes * 60, showSeconds: false);

  Future<Map<String, String>> _labels() async {
    final translations = await const RootBundleAssetLoader().load('assets/translations', Locale(locale.languageCode));
    return Map<String, String>.from(translations!['report_generator']['pdf'] as Map);
  }

  Future<Uint8List> _render({required String title, required ReportScope scope, required List<String> headers, required List<List<String>> rows, required List<String> total}) async {
    final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Regular.ttf'));
    final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Bold.ttf'));
    String date(DateTime d) => '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
    final period = '${date(scope.start)} – ${date(scope.end)}';
    final pdf = pw.Document(title: title);
    const headerColor = PdfColor.fromInt(0xFF4472C4);
    const totalColor = PdfColor.fromInt(0xFFE2EFDA);
    const alternateColor = PdfColor.fromInt(0xFFF2F2F2);
    const borderColor = PdfColor.fromInt(0xFFD9E1F2);
    final numberAlignments = {for (var index = 1; index < headers.length; index++) index: pw.Alignment.centerRight};

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        maxPages: rows.length + 1,
        margin: const pw.EdgeInsets.symmetric(horizontal: PdfPageFormat.cm, vertical: 1.5 * PdfPageFormat.cm),
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        header: (_) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 12),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(title, style: pw.TextStyle(font: bold, fontSize: 16, color: const PdfColor.fromInt(0xFF333333))),
              if (scope.companyName.isNotEmpty) pw.Text(scope.companyName, style: const pw.TextStyle(fontSize: 11)),
              pw.Text(period, style: const pw.TextStyle(fontSize: 10)),
            ],
          ),
        ),
        build: (_) => [
          pw.TableHelper.fromTextArray(
            headers: headers,
            data: [...rows, total],
            columnWidths: {0: const pw.FlexColumnWidth(), for (var index = 1; index < headers.length; index++) index: const pw.FixedColumnWidth(98)},
            border: pw.TableBorder.all(color: borderColor, width: 0.5),
            headerDecoration: const pw.BoxDecoration(color: headerColor),
            headerAlignment: pw.Alignment.centerLeft,
            headerStyle: pw.TextStyle(font: bold, fontSize: 10, color: PdfColors.white),
            cellAlignments: numberAlignments,
            rowDecoration: const pw.BoxDecoration(color: PdfColors.white),
            oddRowDecoration: const pw.BoxDecoration(color: alternateColor),
            textStyleBuilder: (_, _, rowIndex) => pw.TextStyle(font: rowIndex == rows.length + 1 ? bold : regular, fontSize: 10),
            cellDecoration: (_, _, rowIndex) => rowIndex == rows.length + 1 ? const pw.BoxDecoration(color: totalColor) : const pw.BoxDecoration(),
          ),
        ],
      ),
    );
    return pdf.save();
  }
}
