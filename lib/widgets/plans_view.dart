import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../models/policy.dart';
import 'cards.dart';

enum _PlanFilter { all, family, senior, budget, noCap }

/// All insurance plans across partner insurers, INSIDE the main screen (no pop-up sheets).
/// Saathi opens it when the family asks what insurances there are, and pins the plan it
/// suggests with the reason.
class PlansView extends StatefulWidget {
  const PlansView({
    super.key,
    required this.suggestId,
    required this.suggestWhy,
    required this.onClose,
    required this.onBuy,
    required this.onHave,
  });

  final String? suggestId;
  final String suggestWhy;
  final VoidCallback onClose;
  final void Function(Plan plan) onBuy;
  final void Function(Plan plan, DateTime since) onHave;

  @override
  State<PlansView> createState() => _PlansViewState();
}

class _PlansViewState extends State<PlansView> {
  _PlanFilter _filter = _PlanFilter.all;

  bool _matches(Plan p) => switch (_filter) {
        _PlanFilter.all => true,
        _PlanFilter.family => p.id == 'family' || p.id == 'nocap' || p.id == 'joint',
        _PlanFilter.senior => p.id == 'senior' || p.id == 'joint',
        _PlanFilter.budget => p.premiumPerYear <= 6000,
        _PlanFilter.noCap => !p.hasRoomLimit,
      };

  @override
  Widget build(BuildContext context) {
    final ordered = [
      for (final p in Plan.all) if (p.id == widget.suggestId) p,
      for (final p in Plan.all) if (p.id != widget.suggestId) p,
    ];
    final plans = [
      for (final p in ordered)
        if (_matches(p)) p,
    ];
    final chips = [
      (_PlanFilter.all, T.filterAll),
      (_PlanFilter.family, T.filterFamily),
      (_PlanFilter.senior, T.filterSenior),
      (_PlanFilter.budget, T.filterBudget),
      (_PlanFilter.noCap, T.filterNoCap),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: T.back,
              onPressed: widget.onClose,
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            Expanded(child: Text(T.insurances, style: AppTheme.h(22))),
          ],
        ),
        if (widget.suggestId == null && AppState.i.policy == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.mic_none_rounded, color: Palette.primary, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(T.suggestHint, style: AppTheme.body(14, color: Palette.inkDim)),
                ),
              ],
            ),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              for (final (f, label) in chips) ...[
                ChoiceChip(
                  label: Text(label),
                  selected: _filter == f,
                  showCheckmark: false,
                  selectedColor: Palette.primary,
                  backgroundColor: Palette.surface,
                  side: const BorderSide(color: Palette.primarySoft2),
                  labelStyle: AppTheme.body(13,
                      w: FontWeight.w700,
                      color: _filter == f ? Palette.onPrimary : Palette.heading),
                  onSelected: (_) => setState(() => _filter = f),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        for (final p in plans) ...[
          PlanTile(
            key: ValueKey('plan-${p.id}'),
            plan: p,
            suggested: p.id == widget.suggestId,
            why: p.id == widget.suggestId ? widget.suggestWhy : '',
            onBuy: () => widget.onBuy(p),
            onHave: (since) => widget.onHave(p, since),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class PlanTile extends StatefulWidget {
  const PlanTile({
    super.key,
    required this.plan,
    required this.suggested,
    required this.why,
    required this.onBuy,
    required this.onHave,
  });

  final Plan plan;
  final bool suggested;
  final String why;
  final VoidCallback onBuy;
  final void Function(DateTime since) onHave;

  @override
  State<PlanTile> createState() => _PlanTileState();
}

enum _Ask { none, buy, have }

class _PlanTileState extends State<PlanTile> {
  _Ask _ask = _Ask.none;
  bool _pays = false;

  // Rough start date from "how long ago" chips: no date-picker pop-up.
  static const _monthsAgo = [0, 6, 18, 30, 42];

  @override
  Widget build(BuildContext context) {
    final p = widget.plan;
    final owned = AppState.i.policy?.plan.id == p.id;
    final price = '${rupees(p.premiumPerYear)}${T.perYear}';
    return Container(
      decoration: widget.suggested
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Palette.primary, width: 2),
            )
          : null,
      child: SCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.suggested) ...[
              Row(
                children: [
                  const Icon(Icons.star_rounded, color: Palette.primary, size: 18),
                  const SizedBox(width: 4),
                  Text(T.suggested, style: AppTheme.label(color: Palette.primary)),
                ],
              ),
              if (widget.why.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 8),
                  child: Text(widget.why,
                      style: AppTheme.body(14, w: FontWeight.w600, color: Palette.ink)),
                ),
            ],
            if (owned)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(T.owned, style: AppTheme.label(color: Palette.ok)),
              ),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.name,
                          style: AppTheme.body(18, w: FontWeight.w800, color: Palette.heading)),
                      Text('${p.insurer} · ${p.forWhom}',
                          style: AppTheme.body(13, color: Palette.inkDim)),
                    ],
                  ),
                ),
                SpeakerButton(
                  id: 'plan:${p.id}',
                  text: () => '${planSentence(p)} ${p.hasRoomLimit ? T.roomTip : T.noRoomCapTip}',
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _stat(T.cost, price),
                const SizedBox(width: 8),
                _stat(T.cover, rupees(p.sumInsured)),
                const SizedBox(width: 8),
                _stat(T.roomDay, p.hasRoomLimit ? rupees(p.roomRentPerDay) : T.noRoomCap),
              ],
            ),
            if (p.coPayPct > 0) ...[
              const SizedBox(height: 8),
              Text(T.coPayNote(p.coPayPct),
                  style: AppTheme.body(13, w: FontWeight.w700, color: Palette.medium)),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _pays = !_pays),
                icon: Icon(_pays ? Icons.expand_less_rounded : Icons.expand_more_rounded),
                label: Text(T.whatWouldPay),
              ),
            ),
            if (_pays) ...[PayoutCard(plan: p), const SizedBox(height: 8)],
            if (!owned) _actions(p, price),
          ],
        ),
      ),
    );
  }

  Widget _actions(Plan p, String price) => switch (_ask) {
        _Ask.none => Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () => setState(() => _ask = _Ask.buy),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  child: Text(T.choose, textAlign: TextAlign.center),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(() => _ask = _Ask.have),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  child: Text(T.iHaveThis, textAlign: TextAlign.center),
                ),
              ),
            ],
          ),
        _Ask.buy => _box(
            children: [
              Text(T.confirmBuy(p.name, price),
                  style: AppTheme.body(16, w: FontWeight.w800, color: Palette.heading)),
              Text(T.demoNoPayment, style: AppTheme.body(13, color: Palette.inkDim)),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(onPressed: widget.onBuy, child: Text(T.confirm)),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () => setState(() => _ask = _Ask.none),
                    child: Text(T.cancel),
                  ),
                ],
              ),
            ],
          ),
        _Ask.have => _box(
            children: [
              Text(T.policyStartQ,
                  style: AppTheme.body(16, w: FontWeight.w800, color: Palette.heading)),
              Text(T.policyStartWhy, style: AppTheme.body(13, color: Palette.inkDim)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var k = 0; k < _monthsAgo.length; k++)
                    ActionChip(
                      label: Text(T.startedAgo[k]),
                      onPressed: () {
                        final now = DateTime.now();
                        widget.onHave(DateTime(now.year, now.month - _monthsAgo[k], now.day));
                      },
                    ),
                ],
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => _ask = _Ask.none),
                  child: Text(T.cancel),
                ),
              ),
            ],
          ),
      };

  Widget _box({required List<Widget> children}) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Palette.primarySoft,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );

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
