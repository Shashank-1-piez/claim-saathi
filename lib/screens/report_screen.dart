import 'package:flutter/material.dart';

import '../core/config.dart';
import '../core/theme.dart';
import '../models/claim_report.dart';
import '../services/saathi_voice.dart';
import 'claim_summary_screen.dart';

/// Each rejection risk, with the reason and what to do — before submitting.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, required this.report});
  final ClaimReport report;
  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {


  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final high = r.risks.where((x) => x.level == RiskLevel.high).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Rejection risk check')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            SCard(
              color: Palette.primarySoft,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('LIKELY TO BE PAID', style: AppTheme.label(color: Palette.inkDim)),
                  const SizedBox(height: 6),
                  Text(rupees(r.likelyPayable), style: AppTheme.money(36, color: Palette.heading)),
                  const SizedBox(height: 4),
                  Text('of ${rupees(r.claimed)} claimed',
                      style: AppTheme.body(14, color: Palette.inkDim)),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: r.claimed == 0 ? 0 : (r.likelyPayable / r.claimed).toDouble(),
                      minHeight: 10,
                      backgroundColor: Palette.primarySoft2,
                      color: Palette.ok,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '${rupees(r.atRisk)} at risk · $high issue${high == 1 ? '' : 's'} to fix',
                    style: AppTheme.body(15, w: FontWeight.w700, color: Palette.high),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () {
                SaathiVoice.i.speak(r.spokenSummary);
              },
              icon: const Icon(Icons.volume_up_rounded),
              label: Text('${T.listen} — summary'),
            ),
            const SizedBox(height: 20),
            for (final risk in r.risks) ...[
              _RiskCard(risk: risk),
              const SizedBox(height: 12),
            ],
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => ClaimSummaryScreen(report: r)),
              ),
              icon: const Icon(Icons.assignment_rounded),
              label: const Text('See pre-filled claim'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RiskCard extends StatelessWidget {
  const _RiskCard({required this.risk});
  final ClaimRisk risk;

  @override
  Widget build(BuildContext context) {
    final (fg, bg, icon, word) = switch (risk.level) {
      RiskLevel.high => (Palette.high, Palette.highBg, Icons.error_rounded, 'HIGH RISK'),
      RiskLevel.medium => (Palette.medium, Palette.mediumBg, Icons.warning_rounded, 'CHECK'),
      RiskLevel.ok => (Palette.ok, Palette.okBg, Icons.check_circle_rounded, 'OK'),
    };
    return SCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Row(
              children: [
                Icon(icon, color: fg, size: 20),
                const SizedBox(width: 8),
                Text(word, style: AppTheme.label(color: fg)),
                const Spacer(),
                if (risk.amountAtRisk > 0)
                  Text('− ${rupees(risk.amountAtRisk)}', style: AppTheme.money(15, color: fg)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(risk.title, style: AppTheme.body(17, w: FontWeight.w800, color: Palette.heading)),
                const SizedBox(height: 4),
                Text(risk.reason, style: AppTheme.body(14, color: Palette.ink)),
                if (risk.fix.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.lightbulb_outline_rounded, size: 18, color: Palette.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(risk.fix,
                            style: AppTheme.body(14, w: FontWeight.w700, color: Palette.primary)),
                      ),
                    ],
                  ),
                ],
                if (risk.clause.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(risk.clause, style: AppTheme.body(12, color: Palette.inkFaint)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
