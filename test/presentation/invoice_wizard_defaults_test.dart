import 'package:bloc_test/bloc_test.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:timer_counter/data/models/client_model.dart';
import 'package:timer_counter/data/models/project_client_model.dart';
import 'package:timer_counter/data/models/project_model.dart';
import 'package:timer_counter/data/models/standalone_invoice_model.dart';
import 'package:timer_counter/data/models/supplier_profile.dart';
import 'package:timer_counter/data/repositories/project_client_repository.dart';
import 'package:timer_counter/data/repositories/project_repository.dart';
import 'package:timer_counter/data/repositories/settings_repository.dart';
import 'package:timer_counter/data/repositories/task_repository.dart';
import 'package:timer_counter/data/repositories/time_entry_repository.dart';
import 'package:timer_counter/presentation/blocs/billing/billing_bloc.dart';
import 'package:timer_counter/presentation/blocs/billing/billing_event.dart';
import 'package:timer_counter/presentation/blocs/billing/billing_state.dart';
import 'package:timer_counter/presentation/blocs/client/client_bloc.dart';
import 'package:timer_counter/presentation/blocs/client/client_event.dart';
import 'package:timer_counter/presentation/blocs/client/client_state.dart';
import 'package:timer_counter/presentation/screens/invoice_wizard_screen.dart';

class _BillingBloc extends MockBloc<BillingEvent, BillingState> implements BillingBloc {}

class _ClientBloc extends MockBloc<ClientEvent, ClientState> implements ClientBloc {}

class _ProjectRepository extends Mock implements ProjectRepository {}

class _ProjectClientRepository extends Mock implements ProjectClientRepository {}

class _SettingsRepository extends Mock implements SettingsRepository {}

class _TimeEntryRepository extends Mock implements TimeEntryRepository {}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/shared_preferences'),
      (call) async => call.method == 'getAll' ? <String, Object>{} : true,
    );
    await EasyLocalization.ensureInitialized();
    await initializeDateFormatting('cs');
    registerFallbackValue(DateTime(2000));
  });

  testWidgets('uses the previous invoice selection and offers other main-company projects', (tester) async {
    final date = DateTime(2026, 10, 4);
    final alpha = ClientModel(id: 'alpha', name: 'Alfa s.r.o.', createdAt: date);
    final beta = ClientModel(id: 'beta', name: 'Beta s.r.o.', createdAt: date);
    final previous = ProjectModel(id: 'previous', name: 'Předchozí projekt', colorValue: 0xFF1976D2, createdAt: date);
    final additional = ProjectModel(id: 'additional', name: 'Další projekt firmy', colorValue: 0xFF1976D2, createdAt: date);
    final external = ProjectModel(id: 'external', name: 'Projekt druhé firmy', colorValue: 0xFF388E3C, createdAt: date);
    final projects = [previous, additional, external];
    final clientState = ClientLoaded(
      clients: [alpha, beta],
      links: [
        ProjectClientModel(id: '1', projectId: previous.id, clientId: alpha.id, createdAt: date),
        ProjectClientModel(id: '2', projectId: additional.id, clientId: alpha.id, createdAt: date),
        ProjectClientModel(id: '3', projectId: external.id, clientId: beta.id, createdAt: date),
        ProjectClientModel(id: '4', projectId: external.id, clientId: alpha.id, createdAt: date, position: 1),
      ],
    );
    final billingState = BillingLoaded(
      invoices: [
        StandaloneInvoiceModel(
          id: 'last-invoice',
          invoiceNumber: 14,
          clientId: alpha.id,
          invoiceType: 'time_based',
          sourceProjectIds: [previous.id],
          issueDate: date,
          dueDate: DateTime(2026, 10, 25),
          taxDate: DateTime(2026, 9, 30),
          createdAt: date,
          updatedAt: date,
        ),
      ],
      versions: const [],
      templates: const [],
    );

    final billing = _BillingBloc();
    final clients = _ClientBloc();
    final projectRepo = _ProjectRepository();
    final links = _ProjectClientRepository();
    final settings = _SettingsRepository();
    final entries = _TimeEntryRepository();
    when(() => billing.state).thenReturn(billingState);
    when(() => clients.state).thenReturn(clientState);
    when(projectRepo.getAll).thenReturn(projects);
    when(() => projectRepo.getById(any())).thenAnswer((invocation) => projects.singleWhere((project) => project.id == invocation.positionalArguments.single));
    when(() => entries.getByDateRange(any(), any())).thenReturn([]);
    when(settings.getEffectiveSupplierProfile).thenReturn(SupplierProfile(updatedAt: date));

    await tester.pumpWidget(
      EasyLocalization(
        supportedLocales: const [Locale('cs')],
        path: 'assets/translations',
        startLocale: const Locale('cs'),
        saveLocale: false,
        child: Builder(
          builder: (context) => MaterialApp(
            locale: context.locale,
            supportedLocales: context.supportedLocales,
            localizationsDelegates: context.localizationDelegates,
            home: MultiProvider(
              providers: [
                BlocProvider<BillingBloc>.value(value: billing),
                BlocProvider<ClientBloc>.value(value: clients),
                Provider<ProjectRepository>.value(value: projectRepo),
                Provider<ProjectClientRepository>.value(value: links),
                Provider<SettingsRepository>.value(value: settings),
                Provider<TimeEntryRepository>.value(value: entries),
                Provider<TaskRepository>.value(value: TaskRepository()),
              ],
              child: const InvoiceWizardScreen(),
            ),
          ),
        ),
      ),
    );
    final company = find.widgetWithText(ChoiceChip, alpha.name);
    for (var attempt = 0; attempt < 50 && company.evaluate().isEmpty; attempt++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    final next = find.widgetWithText(FilledButton, 'Pokračovat');
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    await tap(company);
    await tap(next);
    expect(find.text('Období'), findsOneWidget);
    final now = DateTime.now();
    expect(find.text(DateFormat('LLLL yyyy', 'cs').format(DateTime(now.year, now.month - 1))), findsOneWidget);
    await tap(next);

    Finder project(String id) => find.byWidgetPredicate((widget) => widget is CheckboxListTile && widget.key == ValueKey(id));
    expect(tester.widget<CheckboxListTile>(project(previous.id)).value, isTrue);
    expect(tester.widget<CheckboxListTile>(project(additional.id)).value, isFalse);
    expect(project(external.id), findsNothing);

    await tap(find.text('Přidat jiný projekt'));
    await tap(find.text(external.name));
    expect(tester.widget<CheckboxListTile>(project(external.id)).value, isTrue);
    expect(tester.takeException(), isNull);
  });
}
