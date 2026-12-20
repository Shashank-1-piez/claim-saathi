import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../models/claim_report.dart';
import '../widgets/cards.dart';
import 'claim_summary_screen.dart';

/// The full bill check: one big number, what to fix, why you'll get less, and
/// what is fine, plus the pre-filled claim form. Submitting happens on the
/// result card in the conversation (no pop-up here).
class ResultScreen extends StatefulWidget {
  const ResultScreen({super.key, required this.report});
  final ClaimReport report;
  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  void _redraw() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    AppState.i.addListener(_redraw);
    // No auto-speak: Saathi already said the summary in the conversation.
    // The speaker button replays it.
  }

  @override
  void dispose() {
    AppState.i.removeListener(_redraw);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final fixes = [for (final x in r.risks) if (x.level != RiskLevel.ok && x.amountAtRisk == 0) x];
    final cuts = [for (final x in r.risks) if (x.amountAtRisk > 0) x];
    final fine = [for (final x in r.risks) if (x.level == RiskLevel.ok) x];
    final paid = r.claimed == 0 ? 0.0 : (r.likelyPayable / r.claimed).toDouble();

    return Scaffold(
      appBar: AppBar(title: Text(T.beforeSubmit)),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                children: [
                  SCard(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(T.likelyPaid, style: AppTheme.label(color: Palette.inkDim))),
                            SpeakerButton(text: () => r.spokenSummary, size: 40),
                          ],
                        ),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.end,
                          spacing: 8,
                          children: [
                            Text(rupees(r.likelyPayable), style: AppTheme.money(40)),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(T.ofAmt(rupees(r.claimed)),
                                  style: AppTheme.body(15, color: Palette.inkDim)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: paid,
                            minHeight: 12,
                            backgroundColor: Palette.highBg,
                            color: Palette.ok,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (fixes.isNotEmpty) ...[
                    _head(T.fixFirst, Palette.heading),
                    for (var k = 0; k < fixes.length; k++)
                      _FixCard(risk: fixes[k]),
                  ],
                  if (cuts.isNotEmpty) ...[
                    _head(T.whyLess, Palette.inkDim),
                    SCard(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: Column(
                        children: [
                          for (var k = 0; k < cuts.length; k++)
                            Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                border: k == cuts.length - 1
                                    ? null
                                    : const Border(bottom: BorderSide(color: Palette.hairline)),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(cuts[k].title,
                                            style: AppTheme.body(15, w: FontWeight.w800, color: Palette.heading)),
                                        Text(cuts[k].reason, style: AppTheme.body(13, color: Palette.inkDim)),
                                        if (cuts[k].clause.isNotEmpty) ...[
                                          const SizedBox(height: 3),
                                          Text(cuts[k].clause,
                                              style: AppTheme.body(12, w: FontWeight.w600, color: Palette.inkDim)),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text('− ${rupees(cuts[k].amountAtRisk)}',
                                      style: AppTheme.money(15,
                                          color: cuts[k].level == RiskLevel.high ? Palette.high : Palette.medium)),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  if (fine.isNotEmpty) ...[
                    _head(T.allGood, Palette.ok),
                    for (final x in fine)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            const Icon(Icons.check_circle_rounded, color: Palette.ok, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(x.title,
                                      style: AppTheme.body(14, w: FontWeight.w700, color: Palette.heading)),
                                  if (x.clause.isNotEmpty)
                                    Text(x.clause, style: AppTheme.body(12, color: Palette.inkDim)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => ClaimSummaryScreen(report: r))),
                      child: Text(T.claimForm),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _head(String text, Color c) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Text(text, style: AppTheme.label(color: c)),
      );
}

class _FixCard extends StatelessWidget {
  const _FixCard({required this.risk});
  final ClaimRisk risk;

  @override
  Widget build(BuildContext context) {
    final c = risk.level == RiskLevel.high ? Palette.high : Palette.medium;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(risk.level == RiskLevel.high ? Icons.error_rounded : Icons.warning_rounded,
                  color: c, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(risk.title, style: AppTheme.body(16, w: FontWeight.w800, color: Palette.heading)),
                    const SizedBox(height: 2),
                    Text(risk.reason, style: AppTheme.body(14, color: Palette.inkDim)),
                    if (risk.clause.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(risk.clause, style: AppTheme.body(12, w: FontWeight.w600, color: Palette.inkDim)),
                    ],
                    if (risk.fix.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(risk.fix, style: AppTheme.body(14, w: FontWeight.w700, color: Palette.primary)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
