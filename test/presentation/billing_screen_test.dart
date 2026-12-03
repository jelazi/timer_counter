import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timer_counter/data/models/client_model.dart';
import 'package:timer_counter/data/models/standalone_invoice_model.dart';
import 'package:timer_counter/presentation/blocs/billing/billing_bloc.dart';
import 'package:timer_counter/presentation/blocs/billing/billing_event.dart';
import 'package:timer_counter/presentation/blocs/billing/billing_state.dart';
import 'package:timer_counter/presentation/blocs/client/client_bloc.dart';
import 'package:timer_counter/presentation/blocs/client/client_event.dart';
import 'package:timer_counter/presentation/blocs/client/client_state.dart';
import 'package:timer_counter/presentation/screens/billing_screen.dart';
import 'package:timer_counter/presentation/widgets/billing_invoice_summary.dart';

class _BillingBloc extends MockBloc<BillingEvent, BillingState> implements BillingBloc {}

class _ClientBloc extends MockBloc<ClientEvent, ClientState> implements ClientBloc {}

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

  testWidgets('lists draft and issued invoice badges and filters by company', (tester) async {
    final date = DateTime(2026, 12, 3);
    final alpha = ClientModel(id: 'alpha', name: 'Alfa s.r.o.', colorValue: 0xFF1976D2, createdAt: date);
    final beta = ClientModel(id: 'beta', name: 'Beta s.r.o.', colorValue: 0xFF388E3C, createdAt: date);
    StandaloneInvoiceModel invoice(ClientModel company, {required int number, required InvoiceStatus status, int version = 0}) => StandaloneInvoiceModel(
      id: 'invoice-${company.id}',
      invoiceNumber: number,
      clientId: company.id,
      customerJson: company.toInvoiceParty().toJson(),
      statusName: status.name,
      currentVersion: version,
      issueDate: date,
      dueDate: DateTime(2026, 12, 17),
      taxDate: DateTime(2026, 11, 30),
      periodStart: DateTime(2026, 11),
      periodEnd: DateTime(2026, 11, 30),
      lineItems: const [InvoiceLineItem(description: 'Služby', unitPrice: 1000)],
      createdAt: date,
      updatedAt: date,
    );

    final billing = _BillingBloc();
    final clients = _ClientBloc();
    final state = BillingLoaded(
      invoices: [
        invoice(alpha, number: 0, status: InvoiceStatus.draft),
        invoice(beta, number: 23, status: InvoiceStatus.issued, version: 2),
      ],
      versions: const [],
      templates: const [],
    );
    final updates = StreamController<BillingState>.broadcast();
    addTearDown(updates.close);
    whenListen(billing, updates.stream, initialState: state);
    when(() => clients.state).thenReturn(ClientLoaded(clients: [alpha, beta], links: const []));
    when(() => billing.add(const FilterBillingByClient('alpha'))).thenAnswer((_) => updates.add(state.copyWith(filterClientId: () => 'alpha')));
    when(() => billing.add(const FilterBillingByClient(null))).thenAnswer((_) => updates.add(state));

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
            home: MultiBlocProvider(
              providers: [
                BlocProvider<BillingBloc>.value(value: billing),
                BlocProvider<ClientBloc>.value(value: clients),
              ],
              child: const BillingScreen(),
            ),
          ),
        ),
      ),
    );
    final draftBadge = find.descendant(of: find.byType(BillingStatusBadge), matching: find.text('Koncept'));
    final issuedBadge = find.descendant(of: find.byType(BillingStatusBadge), matching: find.text('Vydaná v2'));
    for (var attempt = 0; attempt < 50 && draftBadge.evaluate().isEmpty; attempt++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(draftBadge, findsOneWidget);
    expect(issuedBadge, findsOneWidget);
    expect(find.text('2026-00023'), findsOneWidget);
    expect(find.text('listopad 2026'), findsNWidgets(2));

    final companyFilter = find.widgetWithText(ChoiceChip, alpha.name);
    await tester.ensureVisible(companyFilter);
    await tester.tap(companyFilter);
    await tester.pumpAndSettle();

    verify(() => billing.add(const FilterBillingByClient('alpha'))).called(1);
    expect(tester.widget<ChoiceChip>(companyFilter).selected, isTrue);
    expect(draftBadge, findsOneWidget);
    expect(issuedBadge, findsNothing);

    final allFilter = find.widgetWithText(ChoiceChip, 'Vše');
    await tester.ensureVisible(allFilter);
    await tester.tap(allFilter);
    await tester.pumpAndSettle();
    verify(() => billing.add(const FilterBillingByClient(null))).called(1);
    expect(draftBadge, findsOneWidget);
    expect(issuedBadge, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
