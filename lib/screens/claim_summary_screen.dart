import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../models/claim_report.dart';
import '../widgets/cards.dart';

/// The pre-filled claim form and the papers still needed.
class ClaimSummaryScreen extends StatefulWidget {
  const ClaimSummaryScreen({super.key, required this.report});
  final ClaimReport report;
  @override
  State<ClaimSummaryScreen> createState() => _ClaimSummaryScreenState();
}

class _ClaimSummaryScreenState extends State<ClaimSummaryScreen> {
  // Redraw when the language changes or translated words arrive.
  void _redraw() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    AppState.i.addListener(_redraw);
  }

  @override
  void dispose() {
    AppState.i.removeListener(_redraw);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final left = r.pendingDocs.where((d) => !d.done).length;
    return Scaffold(
      appBar: AppBar(title: Text(T.claimForm)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Row(
              children: [
                Expanded(child: Text(T.claimFormCaps, style: AppTheme.label(color: Palette.inkDim))),
                SpeakerButton(text: () => r.spokenSummary, size: 40),
              ],
            ),
            const SizedBox(height: 8),
            SCard(
              child: Column(
                children: [
                  for (final f in r.fields)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 110,
                            child: Text(f.label, style: AppTheme.body(14, color: Palette.inkDim)),
                          ),
                          Expanded(
                            child: Text(f.value,
                                style: AppTheme.body(14, w: FontWeight.w700, color: Palette.heading)),
                          ),
                        ],
                      ),
                    ),
                  const Divider(height: 20),
                  Row(
                    children: [
                      Text(T.amountClaimed, style: AppTheme.body(14, color: Palette.inkDim)),
                      const Spacer(),
                      Text(rupees(r.claimed), style: AppTheme.money(18)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Text(T.docsNeeded, style: AppTheme.label(color: Palette.inkDim)),
                const Spacer(),
                Text(T.docsLeft(left),
                    style: AppTheme.body(13,
                        w: FontWeight.w800, color: left == 0 ? Palette.ok : Palette.high)),
              ],
            ),
            const SizedBox(height: 8),
            SCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (final d in r.pendingDocs)
                    CheckboxListTile(
                      value: d.done,
                      onChanged: (v) => setState(() => d.done = v ?? false),
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(
                        d.name,
                        style: AppTheme.body(15,
                            w: FontWeight.w600,
                            color: d.done ? Palette.inkDim : Palette.heading),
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
}
