import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';

enum AppStatusTone { normal, late, absent, leave, neutral, gold }

/// Card container matching `.card` in `css/worktime.css`
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final Color? backgroundColor;
  final Color? borderColor;

  const AppCard({
    super.key,
    required this.child,
    this.padding,
    this.radius = AppColors.radiusLg,
    this.backgroundColor,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: padding ?? const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: backgroundColor ?? p.bgSurface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? p.borderSubtle),
        boxShadow: p.shadowCard,
      ),
      child: child,
    );
  }
}

/// KPI stat card matching `.stat-card` in `css/worktime.css`
class AppStatCard extends StatelessWidget {
  final String title;
  final String value;
  final String? trendText;
  final IconData? icon;
  final Color? iconColor;
  final Color? valueColor;
  final AppStatusTone trendTone;
  final double? valueFontSize;

  const AppStatCard({
    super.key,
    required this.title,
    required this.value,
    this.trendText,
    this.icon,
    this.iconColor,
    this.valueColor,
    this.trendTone = AppStatusTone.neutral,
    this.valueFontSize,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Color trendColor = p.textMuted;
    if (trendTone == AppStatusTone.normal) trendColor = p.statusNormalText;
    if (trendTone == AppStatusTone.late) trendColor = p.statusLateText;
    if (trendTone == AppStatusTone.absent) trendColor = p.statusAbsentText;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: p.bgSurface,
        borderRadius: BorderRadius.circular(AppColors.radiusLg),
        border: Border.all(color: p.borderSubtle),
        boxShadow: p.shadowCard,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: p.textMuted,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (icon != null)
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: p.bgSubtle,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, size: 16, color: iconColor ?? p.textSecondary),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: valueFontSize ?? 26,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
              height: 1.15,
              color: valueColor ?? p.textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            overflow: TextOverflow.ellipsis,
          ),
          if (trendText != null && trendText!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              trendText!,
              style: TextStyle(fontSize: 11.5, color: trendColor),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}

/// Pill badge matching `.badge` / `.badge-normal` / `.badge-late` / `.badge-absent` / `.badge-leave`
class AppStatusBadge extends StatelessWidget {
  final String label;
  final AppStatusTone tone;
  final bool showDot;
  final EdgeInsetsGeometry? padding;
  final double fontSize;

  const AppStatusBadge({
    super.key,
    required this.label,
    this.tone = AppStatusTone.normal,
    this.showDot = false,
    this.padding,
    this.fontSize = 11.5,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    late final Color bg;
    late final Color fg;
    late final Color border;

    switch (tone) {
      case AppStatusTone.normal:
        bg = p.statusNormalBg;
        fg = p.statusNormalText;
        border = p.statusNormalBorder;
        break;
      case AppStatusTone.late:
        bg = p.statusLateBg;
        fg = p.statusLateText;
        border = p.statusLateBorder;
        break;
      case AppStatusTone.absent:
        bg = p.statusAbsentBg;
        fg = p.statusAbsentText;
        border = p.statusAbsentBorder;
        break;
      case AppStatusTone.leave:
        bg = p.statusLeaveBg;
        fg = p.statusLeaveText;
        border = p.statusLeaveBorder;
        break;
      case AppStatusTone.gold:
        bg = p.chitGoldBg;
        fg = p.chitGoldDark;
        border = p.chitGoldBorder;
        break;
      case AppStatusTone.neutral:
        bg = p.bgSubtle;
        fg = p.textSecondary;
        border = p.borderSubtle;
        break;
    }

    return Container(
      padding: padding ?? const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppColors.radiusFull),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w600,
                color: fg,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              softWrap: true,
            ),
          ),
        ],
      ),
    );
  }
}

/// Portal badge matching `.brand-badge.portal-admin` and `.brand-badge.portal-employee`
class AppPortalBadge extends StatelessWidget {
  final bool isAdmin;
  final String? customLabel;

  const AppPortalBadge({
    super.key,
    required this.isAdmin,
    this.customLabel,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bg = isAdmin ? p.chitGoldBg : p.statusNormalBg;
    final fg = isAdmin ? (p.isDark ? p.chitGold : p.chitGoldDark) : p.statusNormalText;
    final border = isAdmin ? p.chitGoldBorder : p.statusNormalBorder;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppColors.radiusFull),
        border: Border.all(color: border),
      ),
      child: Text(
        customLabel ?? (isAdmin ? 'ADMIN PORTAL' : 'EMPLOYEE PORTAL'),
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
          color: fg,
        ),
      ),
    );
  }
}

/// Compact multi-round chip matching `.rounds-chip` in `css/worktime.css`
class AppRoundsChip extends StatelessWidget {
  final int roundCount;

  const AppRoundsChip({super.key, required this.roundCount});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: p.chitGoldBg,
        borderRadius: BorderRadius.circular(AppColors.radiusFull),
        border: Border.all(color: p.chitGoldBorder),
      ),
      child: Text(
        '$roundCount รอบ',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: p.isDark ? p.chitGold : p.chitGoldDark,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Page header row matching `.page-header-row` in `css/worktime.css`
class AppSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool centered;

  const AppSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.centered = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final titleBlock = Column(
      crossAxisAlignment: centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            color: p.textPrimary,
            height: 1.25,
          ),
          textAlign: centered ? TextAlign.center : TextAlign.start,
        ),
        if (subtitle != null && subtitle!.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: TextStyle(fontSize: 13, color: p.textMuted),
            textAlign: centered ? TextAlign.center : TextAlign.start,
          ),
        ],
      ],
    );

    if (centered || trailing == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: centered ? Center(child: titleBlock) : titleBlock,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: 16,
        runSpacing: 12,
        children: [
          titleBlock,
          trailing!,
        ],
      ),
    );
  }
}
