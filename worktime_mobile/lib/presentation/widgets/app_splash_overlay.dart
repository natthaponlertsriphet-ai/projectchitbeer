import 'dart:async';
import 'package:flutter/material.dart';

/// Branded 3-second Splash Overlay matching the iOS/Web CHITHOLE Splash Screen
/// (circular gold-ring emblem only, subtle radial glow, smooth spring-in & fade-out).
class AppSplashOverlay extends StatefulWidget {
  final Widget child;

  const AppSplashOverlay({super.key, required this.child});

  @override
  State<AppSplashOverlay> createState() => _AppSplashOverlayState();
}

class _AppSplashOverlayState extends State<AppSplashOverlay>
    with TickerProviderStateMixin {
  bool _visible = true;
  bool _fadingOut = false;

  late final AnimationController _enterCtrl;
  late final Animation<double> _enterScale;
  late final Animation<double> _enterOpacity;

  Timer? _holdTimer;
  Timer? _removeTimer;

  @override
  void initState() {
    super.initState();
    _enterCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _enterScale = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(parent: _enterCtrl, curve: Curves.easeOutCubic),
    );
    _enterOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _enterCtrl, curve: Curves.easeOutCubic),
    );
    _enterCtrl.forward();

    _holdTimer = Timer(const Duration(milliseconds: 3000), () {
      if (!mounted) return;
      setState(() => _fadingOut = true);
      _removeTimer = Timer(const Duration(milliseconds: 460), () {
        if (!mounted) return;
        setState(() => _visible = false);
      });
    });
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _removeTimer?.cancel();
    _enterCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return widget.child;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgBase = isDark ? const Color(0xFF090C10) : const Color(0xFFF8F9FA);

    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        IgnorePointer(
          ignoring: _fadingOut,
          child: AnimatedOpacity(
            opacity: _fadingOut ? 0.0 : 1.0,
            duration: const Duration(milliseconds: 440),
            curve: Curves.easeOutCubic,
            child: AnimatedScale(
              scale: _fadingOut ? 1.045 : 1.0,
              duration: const Duration(milliseconds: 440),
              curve: Curves.easeOutCubic,
              child: ColoredBox(
                color: bgBase,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0, -0.06),
                      radius: 0.65,
                      colors: [
                        const Color(0xFFFBBF24)
                            .withValues(alpha: isDark ? 0.16 : 0.14),
                        bgBase.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                  child: Center(
                    child: AnimatedBuilder(
                      animation: _enterCtrl,
                      builder: (context, child) {
                        return Opacity(
                          opacity: _enterOpacity.value,
                          child: Transform.scale(
                            scale: _enterScale.value,
                            child: child,
                          ),
                        );
                      },
                      child: Container(
                        width: 164,
                        height: 164,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0xFFFDE047),
                              Color(0xFFFBBF24),
                              Color(0xFFD97706),
                            ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFFBBF24)
                                  .withValues(alpha: 0.28),
                              blurRadius: 44,
                              offset: const Offset(0, 16),
                            ),
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.16),
                              blurRadius: 18,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/chithole-splash-logo.webp',
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
