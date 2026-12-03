import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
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
import 'package:timer_counter/presentation/blocs/billing/billing_bloc.dart';
import 'package:timer_counter/presentation/blocs/billing/billing_event.dart';
import 'package:timer_counter/presentation/blocs/billing/billing_state.dart';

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
    tempDir = await Directory.systemTemp.createTemp('billing_bloc_test');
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

  BillingBloc build() => BillingBloc(archive: archive, invoices: invoices, versions: versions, templates: templates);

  blocTest<BillingBloc, BillingState>(
    'issuing a draft shows busy, then the issued invoice with its first version',
    build: build,
    act: (bloc) async {
      bloc.add(const LoadBilling());
      await Future<void>.delayed(Duration.zero);
      bloc.add(IssueInvoice(draft()));
    },
    wait: const Duration(milliseconds: 200),
    skip: 1,
    expect: () => [
      isA<BillingLoaded>().having((s) => s.busy, 'busy', isTrue),
      isA<BillingLoaded>()
          .having((s) => s.busy, 'busy', isFalse)
          .having((s) => s.lastSaved?.isIssued, 'issued', isTrue)
          .having((s) => s.versionsOf('i1').map((v) => v.version), 'versions', [1])
          .having((s) => s.error, 'error', isNull),
    ],
  );

  blocTest<BillingBloc, BillingState>(
    'deleting an issued invoice is refused with an error and the invoice stays',
    build: build,
    setUp: () async => invoices.add(draft().copyWith(status: InvoiceStatus.issued, invoiceNumber: 5)),
    act: (bloc) => bloc.add(DeleteInvoiceDraft(draft())),
    wait: const Duration(milliseconds: 100),
    expect: () => [
      isA<BillingLoaded>().having((s) => s.busy, 'busy', isTrue),
      isA<BillingLoaded>().having((s) => s.error, 'error', isNotNull).having((s) => s.invoices.single.invoiceNumber, 'kept', 5),
    ],
  );

  blocTest<BillingBloc, BillingState>(
    'the company filter narrows the visible invoices; templates are archived, not removed',
    build: build,
    setUp: () async {
      await invoices.add(draft());
      await invoices.add(draft(id: 'i2').copyWith(clientId: 'c2'));
    },
    act: (bloc) async {
      bloc.add(const FilterBillingByClient('c2'));
      await Future<void>.delayed(Duration.zero);
      bloc.add(ArchiveReportTemplate(csvTemplate));
    },
    wait: const Duration(milliseconds: 100),
    expect: () => [
      isA<BillingLoaded>().having((s) => s.visibleInvoices.map((i) => i.id), 'visible', ['i2']),
      isA<BillingLoaded>()
          .having((s) => s.activeTemplates, 'active', isEmpty)
          .having((s) => s.templates.single.isArchived, 'archived', isTrue)
          .having((s) => s.filterClientId, 'filter kept', 'c2'),
    ],
  );
}
