import 'package:flutter/material.dart';

/// true: the wordmark is recoloured to match the wallpaper's text colour.
/// Set to false if your wordmark has several colours and must keep them.
const _matchTextColor = true;

class AppWordmark extends StatelessWidget {
  final Color color;
  final double height;

  const AppWordmark({super.key, required this.color, this.height = 34});

  static const assetPath = 'assets/images/logo_wordmark.png';

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      assetPath,
      height: height,
      fit: BoxFit.contain,
      alignment: Alignment.centerLeft,
      cacheHeight: (height * 4).round(), // decode at a sensible size
      color: _matchTextColor ? color : null,
      colorBlendMode: _matchTextColor ? BlendMode.srcIn : null,
      semanticLabel: 'Marginalia',
      // If the image can't be loaded, show plain text instead of crashing.
      errorBuilder: (_, __, ___) => Text(
        'Marginalia',
        style: TextStyle(
          color: color,
          fontSize: 24,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
