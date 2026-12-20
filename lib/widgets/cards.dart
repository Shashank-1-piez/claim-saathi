import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../models/claim_report.dart';
import '../models/journey.dart';
import '../models/payout.dart';
import '../models/policy.dart';
import '../services/saathi_voice.dart';

/// The cards Saathi shows inside the conversation. Every card has a speaker.

/// Tap: Saathi reads it out. Tap again while it plays: stop.
class SpeakerButton extends StatelessWidget {
  const SpeakerButton({super.key, required this.text, this.size = 44, this.id});
  final String Function() text;
  final double size;

  /// Which line this button plays; defaults to the text itself.
  final String? id;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: SaathiVoice.i.speakingKey,
      builder: (_, playing, _) {
        final key = id ?? 'say:${text().hashCode}';
        final on = playing == key;
        return Semantics(
          button: true,
          label: on ? T.stop : T.listen,
          child: Material(
            color: on ? Palette.primary : Palette.primarySoft,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => SaathiVoice.i.toggle(key, text()),
              child: SizedBox(
                width: size,
                height: size,
                child: Icon(on ? Icons.stop_rounded : Icons.volume_up_rounded,
                    color: on ? Palette.onPrimary : Palette.primary, size: 22),
              ),
            ),
          ),
        );
      },
    );
  }
}

String illnessName(ScenarioId id) => switch (id) {
      ScenarioId.dengue => T.scDengue,
      ScenarioId.heart => T.scHeart,
      ScenarioId.cataract => T.scCataract,
    };

String payoutSentence(Payout p) => p.waitYears > 0
    ? '${T.payoutSay(p.plan.name, illnessName(p.scenario.id), rupees(p.bill), rupees(p.planPays), rupees(p.youPay))} ${T.waitNote(p.waitYears)}'
    : T.payoutSay(p.plan.name, illnessName(p.scenario.id), rupees(p.bill), rupees(p.planPays), rupees(p.youPay));

String planSentence(Plan p) =>
    '${p.name} (${p.insurer}): ${T.cover} ${rupees(p.sumInsured)}, ${T.cost} ${rupees(p.premiumPerYear)}${T.perYear}, '
    '${T.roomDay} ${p.hasRoomLimit ? rupees(p.roomRentPerDay) : T.noRoomCap}.${p.coPayPct > 0 ? ' ${T.coPayNote(p.coPayPct)}.' : ''}';

/// A plan: cost, cover, room limit, listen, and (if not owned) buy.
class PlanCard extends StatelessWidget {
  const PlanCard({super.key, required this.plan, this.onTap, this.onBuy});
  final Plan plan;
  final VoidCallback? onTap; // compact list: tap to see what it pays
  final VoidCallback? onBuy;

  @override
  Widget build(BuildContext context) {
    final owned = AppState.i.policy?.plan.id == plan.id;
    return SCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (owned)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(T.owned, style: AppTheme.label(color: Palette.ok)),
                      ),
                    Text(plan.name, style: AppTheme.body(17, w: FontWeight.w800, color: Palette.heading)),
                    Text('${plan.insurer} · ${plan.forWhom}',
                        style: AppTheme.body(13, color: Palette.inkDim)),
                  ],
                ),
              ),
              SpeakerButton(text: () => planSentence(plan)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _stat(T.cost, '${rupees(plan.premiumPerYear)}${T.perYear}'),
              const SizedBox(width: 8),
              _stat(T.cover, rupees(plan.sumInsured)),
              const SizedBox(width: 8),
              _stat(T.roomDay, plan.hasRoomLimit ? rupees(plan.roomRentPerDay) : T.noRoomCap),
            ],
          ),
          if (plan.coPayPct > 0) ...[
            const SizedBox(height: 8),
            Text(T.coPayNote(plan.coPayPct),
                style: AppTheme.body(13, w: FontWeight.w700, color: Palette.medium)),
          ],
          if (onBuy != null && !owned) ...[
            const SizedBox(height: 12),
            FilledButton(
              onPressed: onBuy,
              style: FilledButton.styleFrom(
                backgroundColor: Palette.heading,
                minimumSize: const Size.fromHeight(50),
              ),
              child: Text(T.buyPlan(plan.name, '${rupees(plan.premiumPerYear)}${T.perYear}')),
            ),
          ],
        ],
      ),
    );
  }

  Widget _stat(String k, String v) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(color: Palette.bg, borderRadius: BorderRadius.circular(10)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(k, style: AppTheme.body(12, color: Palette.inkDim), maxLines: 1),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(v, style: AppTheme.body(15, w: FontWeight.w800, color: Palette.heading)),
              ),
            ],
          ),
        ),
      );
}

/// The trust moment: a real hospital stay, run through the plan's rules.
class PayoutCard extends StatefulWidget {
  const PayoutCard({super.key, required this.plan});
  final Plan plan;
  @override
  State<PayoutCard> createState() => _PayoutCardState();
}

class _PayoutCardState extends State<PayoutCard> {
  ScenarioId _id = ScenarioId.dengue;

  @override
  Widget build(BuildContext context) {
    final s = Scenario.all.firstWhere((x) => x.id == _id);
    final p = Payout.of(widget.plan, s);
    final paidShare = p.bill == 0 ? 0.0 : (p.planPays / p.bill).toDouble().clamp(0.0, 1.0);
    final paidFlex = (paidShare * 1000).round().clamp(0, 1000);
    final unpaidFlex = 1000 - paidFlex;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Palette.primary, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(T.whatItPays, style: AppTheme.label(color: Palette.primary))),
              SpeakerButton(text: () => payoutSentence(p), size: 40),
            ],
          ),
          const SizedBox(height: 6),
          Text(T.stayLine(illnessName(s.id), s.days, rupees(p.bill)),
              style: AppTheme.body(15, w: FontWeight.w700, color: Palette.heading)),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: SizedBox(
              height: 14,
              child: Row(
                children: [
                  if (paidFlex > 0) Expanded(flex: paidFlex, child: Container(color: Palette.ok)),
                  if (unpaidFlex > 0) Expanded(flex: unpaidFlex, child: Container(color: Palette.medium)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _amt(T.planPays, p.planPays, Palette.ok, CrossAxisAlignment.start)),
              Expanded(child: _amt(T.youPay, p.youPay, Palette.medium, CrossAxisAlignment.end)),
            ],
          ),
          const SizedBox(height: 8),
          for (final c in p.cuts)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('• ${_cutText(c, widget.plan)}', style: AppTheme.body(13, color: Palette.inkDim)),
            ),
          if (p.waitYears > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('• ${T.waitNote(p.waitYears)}',
                  style: AppTheme.body(13, w: FontWeight.w700, color: Palette.high)),
            ),
          if (p.cuts.any((c) => c.kind == CutKind.room))
            Text(T.roomTip, style: AppTheme.body(13, w: FontWeight.w700, color: Palette.primary)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final sc in Scenario.all)
                ChoiceChip(
                  label: Text(illnessName(sc.id)),
                  selected: sc.id == _id,
                  onSelected: (_) {
                    setState(() => _id = sc.id);
                    SaathiVoice.i.speak(payoutSentence(Payout.of(widget.plan, sc)));
                  },
                  selectedColor: Palette.primarySoft,
                  labelStyle: AppTheme.body(13, w: FontWeight.w700, color: Palette.primary),
                  labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                  side: const BorderSide(color: Palette.primarySoft2),
                  backgroundColor: Palette.surface,
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
            ],
          ),
        ],
      ),
    );
  }

  String _cutText(Cut c, Plan plan) => switch (c.kind) {
        CutKind.room => T.cutRoom(rupees(plan.roomRentPerDay), rupees(c.amount)),
        CutKind.nonMedical => T.cutNonMed(rupees(c.amount)),
        CutKind.coPay => T.cutCoPay(plan.coPayPct, rupees(c.amount)),
        CutKind.cap => T.cutCap(rupees(plan.sumInsured), rupees(c.amount)),
      };

  Widget _amt(String label, num v, Color c, CrossAxisAlignment a) => Column(
        crossAxisAlignment: a,
        children: [
          Text(label, style: AppTheme.body(12, color: Palette.inkDim)),
          Text(rupees(v), style: AppTheme.money(24, color: c)),
        ],
      );
}

/// Hospital mode: one big step at a time.
class HospitalCard extends StatelessWidget {
  const HospitalCard({
    super.key,
    required this.step,
    required this.onDone,
    required this.onShowBill,
    required this.onSeeResult,
    required this.onEcard,
    required this.onLeave,
  });
  final HospitalStep step;
  final VoidCallback onDone, onShowBill, onSeeResult, onEcard, onLeave;

  static String say(HospitalStep s) {
    final p = AppState.i.policy?.plan;
    final room = p == null || !p.hasRoomLimit ? T.noRoomCap : rupees(p.roomRentPerDay);
    return '${T.stepTitle(s.index, room)} ${T.stepBody(s.index)}';
  }

  @override
  Widget build(BuildContext context) {
    final n = HospitalStep.values.length;
    final i = step.index;
    final p = AppState.i.policy?.plan;
    final room = p == null || !p.hasRoomLimit ? T.noRoomCap : rupees(p.roomRentPerDay);
    final hasReport = AppState.i.report != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          decoration: BoxDecoration(color: Palette.heading, borderRadius: BorderRadius.circular(16)),
          child: Row(
            children: [
              Expanded(child: Text(T.hospitalMode, style: AppTheme.label(color: Palette.primarySoft2))),
              if (AppState.i.policy != null)
                TextButton(
                  onPressed: onEcard,
                  style: TextButton.styleFrom(foregroundColor: Palette.onPrimary),
                  child: Text(T.eCard),
                ),
              IconButton(
                tooltip: T.leaveHospital,
                onPressed: onLeave,
                icon: const Icon(Icons.close_rounded, color: Palette.onPrimary),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (var k = 0; k < n; k++) ...[
              Expanded(
                child: Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: k <= i ? Palette.primary : Palette.primarySoft2,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              if (k < n - 1) const SizedBox(width: 6),
            ],
          ],
        ),
        const SizedBox(height: 10),
        SCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(T.stepOf(i + 1, n), style: AppTheme.label(color: Palette.primary))),
                  SpeakerButton(text: () => say(step), size: 40),
                ],
              ),
              const SizedBox(height: 6),
              Text(T.stepTitle(i, room), style: AppTheme.h(23)),
              const SizedBox(height: 8),
              Text(T.stepBody(i), style: AppTheme.body(15, color: Palette.inkDim)),
              const SizedBox(height: 14),
              if (step == HospitalStep.showBill)
                FilledButton.icon(
                  onPressed: onShowBill,
                  icon: const Icon(Icons.photo_camera_rounded),
                  label: Text(T.showBill),
                )
              else if (step == HospitalStep.submit)
                FilledButton(
                  onPressed: hasReport ? onSeeResult : onShowBill,
                  child: Text(hasReport ? T.seeResult : T.showBill),
                )
              else
                FilledButton(onPressed: onDone, child: Text(T.done)),
            ],
          ),
        ),
      ],
    );
  }
}

/// After submitting: one plain sentence + what to do, and the timeline.
class ClaimStatusCard extends StatelessWidget {
  const ClaimStatusCard({super.key, required this.claim, required this.onShowPharmacy});
  final SubmittedClaim claim;
  final VoidCallback onShowPharmacy;

  static String sentence(SubmittedClaim c) => switch (c.stage) {
        ClaimStage.submitted => T.stageSubmitted,
        ClaimStage.received => T.stageReceived,
        ClaimStage.query => T.stageQuery,
        ClaimStage.approved => T.stageApproved(rupees(c.amount)),
        ClaimStage.paid => T.stagePaid(rupees(c.amount)),
      };

  @override
  Widget build(BuildContext context) {
    final c = claim;
    final steps = [
      (T.tlSubmitted, true),
      (T.tlReceived, c.stage.index >= ClaimStage.received.index),
      if (c.hadQuery) (T.tlQuery, c.stage != ClaimStage.query),
      (T.tlDecision, c.stage.index >= ClaimStage.approved.index),
      (T.tlPaid, c.stage == ClaimStage.paid),
    ];
    final current = steps.indexWhere((s) => !s.$2);
    final d = c.submittedAt;
    return SCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(T.yourClaim(rupees(c.amount)), style: AppTheme.label(color: Palette.inkDim)),
                    Text('${c.planName} · ${c.number} · ${d.day}/${d.month}',
                        style: AppTheme.body(13, color: Palette.inkDim)),
                  ],
                ),
              ),
              SpeakerButton(text: () => sentence(c), size: 40),
            ],
          ),
          const SizedBox(height: 10),
          Text(sentence(c), style: AppTheme.h(21)),
          if (c.stage == ClaimStage.query) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onShowPharmacy,
              icon: const Icon(Icons.photo_camera_rounded),
              label: Text(T.showPharmacy),
            ),
          ],
          const SizedBox(height: 14),
          for (var k = 0; k < steps.length; k++)
            _TimelineRow(
              label: steps[k].$1,
              done: steps[k].$2,
              current: k == current,
              last: k == steps.length - 1,
              warn: k == current && c.stage == ClaimStage.query,
            ),
          const SizedBox(height: 8),
          Text(T.simulatedNote, style: AppTheme.body(12, color: Palette.inkDim)),
        ],
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.label,
    required this.done,
    required this.current,
    required this.last,
    required this.warn,
  });
  final String label;
  final bool done, current, last, warn;

  @override
  Widget build(BuildContext context) {
    final dot = done
        ? const Icon(Icons.check_circle_rounded, color: Palette.ok, size: 22)
        : Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: current ? (warn ? Palette.medium : Palette.primary) : null,
              border: current ? null : Border.all(color: Palette.primarySoft2, width: 2),
            ),
          );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              dot,
              if (!last) Expanded(child: Container(width: 2, color: Palette.primarySoft2)),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 14),
              child: Text(
                current ? '$label — ${T.youAreHere}' : label,
                style: AppTheme.body(15,
                    w: current ? FontWeight.w800 : FontWeight.w500,
                    color: done || current ? Palette.heading : Palette.inkDim),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The bill check on the main screen: likely paid of billed, the top reasons
/// for less, papers still needed, and Submit with its confirm ON the card.
class BillResultCard extends StatefulWidget {
  const BillResultCard({super.key, required this.report, required this.onOpen, this.onSubmit});
  final ClaimReport report;
  final VoidCallback onOpen; // full details + claim form

  /// null: an older check in the history (only the newest can be submitted).
  final VoidCallback? onSubmit;

  @override
  State<BillResultCard> createState() => _BillResultCardState();
}

class _BillResultCardState extends State<BillResultCard> {
  bool _confirm = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final paid = r.claimed == 0 ? 0.0 : (r.likelyPayable / r.claimed).toDouble().clamp(0.0, 1.0);
    final top = [for (final x in r.risks) if (x.level != RiskLevel.ok) x].take(3);
    final missing = [for (final m in r.missing) T.paperName(m)];
    final sent = AppState.i.claim != null;
    final insurer = AppState.i.policy?.plan.insurer ?? '';
    return SCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(T.billCheck, style: AppTheme.label(color: Palette.inkDim)),
          const SizedBox(height: 4),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 8,
            children: [
              Text(rupees(r.likelyPayable), style: AppTheme.money(30)),
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Text(T.ofAmt(rupees(r.claimed)),
                    style: AppTheme.body(14, color: Palette.inkDim)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: paid,
              minHeight: 10,
              backgroundColor: Palette.highBg,
              color: Palette.ok,
            ),
          ),
          for (final x in top) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(x.level == RiskLevel.high ? Icons.error_rounded : Icons.warning_rounded,
                    color: x.level == RiskLevel.high ? Palette.high : Palette.medium, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    x.amountAtRisk > 0 ? '${x.title} · − ${rupees(x.amountAtRisk)}' : x.title,
                    style: AppTheme.body(14, w: FontWeight.w700, color: Palette.heading),
                  ),
                ),
              ],
            ),
          ],
          if (missing.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(T.stillNeeded, style: AppTheme.label(color: Palette.medium)),
            const SizedBox(height: 2),
            Text(missing.join(' · '),
                style: AppTheme.body(14, w: FontWeight.w700, color: Palette.heading)),
          ],
          const SizedBox(height: 12),
          if (widget.onSubmit == null)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(onPressed: widget.onOpen, child: Text(T.seeDetails)),
            )
          else if (sent)
            Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Palette.ok, size: 20),
                const SizedBox(width: 6),
                Text(T.submittedLine, style: AppTheme.body(14, w: FontWeight.w800, color: Palette.ok)),
              ],
            )
          else if (_confirm)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Palette.primarySoft, borderRadius: BorderRadius.circular(14)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(T.sendTo(insurer),
                      style: AppTheme.body(16, w: FontWeight.w800, color: Palette.heading)),
                  if (missing.isNotEmpty)
                    Text('${T.stillNeeded}: ${missing.join(', ')}',
                        style: AppTheme.body(13, w: FontWeight.w700, color: Palette.medium)),
                  Text(T.simulatedNote, style: AppTheme.body(12, color: Palette.inkDim)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: widget.onSubmit,
                          child: Text(missing.isEmpty ? T.submitClaim : T.submitAnyway),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(onPressed: () => setState(() => _confirm = false), child: Text(T.cancel)),
                    ],
                  ),
                ],
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(onPressed: widget.onOpen, child: Text(T.seeDetails)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: () => setState(() => _confirm = true),
                    child: Text(T.submitClaim),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
