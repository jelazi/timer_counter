import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timer_counter/core/utils/company_directory.dart';
import 'package:timer_counter/data/models/client_model.dart';
import 'package:timer_counter/data/models/monthly_hours_target_model.dart';
import 'package:timer_counter/data/models/project_client_model.dart';
import 'package:timer_counter/data/models/project_model.dart';
import 'package:timer_counter/presentation/widgets/monthly_target_dialog.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/shared_preferences'),
      (call) async => call.method == 'getAll' ? <String, Object>{} : true,
    );
    await EasyLocalization.ensureInitialized();
  });

  testWidgets('saving a company target defaults its name and leaves project IDs empty', (tester) async {
    final createdAt = DateTime(2026, 12, 3);
    final client = ClientModel(id: 'acme', name: 'Acme', createdAt: createdAt);
    final archivedClient = ClientModel(id: 'old', name: 'Archived company', createdAt: createdAt, isArchived: true);
    final project = ProjectModel(id: 'website', name: 'Website', colorValue: 0xFF1E88E5, createdAt: createdAt);
    final clients = [client, archivedClient];
    final companies = CompanyDirectory(clients, [ProjectClientModel(id: 'link', projectId: project.id, clientId: client.id, createdAt: createdAt)]);
    MonthlyHoursTargetModel? result;

    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      EasyLocalization(
        supportedLocales: const [Locale('cs')],
        path: 'assets/translations',
        startLocale: const Locale('cs'),
        saveLocale: false,
        child: Builder(
          builder: (context) => MaterialApp(
            localizationsDelegates: context.localizationDelegates,
            supportedLocales: context.supportedLocales,
            locale: context.locale,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    result = await showDialog<MonthlyHoursTargetModel>(
                      context: context,
                      builder: (_) => MonthlyTargetDialog(companies: companies, clients: clients, projects: [project]),
                    );
                  },
                  child: const Text('Open editor'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final openEditor = find.text('Open editor');
    for (var i = 0; i < 50 && openEditor.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await tester.tap(openEditor);
    await tester.pumpAndSettle();

    final hours = find.widgetWithText(TextFormField, 'Cílové hodiny');
    await tester.ensureVisible(hours);
    await tester.enterText(hours, '45,5');
    final save = find.widgetWithText(FilledButton, 'Uložit');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Vyberte firmu'), findsOneWidget);
    expect(result, isNull);

    final companyDropdown = find.byType(DropdownButtonFormField<String>);
    await tester.ensureVisible(companyDropdown);
    await tester.tap(companyDropdown);
    await tester.pumpAndSettle();
    expect(find.text(archivedClient.name), findsNothing);
    final companyOption = find.text(client.name).last;
    await tester.ensureVisible(companyOption);
    await tester.tap(companyOption);
    await tester.pumpAndSettle();
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(MonthlyTargetDialog), findsNothing);
    expect(result, isNotNull);
    expect(result!.kind, MonthlyTargetKind.company);
    expect(result!.clientId, client.id);
    expect(result!.projectIds, isEmpty);
    expect(result!.name, client.name);
    expect(result!.targetHours, 45.5);
  });
}
