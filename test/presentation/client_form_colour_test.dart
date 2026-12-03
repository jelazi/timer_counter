import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timer_counter/core/utils/company_directory.dart';
import 'package:timer_counter/data/models/client_model.dart';
import 'package:timer_counter/presentation/widgets/client_form_dialog.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/shared_preferences'),
      (call) async => call.method == 'getAll' ? <String, Object>{} : true,
    );
    await EasyLocalization.ensureInitialized();
  });

  final medutech = ClientModel(id: 'c1', name: 'Medutech s.r.o.', ico: '08975922', createdAt: DateTime(2026, 1, 1));

  testWidgets('the client form returns the colour picked in it', (tester) async {
    final picked = CompanyDirectory.palette[4];
    ClientModel? saved;
    await tester.pumpWidget(
      EasyLocalization(
        supportedLocales: const [Locale('cs')],
        path: 'assets/translations',
        fallbackLocale: const Locale('cs'),
        startLocale: const Locale('cs'),
        useOnlyLangCode: true,
        child: Builder(
          builder: (context) => MaterialApp(
            localizationsDelegates: context.localizationDelegates,
            supportedLocales: context.supportedLocales,
            locale: context.locale,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async => saved = await showDialog<ClientModel>(
                  context: context,
                  builder: (_) => ClientFormDialog(client: medutech, initialColor: CompanyDirectory.palette.first),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 50 && find.text('open').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Barva firmy'), findsOneWidget);
    final swatch = find.byKey(ValueKey('client-color-${picked.toARGB32()}'));
    await tester.ensureVisible(swatch);
    await tester.pumpAndSettle();
    await tester.tap(swatch);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Uložit'));
    await tester.pumpAndSettle();

    expect(saved?.name, 'Medutech s.r.o.');
    expect(saved?.colorValue, picked.toARGB32());
  });
}
