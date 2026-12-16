import 'package:flutter/foundation.dart';

import '../models/claim_report.dart';
import '../models/policy.dart';
import 'config.dart';

/// What the family has: language, their policy (once bought) and their last
/// bill check. Kept in memory for the prototype.
class AppState extends ChangeNotifier {
  AppState._();
  static final AppState i = AppState._();

  Policy? policy;
  ClaimReport? report;

  void setLang(AppLang l) {
    AppLang.current = l;
    notifyListeners();
  }

  /// Simulated purchase: no payment is taken in the prototype.
  void buy(Plan plan) {
    policy = Policy(
      plan: plan,
      number: 'SAMPLE-${plan.id.toUpperCase()}-0001',
      since: DateTime.now(),
    );
    notifyListeners();
  }

  void setReport(ClaimReport r) {
    report = r;
    notifyListeners();
  }
}
