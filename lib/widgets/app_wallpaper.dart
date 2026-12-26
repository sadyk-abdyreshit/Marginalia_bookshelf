import 'package:flutter/material.dart';

/// Full-screen background image, placed behind everything else.
class AppWallpaper extends StatelessWidget {
  final Widget child;

  const AppWallpaper({super.key, required this.child});

  static const _assetPath = 'assets/images/wallpaper.png';

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          _assetPath,
          fit: BoxFit.cover,
          cacheWidth: 1080, // decode at phone width, not full size
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => const _FallbackBackground(),
        ),
        // A light darkening, so the white text stays readable.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x14000000), Color(0x33000000)],
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _FallbackBackground extends StatelessWidget {
  const _FallbackBackground();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2F4B40), Color(0xFF1F3129)],
        ),
      ),
    );
  }
}
