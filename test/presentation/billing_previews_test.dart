import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:timer_counter/core/services/invoice_archive_service.dart';
import 'package:timer_counter/core/services/pocketbase_sync_service.dart';
import 'package:timer_counter/core/services/report_generator.dart';
import 'package:timer_counter/core/utils/platform_utils.dart';
import 'package:timer_counter/data/models/client_model.dart';
import 'package:timer_counter/data/models/invoice_version_model.dart';
import 'package:timer_counter/data/models/report_template_model.dart';
import 'package:timer_counter/data/models/standalone_invoice_model.dart';
import 'package:timer_counter/data/repositories/project_repository.dart';
import 'package:timer_counter/presentation/blocs/billing/billing_bloc.dart';
import 'package:timer_counter/presentation/blocs/billing/billing_event.dart';
import 'package:timer_counter/presentation/blocs/billing/billing_state.dart';
import 'package:timer_counter/presentation/blocs/client/client_bloc.dart';
import 'package:timer_counter/presentation/blocs/client/client_event.dart';
import 'package:timer_counter/presentation/blocs/client/client_state.dart';
import 'package:timer_counter/presentation/screens/billing_screen.dart';
import 'package:timer_counter/presentation/screens/invoice_detail_screen.dart';
import 'package:timer_counter/presentation/widgets/billing_files.dart';

class _BillingBloc extends MockBloc<BillingEvent, BillingState> implements BillingBloc {}

class _ClientBloc extends MockBloc<ClientEvent, ClientState> implements ClientBloc {}

class _ProjectRepository extends Mock implements ProjectRepository {}

class _Archive extends Mock implements InvoiceArchiveService {}

class _Sync extends Mock implements PocketBaseSyncService {}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/shared_preferences'),
      (call) async => call.method == 'getAll' ? <String, Object>{} : true,
    );
    await EasyLocalization.ensureInitialized();
    await initializeDateFormatting('cs');
  });

  testWidgets('previews legacy invoices and reports and views archived invoice files', (tester) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final date = DateTime(2026, 12, 3);
    final company = ClientModel(id: 'company', name: 'Alfa s.r.o.', createdAt: date, defaultTemplateIds: const ['daily', 'overhead']);
    final legacy = StandaloneInvoiceModel(
      id: 'legacy',
      invoiceNumber: 3,
      clientId: company.id,
      customerJson: company.toInvoiceParty().toJson(),
      sourceProjectIds: const ['project'],
      issueDate: date,
      dueDate: date,
      taxDate: DateTime(2026, 11, 30),
      createdAt: date,
      updatedAt: date,
    );
    final cancelled = legacy.copyWith(id: 'cancelled', invoiceNumber: 10, status: InvoiceStatus.cancelled, currentVersion: 3);
    final original = InvoiceVersionModel(id: 'v1', invoiceId: cancelled.id, version: 1, createdAt: date, fileNames: const ['original.pdf']);
    final correction = InvoiceVersionModel(id: 'v2', invoiceId: cancelled.id, version: 2, createdAt: date, fileNames: const ['invoice.pdf', 'report.pdf']);
    final cancellation = InvoiceVersionModel(id: 'v3', invoiceId: cancelled.id, version: 3, createdAt: date, invoiceJson: cancelled.toJson());
    ReportTemplateModel template(String id, String name) => ReportTemplateModel(id: id, name: name, typeName: ReportType.dailyDetail.name, filenamePattern: id, createdAt: date);
    final state = BillingLoaded(
      invoices: [legacy, cancelled],
      versions: [cancellation, correction, original],
      templates: [template('daily', 'Výkaz po dnech'), template('overhead', 'Výkaz režie'), template('extra', 'Další report')],
    );

    final billing = _BillingBloc();
    final clientBloc = _ClientBloc();
    final projects = _ProjectRepository();
    final archive = _Archive();
    final sync = _Sync();
    final updates = StreamController<BillingState>.broadcast();
    addTearDown(updates.close);
    whenListen(billing, updates.stream, initialState: state);
    final archiveEvent = IssueInvoice(legacy.copyWith(attachmentTemplateIds: ['daily', 'overhead']), note: 'Archivace původní faktury');
    when(() => clientBloc.state).thenReturn(ClientLoaded(clients: [company], links: const []));
    when(() => projects.getById('project')).thenReturn(null);
    final render = Completer<List<GeneratedFile>>();
    when(() => archive.renderFiles(legacy)).thenAnswer((_) => render.future);
    final dailyReport = legacy.copyWith(attachmentTemplateIds: ['daily']);
    when(() => archive.renderFiles(dailyReport)).thenAnswer((_) async => [GeneratedFile('invoice.pdf', Uint8List(0))]);
    when(() => sync.downloadInvoiceVersionFile(correction, 'invoice.pdf')).thenAnswer((_) async => null);

    await tester.pumpWidget(
      EasyLocalization(
        supportedLocales: const [Locale('cs')],
        path: 'assets/translations',
        startLocale: const Locale('cs'),
        saveLocale: false,
        child: MultiProvider(
          providers: [
            BlocProvider<BillingBloc>.value(value: billing),
            BlocProvider<ClientBloc>.value(value: clientBloc),
            Provider<ProjectRepository>.value(value: projects),
            Provider<InvoiceArchiveService>.value(value: archive),
            Provider<PocketBaseSyncService?>.value(value: sync),
          ],
          child: Builder(
            builder: (context) =>
                MaterialApp(locale: context.locale, supportedLocales: context.supportedLocales, localizationsDelegates: context.localizationDelegates, home: const BillingScreen()),
          ),
        ),
      ),
    );
    final legacyRow = find.widgetWithText(ListTile, '2026-00003');
    for (var attempt = 0; attempt < 50 && legacyRow.evaluate().isEmpty; attempt++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    Finder eyeIn(Finder parent) => find.descendant(of: parent, matching: find.byIcon(Icons.visibility_outlined));
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    void hideError() => tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).hideCurrentSnackBar();

    expect(eyeIn(legacyRow), findsOneWidget);
    expect(find.byTooltip('Zobrazit fakturu'), findsNWidgets(2));
    await tester.tap(eyeIn(legacyRow));
    await tester.pump();
    expect(find.descendant(of: legacyRow, matching: find.byType(CircularProgressIndicator)), findsOneWidget);
    render.completeError(StateError('Missing font'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.byType(BillingScreen), findsOneWidget);
    expect(find.byType(InvoiceDetailScreen), findsNothing);
    verify(() => archive.renderFiles(legacy)).called(1);
    verifyNever(() => billing.add(archiveEvent));
    hideError();

    await tap(find.text('2026-00003'));
    expect(find.byTooltip('Zobrazit fakturu'), findsOneWidget);
    expect(find.text('Reporty'), findsOneWidget);
    final dailyEye = eyeIn(find.widgetWithText(ListTile, 'Výkaz po dnech'));
    expect(dailyEye, findsOneWidget);
    expect(eyeIn(find.widgetWithText(ListTile, 'Výkaz režie')), findsOneWidget);
    expect(find.text('Další report'), findsNothing);
    await tap(dailyEye);
    verify(() => archive.renderFiles(dailyReport)).called(1);
    expect(find.byType(SnackBar), findsOneWidget);
    hideError();

    if (PlatformUtils.isDesktop) {
      await tap(find.widgetWithText(OutlinedButton, 'Uložit do archivu'));
      expect(find.textContaining('verze 1'), findsOneWidget);
      verifyNever(() => billing.add(archiveEvent));
      await tester.tap(find.widgetWithText(FilledButton, 'Uložit do archivu'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      verify(() => billing.add(archiveEvent)).called(1);
      final saved = archiveEvent.invoice.copyWith(currentVersion: 1);
      updates.add(
        state.copyWith(
          invoices: [saved, cancelled],
          lastSaved: () => saved,
          versions: [
            ...state.versions,
            InvoiceVersionModel(id: 'legacy-v1', invoiceId: saved.id, version: 1, createdAt: date, fileNames: const ['legacy.pdf']),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Uložit do archivu'), findsNothing);
      expect(find.text('Reporty'), findsNothing);
      expect(eyeIn(find.widgetWithText(BillingVersionFileTile, 'legacy.pdf')), findsOneWidget);
    } else {
      expect(find.text('Uložit do archivu'), findsNothing);
    }
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    final cancelledRow = find.widgetWithText(ListTile, '2026-00010');
    await tap(eyeIn(cancelledRow));
    verify(() => sync.downloadInvoiceVersionFile(correction, 'invoice.pdf')).called(1);
    verifyNoMoreInteractions(archive);
    expect(find.byType(SnackBar), findsOneWidget);
    hideError();
    await tap(find.text('2026-00010'));
    expect(find.text('Reporty'), findsNothing);
    expect(find.byTooltip('Zobrazit soubor'), findsNWidgets(3));
    for (final name in ['original.pdf', 'invoice.pdf', 'report.pdf']) {
      expect(eyeIn(find.widgetWithText(BillingVersionFileTile, name)), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
