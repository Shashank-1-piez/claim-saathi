import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/config.dart';
import '../core/theme.dart';

/// తె · हि · EN pill. Changing it re-renders the whole app in that language.
class LangSwitch extends StatelessWidget {
  const LangSwitch({super.key});

  static const _short = {'te-IN': 'తె', 'hi-IN': 'हि', 'en-IN': 'EN'};

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Palette.primarySoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final l in AppLang.options)
            GestureDetector(
              onTap: () => AppState.i.setLang(l),
              child: Container(
                constraints: const BoxConstraints(minWidth: 38, minHeight: 32),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: l.code == AppLang.current.code ? Palette.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _short[l.code] ?? l.short,
                  style: AppTheme.body(13,
                      w: FontWeight.w800,
                      color: l.code == AppLang.current.code ? Palette.onPrimary : Palette.inkDim),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
