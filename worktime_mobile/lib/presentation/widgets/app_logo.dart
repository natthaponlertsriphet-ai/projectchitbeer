import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../core/theme/app_colors.dart';

/// Renders the Chit Holding SVG logo, automatically switching between
/// `assets/chitholding-logo.svg` (light) and `assets/chitholding-logo-white.svg` (dark).
class ChitHoldingLogo extends StatelessWidget {
  final double height;
  final double? maxWidth;

  const ChitHoldingLogo({
    super.key,
    this.height = 36,
    this.maxWidth,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = context.palette.isDark;
    final assetPath = isDark
        ? 'assets/chitholding-logo-white.svg'
        : 'assets/chitholding-logo.svg';

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: height,
        maxWidth: maxWidth ?? height * 5.6,
      ),
      child: SvgPicture.asset(
        assetPath,
        height: height,
        fit: BoxFit.contain,
        semanticsLabel: 'Chit Holding',
        placeholderBuilder: (_) => Text(
          'CHIT HOLDING',
          style: TextStyle(
            fontSize: height * 0.48,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
            color: context.palette.textPrimary,
          ),
        ),
      ),
    );
  }
}
