import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:timer_counter/core/services/billing_defaults.dart';
import 'package:timer_counter/core/services/invoice_archive_service.dart';
import 'package:timer_counter/core/services/pdf_report_service.dart';
import 'package:timer_counter/core/services/report_generator.dart';
import 'package:timer_counter/data/models/client_model.dart';
import 'package:timer_counter/data/models/invoice_version_model.dart';
import 'package:timer_counter/data/models/project_model.dart';
import 'package:timer_counter/data/models/report_template_model.dart';
import 'package:timer_counter/data/models/standalone_invoice_model.dart';
import 'package:timer_counter/data/models/task_model.dart';
import 'package:timer_counter/data/models/time_entry_model.dart';
import 'package:timer_counter/data/repositories/client_repository.dart';
import 'package:timer_counter/data/repositories/invoice_version_repository.dart';
import 'package:timer_counter/data/repositories/project_repository.dart';
import 'package:timer_counter/data/repositories/report_template_repository.dart';
import 'package:timer_counter/data/repositories/settings_repository.dart';
import 'package:timer_counter/data/repositories/standalone_invoice_repository.dart';
import 'package:timer_counter/data/repositories/task_repository.dart';
import 'package:timer_counter/data/repositories/time_entry_repository.dart';

void main() {
  late Directory tempDir;
  late Directory archiveDir;
  late StandaloneInvoiceRepository invoices;
  late InvoiceVersionRepository versions;
  late ReportTemplateRepository templates;
  late ClientRepository clients;
  late InvoiceArchiveService archive;

  final medutech = ClientModel(id: 'c1', name: 'Medutech s.r.o.', createdAt: DateTime(2026, 1, 1));
  final project = ProjectModel(id: 'p1', name: 'Artemis', colorValue: 0, hourlyRate: 500, createdAt: DateTime(2026, 1, 1));
  final task = TaskModel(id: 't1', projectId: 'p1', name: 'Vývoj', colorValue: 0, createdAt: DateTime(2026, 1, 1));
  final entries = [
    TimeEntryModel(
      id: 'e1',
      projectId: 'p1',
      taskId: 't1',
      startTime: DateTime(2026, 11, 3, 9),
      endTime: DateTime(2026, 11, 3, 11),
      durationSeconds: 7200,
      notes: 'API',
      createdAt: DateTime(2026, 11, 3),
    ),
    TimeEntryModel(
      id: 'e2',
      projectId: 'p2',
      taskId: 't1',
      startTime: DateTime(2026, 11, 4, 9),
      endTime: DateTime(2026, 11, 4, 10),
      durationSeconds: 3600,
      createdAt: DateTime(2026, 11, 4),
    ),
  ];
  final csvTemplate = ReportTemplateModel(
    id: 'csv',
    name: 'Tabulka',
    typeName: ReportType.csvTable.name,
    filenamePattern: 'vykaz_{firma}_{month}_{year}',
    showAmounts: true,
    showNotes: true,
    createdAt: DateTime(2026, 1, 1),
  );

  StandaloneInvoiceModel draft({String id = 'i1'}) => StandaloneInvoiceModel(
    id: id,
    invoiceNumber: 0,
    issueDate: DateTime(2026, 12, 1),
    dueDate: DateTime(2026, 12, 15),
    taxDate: DateTime(2026, 11, 30),
    customerJson: const {'name': 'Medutech s.r.o.'},
    lineItems: const [InvoiceLineItem(description: 'Vývoj', quantity: 2, unit: 'hod', unitPrice: 500)],
    createdAt: DateTime(2026, 12, 1),
    updatedAt: DateTime(2026, 12, 1),
    clientId: 'c1',
    sourceProjectIds: const ['p1'],
    periodStart: DateTime(2026, 11, 1),
    periodEnd: DateTime(2026, 11, 30, 23, 59, 59),
    attachmentTemplateIds: const ['csv'],
    statusName: InvoiceStatus.draft.name,
  );

  setUpAll(() {
    Hive.registerAdapter(ClientModelAdapter());
    Hive.registerAdapter(InvoiceLineItemAdapter());
    Hive.registerAdapter(StandaloneInvoiceModelAdapter());
    Hive.registerAdapter(InvoiceVersionModelAdapter());
    Hive.registerAdapter(ReportTemplateModelAdapter());
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('invoice_archive_test');
    archiveDir = Directory('${tempDir.path}/archive');
    Hive.init(tempDir.path);
    invoices = StandaloneInvoiceRepository();
    versions = InvoiceVersionRepository();
    templates = ReportTemplateRepository();
    clients = ClientRepository();
    final settings = SettingsRepository();
    for (final init in [invoices.init, versions.init, templates.init, clients.init, settings.init]) {
      await init();
    }
    await clients.add(medutech);
    await templates.add(csvTemplate);
    final pdf = PdfReportService(timeEntryRepo: TimeEntryRepository(), projectRepo: ProjectRepository(), taskRepo: TaskRepository());
    archive = InvoiceArchiveService(
      invoices: invoices,
      versions: versions,
      templates: templates,
      clients: clients,
      generator: ReportGenerator(
        pdf: pdf,
        entriesBetween: (start, end) => entries.where((e) => !e.startTime.isBefore(start) && !e.startTime.isAfter(end)).toList(),
        projectOf: (id) => id == 'p1' ? project : null,
        taskOf: (id) => id == 't1' ? task : null,
      ),
      renderInvoicePdf: (invoice) async => Uint8List.fromList(utf8.encode('invoice ${invoice.invoiceNumber} v${invoice.currentVersion}')),
      invoiceFilenamePattern: () => 'faktura_{month}_{year}',
      archiveRoot: () async => archiveDir.path,
      sync: () => null,
      now: () => DateTime(2026, 12, 2, 10),
    );
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await Hive.close();
    if (tempDir.existsSync()) await tempDir.delete(recursive: true);
  });

  group('drafts', () {
    test('a draft has no number and no version and can be deleted', () async {
      final saved = await archive.saveDraft(draft().copyWith(invoiceNumber: 99));

      expect(saved.isDraft, isTrue);
      expect(saved.invoiceNumber, 0);
      expect(versions.getAll(), isEmpty);

      await archive.deleteDraft(saved);
      expect(invoices.getById('i1'), isNull);
    });

    test('an issued invoice can neither be deleted nor turned back into a draft', () async {
      final issued = await archive.issue(draft());

      expect(() => archive.deleteDraft(issued), throwsStateError);
      expect(() => archive.saveDraft(issued), throwsStateError);
    });
  });

  group('issuing', () {
    test('the first issue takes the next number after the highest one and the settings counter', () async {
      await invoices.add(draft(id: 'old').copyWith(status: InvoiceStatus.issued, invoiceNumber: 10));
      await invoices.setInvoiceNumberCounter(12);

      final issued = await archive.issue(draft());

      expect(issued.invoiceNumber, 13);
      expect(issued.isIssued, isTrue);
      expect(issued.currentVersion, 1);
      expect(invoices.getCurrentInvoiceNumber(), 13);
    });

    test('a gap left by a cancelled invoice is not filled', () async {
      final first = await archive.issue(draft(id: 'a'));
      await archive.cancel(first);

      final second = await archive.issue(draft(id: 'b'));

      expect(second.invoiceNumber, first.invoiceNumber + 1);
    });

    test('version 1 archives the invoice PDF and the attachments in the company/year/number/v1 folder', () async {
      final issued = await archive.issue(draft());
      final version = versions.latestOf('i1')!;

      expect(version.version, 1);
      expect(version.fileNames, ['faktura_listopad_2026.pdf', 'vykaz_Medutech_s.r.o._listopad_2026.csv']);
      expect(version.localDir, endsWith('Medutech_s.r.o.${Platform.pathSeparator}2026${Platform.pathSeparator}${issued.invoiceNumberFormatted}${Platform.pathSeparator}v1'));
      expect(File('${version.localDir}/faktura_listopad_2026.pdf').readAsStringSync(), 'invoice ${issued.invoiceNumber} v1');
      final csv = File('${version.localDir}/vykaz_Medutech_s.r.o._listopad_2026.csv').readAsStringSync();
      expect(csv, contains('Artemis'));
      expect(csv, contains('1000.00'));
      expect(csv, contains('API'));
      expect(csv, isNot(contains('2026-11-04')), reason: 'only the invoiced projects');
    });

    test('a correction adds a version and keeps the number and the customer whatever the edit carries', () async {
      final issued = await archive.issue(draft());

      final corrected = await archive.issue(
        issued.copyWith(invoiceNumber: 777, clientId: 'other', customerJson: const {'name': 'Jiná firma'}, notes: 'opraveno'),
        note: 'oprava sazby',
      );

      expect(corrected.invoiceNumber, issued.invoiceNumber);
      expect(corrected.clientId, 'c1');
      expect(corrected.customerJson['name'], 'Medutech s.r.o.');
      expect(corrected.currentVersion, 2);
      expect(corrected.notes, 'opraveno');
      final all = versions.getByInvoice('i1');
      expect(all.map((v) => v.version), [1, 2]);
      expect(all.last.note, 'oprava sazby');
      expect(all.first.invoiceJson['notes'], '', reason: 'the first version stays as it was');
      expect(Directory(all.first.localDir).existsSync(), isTrue);
      expect(all.first.localDir, isNot(all.last.localDir));
    });
  });

  group('cancelling', () {
    test('a cancelled invoice keeps its number and versions, records a version and cannot be changed', () async {
      final issued = await archive.issue(draft());

      final cancelled = await archive.cancel(issued, note: 'storno');

      expect(cancelled.isCancelled, isTrue);
      expect(cancelled.invoiceNumber, issued.invoiceNumber);
      expect(versions.getByInvoice('i1').map((v) => v.version), [1, 2]);
      expect(versions.latestOf('i1')!.note, 'storno');
      expect(() => archive.issue(cancelled), throwsStateError);
    });

    test('a draft cannot be cancelled', () async {
      final saved = await archive.saveDraft(draft());

      expect(() => archive.cancel(saved), throwsStateError);
    });
  });

  group('wizard defaults', () {
    test('a company starts from its latest invoice and the previous month', () async {
      final older = draft(id: 'old').copyWith(status: InvoiceStatus.issued, issueDate: DateTime(2026, 10, 1), sourceProjectIds: const ['p0']);
      final latest = draft(id: 'new').copyWith(status: InvoiceStatus.issued, issueDate: DateTime(2026, 11, 1), dueDate: DateTime(2026, 11, 22));

      final defaults = invoiceDefaultsFor(medutech, [older, latest], DateTime(2027, 1, 10));

      expect(defaults.periodStart, DateTime(2026, 12, 1));
      expect(defaults.periodEnd, DateTime(2026, 12, 31, 23, 59, 59));
      expect(defaults.projectIds, ['p1']);
      expect(defaults.attachmentTemplateIds, ['csv']);
      expect(defaults.dueDays, 21);
      expect(defaults.previous?.id, 'new');
    });

    test("the company's own default attachments win; a first invoice has no previous one", () {
      final defaults = invoiceDefaultsFor(medutech.copyWith(defaultTemplateIds: const ['x']), const [], DateTime(2026, 12, 3));

      expect(defaults.attachmentTemplateIds, ['x']);
      expect(defaults.projectIds, isEmpty);
      expect(defaults.previous, isNull);
      expect(defaults.dueDays, 14);
    });

    test('seeded templates go to companies that were invoiced and have no defaults yet', () {
      final updated = clientsWithSeededDefaults([medutech, ClientModel(id: 'c2', name: 'Nová', createdAt: DateTime(2026, 1, 1))], [draft()]);

      expect(updated.single.id, 'c1');
      expect(updated.single.defaultTemplateIds, [dailyTemplateId, overheadTemplateId]);
    });
  });

  group('templates and versions as data', () {
    test('survive JSON; an unknown report type reads as the daily detail', () {
      final version = InvoiceVersionModel(
        id: 'v',
        invoiceId: 'i',
        version: 3,
        createdAt: DateTime(2026, 12, 1),
        note: 'n',
        invoiceJson: const {'a': 1},
        fileNames: const ['f.pdf'],
      );

      expect(ReportTemplateModel.fromJson(csvTemplate.toJson()), csvTemplate);
      expect(InvoiceVersionModel.fromJson(version.toJson()), version);
      expect(ReportTemplateModel.fromJson({...csvTemplate.toJson(), 'type': 'future'}).type, ReportType.dailyDetail);
    });

    test('an invoice from before statuses existed reads as issued', () {
      final json = draft().toJson()
        ..remove('status')
        ..remove('currentVersion');

      expect(StandaloneInvoiceModel.fromJson(json).isIssued, isTrue);
    });

    test('file names keep only characters every platform accepts', () {
      expect(ReportGenerator.safeFileName('Firma: A/B "test"'), 'Firma-_A-B_-test-');
    });
  });
}
