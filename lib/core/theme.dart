import 'package:flutter/material.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  COLOURS — the ONLY place colours are defined. Screens use Palette.<role>.
//  To re-theme the whole app, change this one line to another palette below:
typedef Palette = SlatePalette;
// ═══════════════════════════════════════════════════════════════════════════

/// Blue-slate (default). Deep #071C27 → #245568 → #477C8B → #91B3B9 → #DCE9E8.
/// Calm, bank/hospital trust; keeps red/orange/green risk colours distinct.
abstract final class SlatePalette {
  // Brand
  static const primary = Color(0xFF245568); // buttons, active icons, mic
  static const onPrimary = Color(0xFFFFFFFF);
  static const primarySoft = Color(0xFFE3ECE8); // soft tinted cards
  static const primarySoft2 = Color(0xFFCCDAD6); // user chat bubble, tracks

  // Neutrals
  static const bg = Color(0xFFFAF6EF); // screen background: warm cream, as the splash
  static const surface = Color(0xFFFFFFFF); // cards, bars
  static const heading = Color(0xFF071C27); // titles
  static const ink = Color(0xFF123747); // body text
  static const inkDim = Color(0xFF52666E); // secondary text (readable on white + soft)
  static const inkFaint = Color(0xFF91B3B9); // hints, decoration only
  static const hairline = Color(0xFFEAE2D4); // borders, dividers
  static const shadowBase = Color(0xFF071C27);

  // Status (risk levels; always shown with an icon + word too)
  static const high = Color(0xFFD92D20);
  static const highBg = Color(0xFFFFF1F0);
  static const medium = Color(0xFFB54708);
  static const mediumBg = Color(0xFFFFF8EB);
  static const ok = Color(0xFF079455);
  static const okBg = Color(0xFFECFDF3);

  static const orb = [Color(0xFF9FE4D9), Color(0xFF245568)];
  static final shadow = shadowBase.withValues(alpha: 0.05);

  // Brand accents (from the logo): deep teal status card, orange highlight.
  static const deep = Color(0xFF0B2A36);
  static const deep2 = Color(0xFF1D5466);
  static const gold = Color(0xFFE88A2D); // the logo's orange
  static const onDeepDim = Color(0xFFB7CFD3);
  static const hero = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [deep, deep2],
  );
}

/// Alternative: light indigo + lavender (the previous default).
abstract final class IndigoPalette {
  // Brand
  static const primary = Color(0xFF5B5BD6); // buttons, active icons, mic
  static const onPrimary = Color(0xFFFFFFFF); // text/icons on primary
  static const primarySoft = Color(0xFFEFEFFC); // soft tinted surfaces
  static const primarySoft2 = Color(0xFFDDDDF8); // user chat bubble, tracks

  // Neutrals
  static const bg = Color(0xFFFAFAFD); // screen background
  static const surface = Color(0xFFFFFFFF); // cards, bars
  static const heading = Color(0xFF1E1C3A); // titles
  static const ink = Color(0xFF2C2A42); // body text
  static const inkDim = Color(0xFF6C6A82); // secondary text
  static const inkFaint = Color(0xFFA4A2B8); // hints, inactive tabs
  static const hairline = Color(0xFFECEBF4); // borders, dividers
  static const shadowBase = Color(0xFF1E1C3A);

  // Status (risk levels; always shown with an icon + word too)
  static const high = Color(0xFFD92D20);
  static const highBg = Color(0xFFFFF1F0);
  static const medium = Color(0xFFB54708);
  static const mediumBg = Color(0xFFFFF8EB);
  static const ok = Color(0xFF079455);
  static const okBg = Color(0xFFECFDF3);

  static const orb = [Color(0xFFB4B4F4), Color(0xFF5B5BD6)];
  static final shadow = shadowBase.withValues(alpha: 0.05);
}

/// Alternative: warm rose + blush.
abstract final class RosePalette {
  static const primary = Color(0xFFC2416B);
  static const onPrimary = Color(0xFFFFFFFF);
  static const primarySoft = Color(0xFFFCEFF3);
  static const primarySoft2 = Color(0xFFF7D9E3);
  static const bg = Color(0xFFFDFAFB);
  static const surface = Color(0xFFFFFFFF);
  static const heading = Color(0xFF2A1A20);
  static const ink = Color(0xFF3A2A30);
  static const inkDim = Color(0xFF7A6870);
  static const inkFaint = Color(0xFFB8A8AE);
  static const hairline = Color(0xFFF1E8EB);
  static const shadowBase = Color(0xFF2A1A20);
  static const high = Color(0xFFD92D20);
  static const highBg = Color(0xFFFFF1F0);
  static const medium = Color(0xFFB54708);
  static const mediumBg = Color(0xFFFFF8EB);
  static const ok = Color(0xFF079455);
  static const okBg = Color(0xFFECFDF3);
  static const orb = [Color(0xFFF0B4C6), Color(0xFFC2416B)];
  static final shadow = shadowBase.withValues(alpha: 0.05);
}

/// Alternative: classic blue (the earlier look).
abstract final class BluePalette {
  static const primary = Color(0xFF2F6FED);
  static const onPrimary = Color(0xFFFFFFFF);
  static const primarySoft = Color(0xFFEEF4FF);
  static const primarySoft2 = Color(0xFFDCE8FF);
  static const bg = Color(0xFFF8FAFD);
  static const surface = Color(0xFFFFFFFF);
  static const heading = Color(0xFF1F2A44);
  static const ink = Color(0xFF283244);
  static const inkDim = Color(0xFF667085);
  static const inkFaint = Color(0xFF98A2B3);
  static const hairline = Color(0xFFE7ECF3);
  static const shadowBase = Color(0xFF1F2A44);
  static const high = Color(0xFFD92D20);
  static const highBg = Color(0xFFFFF1F0);
  static const medium = Color(0xFFB54708);
  static const mediumBg = Color(0xFFFFF8EB);
  static const ok = Color(0xFF079455);
  static const okBg = Color(0xFFECFDF3);
  static const orb = [Color(0xFF8DB4FF), Color(0xFF2F6FED)];
  static final shadow = shadowBase.withValues(alpha: 0.05);
}

class AppTheme {
  static const _bodyFont = 'Manrope';
  static const _headingFont = 'BricolageGrotesque';

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorSchemeSeed: Palette.primary,
      fontFamily: _bodyFont,
    );
    return base.copyWith(
      scaffoldBackgroundColor: Palette.bg,
      textTheme: base.textTheme
          .apply(fontFamily: _bodyFont, bodyColor: Palette.ink, displayColor: Palette.heading),
      appBarTheme: AppBarTheme(
        backgroundColor: Palette.bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: Palette.heading,
        titleTextStyle: h(18),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: Palette.primary,
          minimumSize: const Size.fromHeight(56),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: body(16, w: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: Palette.heading,
          minimumSize: const Size.fromHeight(56),
          side: const BorderSide(color: Palette.hairline, width: 1.5),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: body(16, w: FontWeight.w700),
        ),
      ),
    );
  }

  static TextStyle h(double size, {Color color = Palette.heading}) => TextStyle(
        fontFamily: _headingFont,
        fontSize: size,
        fontWeight: FontWeight.w800,
        color: color,
        letterSpacing: -0.6,
        height: 1.1,
      );

  static TextStyle body(double size,
          {FontWeight w = FontWeight.w500, Color color = Palette.ink}) =>
      TextStyle(fontFamily: _bodyFont, fontSize: size, fontWeight: w, color: color, height: 1.4);

  static TextStyle label({Color color = Palette.inkFaint}) => TextStyle(
        fontFamily: _bodyFont,
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: color,
        letterSpacing: 1.2,
      );

  static TextStyle money(double size, {Color color = Palette.heading}) => TextStyle(
        fontFamily: _bodyFont,
        fontSize: size,
        fontWeight: FontWeight.w800,
        color: color,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}

/// White rounded card used across screens.
class SCard extends StatelessWidget {
  const SCard({super.key, required this.child, this.padding, this.color, this.onTap});
  final Widget child;
  final EdgeInsets? padding;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(20);
    return Material(
      color: color ?? Palette.surface,
      borderRadius: r,
      child: InkWell(
        borderRadius: r,
        onTap: onTap,
        child: Container(
          padding: padding ?? const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: r,
            border: Border.all(color: Palette.hairline),
            boxShadow: [BoxShadow(color: Palette.shadow, blurRadius: 16, offset: const Offset(0, 6))],
          ),
          child: child,
        ),
      ),
    );
  }
}

String rupees(num v) {
  final s = v.round().toString();
  if (s.length <= 3) return '₹$s';
  final last3 = s.substring(s.length - 3);
  var rest = s.substring(0, s.length - 3);
  final parts = <String>[];
  while (rest.length > 2) {
    parts.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) parts.insert(0, rest);
  return '₹${parts.join(',')},$last3';
}
