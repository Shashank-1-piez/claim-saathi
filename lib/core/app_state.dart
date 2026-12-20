import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/claim_report.dart';
import '../models/journey.dart';
import '../models/policy.dart';
import 'config.dart';
import 'theme.dart';

/// What the family has and where they are in the journey. Kept in memory for
/// the prototype. Saathi's home reads this to decide what to show.
class AppState extends ChangeNotifier {
  AppState._();
  static final AppState i = AppState._();

  Policy? policy;

  /// Hospital mode: the current step, or null when not in hospital.
  HospitalStep? hospital;

  /// Papers shown to Saathi for the current claim, in any order (JPEG bytes).
  /// Kept in memory only: never saved on the phone.
  final papers = <Uint8List>[];
  ClaimReport? report;
  SubmittedClaim? claim;
  Timer? _claimTimer;

  /// Bills are checked ONLY against the plan the family holds. No silent
  /// fallback: with no policy Saathi first asks which insurance they have.

  // ── Saved on the phone (survives restarts) ───────────────────────────────
  // Prototype: a small JSON file in app storage. Only the policy is kept
  // (plan, number, start date); bill photos are never saved.
  Future<void> _io = Future.value();

  Future<File> _file() async =>
      File('${(await getApplicationDocumentsDirectory()).path}/saathi_policy.json');

  Future<void> load() async {
    await _io;
    try {
      final f = await _file();
      if (!await f.exists()) return;
      final j = Map<String, dynamic>.from(jsonDecode(await f.readAsString()) as Map);
      // Older files held only the policy.
      final p = j['policy'] ?? (j.containsKey('plan') ? j : null);
      if (p is Map) policy = Policy.fromJson(Map<String, dynamic>.from(p));
      final r = j['report'];
      if (r is Map) report = ClaimReport.fromJson(Map<String, dynamic>.from(r));
      final c = j['claim'];
      if (c is Map) {
        claim = SubmittedClaim.fromJson(Map<String, dynamic>.from(c));
        if (claim!.stage != ClaimStage.paid) _schedule();
      }
      notifyListeners();
    } catch (e) {
      debugPrint('💾 load policy failed: $e');
    }
  }

  Future<void> _save() {
    final p = policy;
    final payload = p == null
        ? null
        : jsonEncode({
            'policy': p.toJson(),
            if (report != null) 'report': report!.raw,
            if (claim != null) 'claim': claim!.toJson(),
          });
    final next = _io.then((_) async {
      try {
        final f = await _file();
        final tmp = File('${f.path}.tmp');
        if (payload == null) {
          if (await tmp.exists()) await tmp.delete();
          if (await f.exists()) await f.delete();
        } else {
          // The last bill check stays too, so "how much will I get?" still
          // works after the app is closed. Photos are never saved.
          await tmp.writeAsString(payload, flush: true);
          await tmp.rename(f.path);
        }
      } catch (e) {
        debugPrint('💾 save policy failed: $e');
      }
    });
    _io = next.catchError((_) {});
    return next;
  }

  /// Everything Saathi knows right now, sent with every question so the AI
  /// answers about THIS family's policy and bill. All ₹ come from the rules
  /// engine (check-claim); the AI only explains them.
  String aiContext() {
    final b = StringBuffer();
    final p = policy;
    b.writeln(p == null
        ? 'FAMILY POLICY: none saved in the app yet.'
        : 'FAMILY POLICY: ${p.plan.name} (id ${p.plan.id}), started ${p.sinceIso}, '
            'policy no. ${p.number}.');
    if (p != null && p.plan.id == 'custom') {
      final pl = p.plan;
      b.writeln(
        'CUSTOM POLICY TERMS (from the family\'s uploaded policy; trust these exact limits): '
        'Insurer ${pl.insurer}, sum insured ${rupees(pl.sumInsured)}, '
        'room rent limit ${pl.hasRoomLimit ? "${rupees(pl.roomRentPerDay)}/day" : "no daily limit"}, '
        'ICU limit ${pl.hasIcuLimit ? "${rupees(pl.icuPerDay)}/day" : "no daily limit"}, '
        'co-pay ${pl.coPayPct}%, specific waiting ${pl.waitYearsListed} yrs, '
        'pre-existing waiting ${pl.preExistingYears} yrs'
        '${pl.notCovered.isNotEmpty ? ", exclusions: ${pl.notCovered.join(", ")}" : ""}.',
      );
    }
    if (hospital != null) b.writeln('IN HOSPITAL NOW: yes.');
    final r = report;
    if (r != null) {
      b.writeln('BILL CHECK RESULT (from the rules engine; numbers are final, never recalculate):');
      for (final f in r.fields) {
        b.writeln('- ${f.label}: ${f.value}');
      }
      b.writeln('- Billed ${rupees(r.claimed)}. Likely paid ${rupees(r.likelyPayable)}. '
          'Family pays about ${rupees(r.atRisk)}.');
      for (final x in r.risks) {
        final amt = x.amountAtRisk > 0 ? ' (${rupees(x.amountAtRisk)} not paid)' : '';
        final fix = x.fix.isNotEmpty ? ' What to do: ${x.fix}' : '';
        b.writeln('- [${x.level.name}] ${x.title}$amt: ${x.reason}$fix');
      }
      final left = [for (final d in r.pendingDocs) if (!d.done) d.name];
      if (left.isNotEmpty) b.writeln('- Documents still needed: ${left.join('; ')}.');
    }
    final c = claim;
    if (c != null) {
      b.writeln('CLAIM ${c.number} (insurer simulated): stage ${c.stage.name}'
          '${c.stage == ClaimStage.query ? ', insurer asked for pharmacy bills' : ''}.');
    }
    return b.toString().trim();
  }

  /// Redraw (e.g. after screen words arrive translated).
  void refresh() => notifyListeners();

  void setLang(AppLang l) {
    AppLang.current = l;
    notifyListeners();
  }

  /// Simulated purchase: no payment is taken in the prototype.
  void buy(Plan plan) => _setPolicy(Policy(
        plan: plan,
        number: 'SAMPLE-${plan.id.toUpperCase()}-0001',
        since: DateTime.now(),
      ));

  /// A policy the family already holds (bought anywhere): plan + start date.
  /// The start date decides waiting periods in the bill check.
  void addExisting(Plan plan, DateTime since) => _setPolicy(Policy(
        plan: plan,
        number: 'SAMPLE-${plan.id.toUpperCase()}-0002',
        since: since,
      ));

  void setCustomPolicy(Policy p) => _setPolicy(p);

  void removePolicy() => _setPolicy(null);

  void _setPolicy(Policy? p) {
    _claimTimer?.cancel();
    policy = p;
    report = null; // an old bill check was against another plan
    claim = null;
    papers.clear();
    _save();
    notifyListeners();
  }

  // ── Hospital mode ────────────────────────────────────────────────────────
  void startHospital() {
    hospital = HospitalStep.ecard;
    claim = null;
    report = null;
    papers.clear();
    notifyListeners();
  }

  /// "Done" on the current step. Returns the new step (null = finished).
  HospitalStep? nextHospitalStep() {
    final h = hospital;
    if (h == null) return null;
    final i = h.index + 1;
    hospital = i < HospitalStep.values.length ? HospitalStep.values[i] : null;
    notifyListeners();
    return hospital;
  }

  void endHospital() {
    hospital = null;
    notifyListeners();
  }

  // ── Bill check ───────────────────────────────────────────────────────────
  void addPapers(List<Uint8List> more) {
    papers.addAll(more);
    if (papers.length > 8) papers.removeRange(0, papers.length - 8);
    notifyListeners();
  }

  /// Demo: forget a submitted claim (and stop the simulated insurer).
  void resetClaim() {
    _claimTimer?.cancel();
    claim = null;
    hospital = null;
    _save();
    notifyListeners();
  }

  /// Forget the bill check and photos (history cleared).
  void clearBillCheck() {
    report = null;
    papers.clear();
    _save();
    notifyListeners();
  }

  /// Sync active bill report when reopening a saved chat session.
  void restoreReport(ClaimReport? r) {
    report = r;
    papers.clear();
    _save();
    notifyListeners();
  }

  void setReport(ClaimReport r) {
    report = r;
    _save();
    if (hospital != null && hospital!.index < HospitalStep.submit.index) {
      hospital = HospitalStep.submit;
    }
    notifyListeners();
  }

  // ── Claim (insurer side simulated) ───────────────────────────────────────
  void submitClaim() {
    final r = report;
    if (r == null) return;
    claim = SubmittedClaim(
      number: 'CLM-SAMPLE-0001',
      amount: r.likelyPayable,
      planName: policy?.plan.name ?? '',
      submittedAt: DateTime.now(),
      needsPharmacy: r.missing.contains('pharmacy_bill'),
    );
    hospital = null;
    _save();
    _schedule();
    notifyListeners();
  }

  /// The family answered the insurer's question (sent pharmacy bills).
  void answerQuery(List<Uint8List> photos) {
    papers.addAll(photos);
    final c = claim;
    if (c == null) return;
    c.needsPharmacy = false;
    if (c.stage == ClaimStage.query) c.stage = ClaimStage.received;
    _save();
    _schedule();
    notifyListeners();
  }

  /// Simulated insurer: each stage moves on after a short wait.
  void _schedule() {
    _claimTimer?.cancel();
    _claimTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      final c = claim;
      if (c == null) return;
      switch (c.stage) {
        case ClaimStage.submitted:
          c.stage = ClaimStage.received;
        case ClaimStage.received:
          if (c.needsPharmacy) {
            c.stage = ClaimStage.query;
            c.hadQuery = true;
          } else {
            c.stage = ClaimStage.approved;
          }
        case ClaimStage.query:
          return; // waits for the family
        case ClaimStage.approved:
          c.stage = ClaimStage.paid;
        case ClaimStage.paid:
          _claimTimer?.cancel();
          return;
      }
      _save();
      notifyListeners();
    });
  }
}
