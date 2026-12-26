import 'dart:ui';

import 'package:flutter/material.dart';

/// Soft gradient background with a few blurred light blobs.
class LiquidBackground extends StatelessWidget {
  final Widget child;

  const LiquidBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final colors = isDark
        ? const [Color(0xFF1B1412), Color(0xFF2A1E1A), Color(0xFF141A22)]
        : const [Color(0xFFFBF3EC), Color(0xFFF2E3D8), Color(0xFFE4E9F3)];

    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors,
            ),
          ),
        ),
        Positioned(
          top: -90,
          right: -70,
          child: _LightBlob(
            size: 280,
            color: isDark ? const Color(0x55D7A27A) : const Color(0x77E8B9A0),
          ),
        ),
        Positioned(
          bottom: -110,
          left: -90,
          child: _LightBlob(
            size: 320,
            color: isDark ? const Color(0x553E5C76) : const Color(0x77B7C9E2),
          ),
        ),
        child,
      ],
    );
  }
}

class _LightBlob extends StatelessWidget {
  final double size;
  final Color color;

  const _LightBlob({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
      ),
    );
  }
}

/// A frosted-glass surface. Blurs whatever is behind it.
class GlassCard extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? tint;
  final double blur;

  const GlassCard({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.onLongPress,
    this.tint,
    this.blur = 18,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final fill =
        tint ??
        (isDark
            ? Colors.white.withValues(alpha: 0.10)
            : Colors.white.withValues(alpha: 0.50));
    final edge = Colors.white.withValues(alpha: isDark ? 0.22 : 0.70);

    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            borderRadius: borderRadius,
            child: Container(
              padding: padding,
              decoration: BoxDecoration(
                color: fill,
                borderRadius: borderRadius,
                border: Border.all(color: edge, width: 1),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
