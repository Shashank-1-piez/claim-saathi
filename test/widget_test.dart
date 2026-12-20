import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:claim_saathi/core/config.dart';
import 'package:claim_saathi/core/theme.dart';
import 'package:claim_saathi/models/chat_log.dart';
import 'package:claim_saathi/models/claim_report.dart';
import 'package:claim_saathi/models/journey.dart';
import 'package:claim_saathi/models/policy.dart';
import 'package:claim_saathi/screens/profile_screen.dart';
import 'package:claim_saathi/screens/result_screen.dart';
import 'package:claim_saathi/widgets/cards.dart';
import 'package:claim_saathi/widgets/lang_switch.dart';
import 'package:claim_saathi/widgets/plans_view.dart';

void main() {
  setUp(() => AppLang.current = AppLang.options.first);

  test('rupees formats Indian grouping', () {
    expect(rupees(86400), '₹86,400');
    expect(rupees(300000), '₹3,00,000');
    expect(rupees(950), '₹950');
  });

  test('sample report parses and adds up', () {
    final r = ClaimReport.sample();
    expect(r.risks, isNotEmpty);
    expect(r.atRisk, r.claimed - r.likelyPayable);
  });

  testWidgets('ResultScreen displays policy clauses from ClaimRisk', (tester) async {
    final report = ClaimReport.sample();
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: ResultScreen(report: report)));
    expect(find.text('Sample policy §4.2 — Room rent cap'), findsOneWidget);
    expect(find.text('Sample policy §7.1 — Documents'), findsOneWidget);
  });

  testWidgets('ProfileScreen uses localized demo strings', (tester) async {
    AppLang.current = AppLang.options.firstWhere((l) => l.code == 'hi-IN');
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ProfileScreen(
          onClearChat: () async {},
          onFreshStart: () async {},
          onShowPlans: () {},
          onInsurance: (_) async {},
        ),
      ),
    );
    await tester.scrollUntilVisible(find.text(T.demo.toUpperCase()), 300);
    expect(find.text(T.demo.toUpperCase()), findsOneWidget);
    expect(find.text(T.freshStart), findsOneWidget);
  });

  testWidgets('ProfileScreen displays Upload your policy action', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ProfileScreen(
          onClearChat: () async {},
          onFreshStart: () async {},
          onShowPlans: () {},
          onInsurance: (_) async {},
        ),
      ),
    );
    expect(find.text(T.uploadMyPolicy), findsOneWidget);
  });

  test('custom scanned Policy round-trips via JSON', () {
    final custom = Policy(
      plan: Plan.fromJson({
        'id': 'custom',
        'name': 'Judge Health Gold',
        'insurer': 'Judge Insurance Co',
        'for_whom': '2 adults',
        'sum_insured': 750000,
        'room_rent_per_day': 7500,
        'icu_per_day': 15000,
        'co_pay_pct': 10,
        'wait_years_listed': 2,
        'pre_existing_years': 3,
      }),
      number: 'POL-JUDGE-99',
      since: DateTime(2024, 6, 1),
    );
    final back = Policy.fromJson(custom.toJson());
    expect(back.plan.id, 'custom');
    expect(back.plan.name, 'Judge Health Gold');
    expect(back.plan.sumInsured, 750000);
    expect(back.plan.roomRentPerDay, 7500);
    expect(back.plan.icuPerDay, 15000);
    expect(back.plan.coPayPct, 10);
    expect(back.number, 'POL-JUDGE-99');
  });

  testWidgets('LangSwitch renders active language label', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(body: Center(child: LangSwitch())),
      ),
    );
    expect(find.text('English'), findsOneWidget);
  });

  testWidgets('PayoutCard renders safely at 0% and full-cover bounds', (tester) async {
    const zeroPlan = Plan(
      id: 'zero',
      name: 'Zero Cover',
      insurer: 'Sample',
      forWhom: '1 person',
      sumInsured: 0,
      premiumPerYear: 1000,
      roomRentPerDay: 3000,
      icuPerDay: 6000,
      coPayPct: 0,
      waiting: [],
      notCovered: [],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(body: SingleChildScrollView(child: PayoutCard(plan: zeroPlan))),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('PlansView displays multiple companies and filters cleanly', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: PlansView(
              suggestId: 'family',
              suggestWhy: 'Fits 4 members',
              onClose: () {},
              onBuy: (_) {},
              onHave: (_, _) {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('Arogya Parivar'), findsOneWidget);
    expect(find.text('Prime Care Plus'), findsOneWidget);

    await tester.tap(find.text(T.filterNoCap));
    await tester.pump();
    expect(find.text('Prime Care Plus'), findsOneWidget);
    expect(find.text('Arogya Parivar'), findsNothing);
  });

  test('SubmittedClaim round-trips via JSON', () {
    final c = SubmittedClaim(
      number: 'CLM-TEST-1',
      amount: 61200,
      planName: 'Arogya Parivar',
      submittedAt: DateTime(2026, 12, 18),
      needsPharmacy: true,
      hadQuery: true,
      stage: ClaimStage.query,
    );
    final back = SubmittedClaim.fromJson(c.toJson());
    expect(back.number, 'CLM-TEST-1');
    expect(back.amount, 61200);
    expect(back.stage, ClaimStage.query);
    expect(back.hadQuery, isTrue);
    expect(back.needsPharmacy, isTrue);
  });

  testWidgets('ProfileScreen lists past chat sessions', (tester) async {
    ChatLog.i.past
      ..clear()
      ..add(ChatSession(
        id: 'old-1',
        title: 'Hospital admission steps',
        exchanges: [Exchange(you: 'Mother admitted', reply: 'Ask for cashless')],
      ));
    addTearDown(() => ChatLog.i.past.clear());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ProfileScreen(
          onClearChat: () async {},
          onFreshStart: () async {},
          onShowPlans: () {},
          onInsurance: (_) async {},
          onOpenSession: (_) async {},
        ),
      ),
    );
    await tester.scrollUntilVisible(find.text('Hospital admission steps'), 300);
    expect(find.text('Hospital admission steps'), findsOneWidget);
  });
}
