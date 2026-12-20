import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/config.dart';
import '../core/theme.dart';

/// Language dropdown. The choice decides what the screen shows AND the
/// language Saathi listens and speaks in.
class LangSwitch extends StatelessWidget {
  const LangSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    final cur = AppLang.current;
    return PopupMenuButton<AppLang>(
      tooltip: T.language,
      onSelected: AppState.i.setLang,
      position: PopupMenuPosition.under,
      constraints: const BoxConstraints(minWidth: 200, maxHeight: 460),
      itemBuilder: (_) => [
        for (final l in AppLang.options)
          PopupMenuItem<AppLang>(
            value: l,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.label,
                          style: AppTheme.body(15, w: FontWeight.w700, color: Palette.heading)),
                      if (l.label != l.english)
                        Text(l.english, style: AppTheme.body(12, color: Palette.inkDim)),
                    ],
                  ),
                ),
                if (l.code == cur.code)
                  const Icon(Icons.check_rounded, color: Palette.primary, size: 20),
              ],
            ),
          ),
      ],
      child: Container(
        constraints: const BoxConstraints(minHeight: 36, maxWidth: 120),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: Palette.primarySoft,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.translate_rounded, size: 16, color: Palette.primary),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                cur.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.body(12.5, w: FontWeight.w800, color: Palette.heading),
              ),
            ),
            const Icon(Icons.arrow_drop_down_rounded, color: Palette.primary, size: 18),
          ],
        ),
      ),
    );
  }
}
