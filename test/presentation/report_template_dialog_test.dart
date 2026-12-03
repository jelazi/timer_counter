import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timer_counter/data/models/report_template_model.dart';
import 'package:timer_counter/presentation/widgets/report_template_dialog.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/shared_preferences'),
      (call) async => call.method == 'getAll' ? <String, Object>{} : true,
    );
    await EasyLocalization.ensureInitialized();
  });

  testWidgets('saves a merged-tasks template with a free-text merge rule', (tester) async {
    ReportTemplateModel? result;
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
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    result = await ReportTemplateDialog.show(context, taskNames: const ['Vývoj', 'Angličtina']);
                  },
                  child: const Text('Open template editor'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final openEditor = find.text('Open template editor');
    for (var attempt = 0; attempt < 50 && openEditor.evaluate().isEmpty; attempt++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await tester.tap(openEditor);
    await tester.pumpAndSettle();

    final name = find.widgetWithText(TextFormField, 'Název šablony');
    await tester.ensureVisible(name);
    await tester.enterText(name, 'Výkaz pro firmu');
    final type = find.byType(DropdownButtonFormField<ReportType>);
    await tester.ensureVisible(type);
    await tester.tap(type);
    await tester.pumpAndSettle();
    final mergedTasks = find.text('Výkaz se sloučením úkolů').last;
    await tester.ensureVisible(mergedTasks);
    await tester.tap(mergedTasks);
    await tester.pumpAndSettle();

    final pattern = find.widgetWithText(TextFormField, 'Vzor názvu souboru');
    await tester.ensureVisible(pattern);
    await tester.enterText(pattern, 'vykaz_{year}_{month}_{firma}');
    await tester.pumpAndSettle();
    expect(find.textContaining('Příklad názvu souboru je vykaz_'), findsOneWidget);

    final addRule = find.text('Přidat pravidlo');
    await tester.ensureVisible(addRule);
    await tester.tap(addRule);
    await tester.pumpAndSettle();
    final task = find.widgetWithText(TextFormField, 'Úkol');
    await tester.ensureVisible(task);
    await tester.enterText(task, 'Historický úkol');
    final reportedAs = find.widgetWithText(TextFormField, 'Vykázat jako');
    await tester.ensureVisible(reportedAs);
    await tester.enterText(reportedAs, 'Režijní čas');

    final save = find.widgetWithText(FilledButton, 'Uložit');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(ReportTemplateDialog), findsNothing);
    expect(result?.name, 'Výkaz pro firmu');
    expect(result?.type, ReportType.mergedTasks);
    expect(result?.filenamePattern, 'vykaz_{year}_{month}_{firma}');
    expect(result?.mergeRules, {'Historický úkol': 'Režijní čas'});
  });
}
