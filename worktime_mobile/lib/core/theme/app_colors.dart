import 'package:flutter/material.dart';

/// Design tokens ported 1:1 from `css/worktime.css` (`:root` and `[data-theme="dark"]`).
class AppColors {
  // ===========================================================================
  // Light Theme Tokens (:root)
  // ===========================================================================
  static const Color bgCanvas = Color(0xFFF8F9FA);
  static const Color bgSurface = Color(0xFFFFFFFF);
  static const Color bgSubtle = Color(0xFFF1F5F9);
  static const Color bgElevated = Color(0xFFFFFFFF);
  static const Color bgTertiary = Color(0xFFE2E8F0);
  static const Color bgHover = Color(0xFFF8FAFC);

  // Typography Colors (WCAG AA)
  static const Color textPrimary = Color(0xFF1E232A);
  static const Color textSecondary = Color(0xFF475569);
  static const Color textMuted = Color(0xFF64748B);
  static const Color textInverse = Color(0xFFFFFFFF);

  // Borders & Hairlines
  static const Color borderSubtle = Color(0xFFE2E8F0);
  static const Color borderStrong = Color(0xFFCBD5E1);
  static const Color borderFocus = Color(0xFF1E232A);

  // Brand & Chit Holding Accents
  static const Color brandPrimary = Color(0xFF1E232A);
  static const Color brandHover = Color(0xFF0F172A);
  static const Color brandActive = Color(0xFF020617);
  static const Color brandGold = Color(0xFFFBBF24);
  static const Color brandGoldHover = Color(0xFFCA8A04);
  static const Color brandGoldSoft = Color(0xFFFEF9C3);
  static const Color brandGoldBorder = Color(0xFFFDE047);
  static const Color brandGoldText = Color(0xFFCA8A04);

  // Status Indicators (Light)
  static const Color statusNormal = Color(0xFF10B981);
  static const Color statusNormalBg = Color(0xFFECFDF5);
  static const Color statusNormalText = Color(0xFF065F46);
  static const Color statusNormalBorder = Color(0xFFA7F3D0);

  static const Color statusLate = Color(0xFFF59E0B);
  static const Color statusLateBg = Color(0xFFFFFBEB);
  static const Color statusLateText = Color(0xFF92400E);
  static const Color statusLateBorder = Color(0xFFFDE68A);

  static const Color statusAbsent = Color(0xFFEF4444);
  static const Color statusAbsentBg = Color(0xFFFEF2F2);
  static const Color statusAbsentText = Color(0xFF991B1B);
  static const Color statusAbsentBorder = Color(0xFFFECACA);

  static const Color statusLeave = Color(0xFF3B82F6);
  static const Color statusLeaveBg = Color(0xFFEFF6FF);
  static const Color statusLeaveText = Color(0xFF1E40AF);
  static const Color statusLeaveBorder = Color(0xFFBFDBFE);

  // ===========================================================================
  // Dark Theme Tokens ([data-theme="dark"])
  // ===========================================================================
  static const Color darkBgCanvas = Color(0xFF090C10);
  static const Color darkBgSurface = Color(0xFF0F141C);
  static const Color darkBgSubtle = Color(0xFF161D28);
  static const Color darkBgElevated = Color(0xFF1A2230);
  static const Color darkBgTertiary = Color(0xFF232E3F);
  static const Color darkBgHover = Color(0xFF141B26);

  static const Color darkTextPrimary = Color(0xFFF1F5F9);
  static const Color darkTextSecondary = Color(0xFFCBD5E1);
  static const Color darkTextMuted = Color(0xFF94A3B8);
  static const Color darkTextInverse = Color(0xFF090C10);

  static const Color darkBorderSubtle = Color(0xFF1E293B);
  static const Color darkBorderStrong = Color(0xFF334155);
  static const Color darkBorderFocus = Color(0xFFF8FAFC);

  static const Color darkBrandPrimary = Color(0xFFFBBF24);
  static const Color darkBrandHover = Color(0xFFF59E0B);
  static const Color darkBrandActive = Color(0xFFD97706);
  static const Color darkGoldBg = Color(0x24FBBF24); // rgba(251, 191, 36, 0.14)
  static const Color darkGoldBorder = Color(0x59FBBF24); // rgba(251, 191, 36, 0.35)

  static const Color darkStatusNormalBg = Color(0x1F10B981);
  static const Color darkStatusNormalText = Color(0xFF34D399);
  static const Color darkStatusNormalBorder = Color(0x4710B981);

  static const Color darkStatusLateBg = Color(0x1FF59E0B);
  static const Color darkStatusLateText = Color(0xFFFBBF24);
  static const Color darkStatusLateBorder = Color(0x47F59E0B);

  static const Color darkStatusAbsentBg = Color(0x1FEF4444);
  static const Color darkStatusAbsentText = Color(0xFFF87171);
  static const Color darkStatusAbsentBorder = Color(0x47EF4444);

  static const Color darkStatusLeaveBg = Color(0x1F3B82F6);
  static const Color darkStatusLeaveText = Color(0xFF60A5FA);
  static const Color darkStatusLeaveBorder = Color(0x473B82F6);

  // ===========================================================================
  // Spacing, Radii & Layout Constants
  // ===========================================================================
  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 16;
  static const double spaceLg = 24;
  static const double spaceXl = 32;
  static const double space2xl = 48;

  static const double radiusXs = 6;
  static const double radiusSm = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 16;
  static const double radiusXl = 20;
  static const double radiusFull = 9999;

  static const double sidebarWidth = 264;
  static const double headerHeight = 72;
  static const double contentMaxWidth = 1360;
  static const double mobileBreakpoint = 768;
  static const double tabletBreakpoint = 1024;
}

/// Theme-aware palette matching `css/worktime.css` Light & Dark tokens.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  final bool isDark;
  final Color bgCanvas;
  final Color bgSurface;
  final Color bgSubtle;
  final Color bgElevated;
  final Color bgTertiary;
  final Color bgHover;

  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color textInverse;

  final Color borderSubtle;
  final Color borderStrong;
  final Color borderFocus;

  final Color brandPrimary;
  final Color brandHover;
  final Color chitGold;
  final Color chitGoldDark;
  final Color chitGoldBg;
  final Color chitGoldBorder;

  final Color statusNormal;
  final Color statusNormalBg;
  final Color statusNormalText;
  final Color statusNormalBorder;

  final Color statusLate;
  final Color statusLateBg;
  final Color statusLateText;
  final Color statusLateBorder;

  final Color statusAbsent;
  final Color statusAbsentBg;
  final Color statusAbsentText;
  final Color statusAbsentBorder;

  final Color statusLeave;
  final Color statusLeaveBg;
  final Color statusLeaveText;
  final Color statusLeaveBorder;

  final List<BoxShadow> shadowSubtle;
  final List<BoxShadow> shadowCard;
  final List<BoxShadow> shadowElevated;

  const AppPalette({
    required this.isDark,
    required this.bgCanvas,
    required this.bgSurface,
    required this.bgSubtle,
    required this.bgElevated,
    required this.bgTertiary,
    required this.bgHover,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.textInverse,
    required this.borderSubtle,
    required this.borderStrong,
    required this.borderFocus,
    required this.brandPrimary,
    required this.brandHover,
    required this.chitGold,
    required this.chitGoldDark,
    required this.chitGoldBg,
    required this.chitGoldBorder,
    required this.statusNormal,
    required this.statusNormalBg,
    required this.statusNormalText,
    required this.statusNormalBorder,
    required this.statusLate,
    required this.statusLateBg,
    required this.statusLateText,
    required this.statusLateBorder,
    required this.statusAbsent,
    required this.statusAbsentBg,
    required this.statusAbsentText,
    required this.statusAbsentBorder,
    required this.statusLeave,
    required this.statusLeaveBg,
    required this.statusLeaveText,
    required this.statusLeaveBorder,
    required this.shadowSubtle,
    required this.shadowCard,
    required this.shadowElevated,
  });

  static const AppPalette light = AppPalette(
    isDark: false,
    bgCanvas: AppColors.bgCanvas,
    bgSurface: AppColors.bgSurface,
    bgSubtle: AppColors.bgSubtle,
    bgElevated: AppColors.bgElevated,
    bgTertiary: AppColors.bgTertiary,
    bgHover: AppColors.bgHover,
    textPrimary: AppColors.textPrimary,
    textSecondary: AppColors.textSecondary,
    textMuted: AppColors.textMuted,
    textInverse: AppColors.textInverse,
    borderSubtle: AppColors.borderSubtle,
    borderStrong: AppColors.borderStrong,
    borderFocus: AppColors.borderFocus,
    brandPrimary: AppColors.brandPrimary,
    brandHover: AppColors.brandHover,
    chitGold: AppColors.brandGold,
    chitGoldDark: AppColors.brandGoldHover,
    chitGoldBg: AppColors.brandGoldSoft,
    chitGoldBorder: AppColors.brandGoldBorder,
    statusNormal: AppColors.statusNormal,
    statusNormalBg: AppColors.statusNormalBg,
    statusNormalText: AppColors.statusNormalText,
    statusNormalBorder: AppColors.statusNormalBorder,
    statusLate: AppColors.statusLate,
    statusLateBg: AppColors.statusLateBg,
    statusLateText: AppColors.statusLateText,
    statusLateBorder: AppColors.statusLateBorder,
    statusAbsent: AppColors.statusAbsent,
    statusAbsentBg: AppColors.statusAbsentBg,
    statusAbsentText: AppColors.statusAbsentText,
    statusAbsentBorder: AppColors.statusAbsentBorder,
    statusLeave: AppColors.statusLeave,
    statusLeaveBg: AppColors.statusLeaveBg,
    statusLeaveText: AppColors.statusLeaveText,
    statusLeaveBorder: AppColors.statusLeaveBorder,
    shadowSubtle: [
      BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1)),
    ],
    shadowCard: [
      BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1)),
      BoxShadow(color: Color(0x080F172A), blurRadius: 12, offset: Offset(0, 4)),
    ],
    shadowElevated: [
      BoxShadow(color: Color(0x140F172A), blurRadius: 32, spreadRadius: -4, offset: Offset(0, 12)),
      BoxShadow(color: Color(0x0A0F172A), blurRadius: 12, spreadRadius: -2, offset: Offset(0, 4)),
    ],
  );

  static const AppPalette dark = AppPalette(
    isDark: true,
    bgCanvas: AppColors.darkBgCanvas,
    bgSurface: AppColors.darkBgSurface,
    bgSubtle: AppColors.darkBgSubtle,
    bgElevated: AppColors.darkBgElevated,
    bgTertiary: AppColors.darkBgTertiary,
    bgHover: AppColors.darkBgHover,
    textPrimary: AppColors.darkTextPrimary,
    textSecondary: AppColors.darkTextSecondary,
    textMuted: AppColors.darkTextMuted,
    textInverse: AppColors.darkTextInverse,
    borderSubtle: AppColors.darkBorderSubtle,
    borderStrong: AppColors.darkBorderStrong,
    borderFocus: AppColors.darkBorderFocus,
    brandPrimary: AppColors.darkBrandPrimary,
    brandHover: AppColors.darkBrandHover,
    chitGold: AppColors.brandGold,
    chitGoldDark: AppColors.darkBrandHover,
    chitGoldBg: AppColors.darkGoldBg,
    chitGoldBorder: AppColors.darkGoldBorder,
    statusNormal: AppColors.statusNormal,
    statusNormalBg: AppColors.darkStatusNormalBg,
    statusNormalText: AppColors.darkStatusNormalText,
    statusNormalBorder: AppColors.darkStatusNormalBorder,
    statusLate: AppColors.statusLate,
    statusLateBg: AppColors.darkStatusLateBg,
    statusLateText: AppColors.darkStatusLateText,
    statusLateBorder: AppColors.darkStatusLateBorder,
    statusAbsent: AppColors.statusAbsent,
    statusAbsentBg: AppColors.darkStatusAbsentBg,
    statusAbsentText: AppColors.darkStatusAbsentText,
    statusAbsentBorder: AppColors.darkStatusAbsentBorder,
    statusLeave: AppColors.statusLeave,
    statusLeaveBg: AppColors.darkStatusLeaveBg,
    statusLeaveText: AppColors.darkStatusLeaveText,
    statusLeaveBorder: AppColors.darkStatusLeaveBorder,
    shadowSubtle: [
      BoxShadow(color: Color(0x73000000), blurRadius: 2, offset: Offset(0, 1)),
    ],
    shadowCard: [
      BoxShadow(color: Color(0x80000000), blurRadius: 3, offset: Offset(0, 1)),
      BoxShadow(color: Color(0x59000000), blurRadius: 16, offset: Offset(0, 6)),
    ],
    shadowElevated: [
      BoxShadow(color: Color(0xB3000000), blurRadius: 44, offset: Offset(0, 20)),
    ],
  );

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return t < 0.5 ? this : other;
  }
}

extension AppPaletteContext on BuildContext {
  AppPalette get palette {
    final ext = Theme.of(this).extension<AppPalette>();
    if (ext != null) return ext;
    return Theme.of(this).brightness == Brightness.dark
        ? AppPalette.dark
        : AppPalette.light;
  }
}
