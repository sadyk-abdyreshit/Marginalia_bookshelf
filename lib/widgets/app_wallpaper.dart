import 'dart:math';

import 'package:flutter/material.dart';

import '../services/app_settings.dart';

class WallpaperPreset {
  final String id;
  final String nameKey;

  /// An image file, or null for a painted background.
  final String? asset;
  final List<Color> colors;
  final bool stars;
  final bool isDark;

  /// How much black to lay over the background (0 to 1).
  final double dim;

  const WallpaperPreset({
    required this.id,
    required this.nameKey,
    required this.colors,
    required this.isDark,
    this.asset,
    this.stars = false,
    this.dim = 0,
  });

  Color get textColor => isDark ? Colors.white : const Color(0xFF2B2118);
  Color get mutedTextColor => isDark ? Colors.white70 : const Color(0xFF5A4A3A);
  Color get shadowColor =>
      isDark ? const Color(0x99000000) : Colors.transparent;
  Color get barColor =>
      isDark ? const Color(0xE61F3129) : const Color(0xE6FFF8EA);
  Color get accentColor =>
      isDark ? const Color(0xFFF6E7C1) : const Color(0xFF6D4C41);
  Color get onAccentColor => isDark ? const Color(0xFF3E2723) : Colors.white;
}

const wallpaperPresets = <WallpaperPreset>[
  WallpaperPreset(
    id: 'tropical',
    nameKey: 'wallpaperTropical',
    asset: 'assets/images/wallpaper.png',
    colors: [Color(0xFF0E1A14), Color(0xFF1F3129)],
    isDark: true,
    dim: 0.15,
  ),
  WallpaperPreset(
    id: 'midnight',
    nameKey: 'wallpaperMidnight',
    colors: [Color(0xFF0B1026), Color(0xFF1B2A4E)],
    isDark: true,
    stars: true,
  ),
  WallpaperPreset(
    id: 'dusk',
    nameKey: 'wallpaperDusk',
    colors: [Color(0xFF2A1B3D), Color(0xFF6B3A55)],
    isDark: true,
  ),
  WallpaperPreset(
    id: 'paper',
    nameKey: 'wallpaperPaper',
    colors: [Color(0xFFF7EFDC), Color(0xFFE6D3AE)],
    isDark: false,
  ),
];

WallpaperPreset wallpaperById(String id) => wallpaperPresets.firstWhere(
  (preset) => preset.id == id,
  orElse: () => wallpaperPresets.first,
);

/// The background for the whole app. It follows the chosen wallpaper.
class AppWallpaper extends StatelessWidget {
  final Widget child;

  const AppWallpaper({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) {
        final preset = wallpaperById(AppSettings.instance.wallpaperId);
        return Stack(
          fit: StackFit.expand,
          children: [
            WallpaperBackdrop(preset: preset),
            child,
          ],
        );
      },
    );
  }
}

/// Draws one wallpaper. Used full-screen and as the small previews in Settings.
class WallpaperBackdrop extends StatelessWidget {
  final WallpaperPreset preset;
  final int cacheWidth;

  const WallpaperBackdrop({
    super.key,
    required this.preset,
    this.cacheWidth = 1080,
  });

  @override
  Widget build(BuildContext context) {
    final asset = preset.asset;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (asset != null)
          Image.asset(
            asset,
            fit: BoxFit.cover,
            cacheWidth: cacheWidth,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) => _gradient(),
          )
        else
          _gradient(),
        if (preset.stars)
          const RepaintBoundary(child: CustomPaint(painter: _StarsPainter())),
        if (preset.dim > 0)
          ColoredBox(color: Colors.black.withValues(alpha: preset.dim)),
      ],
    );
  }

  Widget _gradient() {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: preset.colors,
        ),
      ),
    );
  }
}

class _StarsPainter extends CustomPainter {
  const _StarsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // A fixed seed, so the stars are in the same places every time.
    final random = Random(7);
    final paint = Paint();
    for (var i = 0; i < 90; i++) {
      paint.color = Colors.white.withValues(
        alpha: 0.25 + random.nextDouble() * 0.6,
      );
      canvas.drawCircle(
        Offset(
          random.nextDouble() * size.width,
          random.nextDouble() * size.height,
        ),
        0.5 + random.nextDouble() * 1.4,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_StarsPainter oldDelegate) => false;
}
