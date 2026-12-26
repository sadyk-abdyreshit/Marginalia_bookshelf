import 'package:flutter/material.dart';

/// One shelf board: the walnut texture, cut into a board with a
/// scalloped lower edge.
class ShelfPlank extends StatelessWidget {
  const ShelfPlank({super.key});

  static const _assetPath = 'assets/images/shelf.png';

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 26,
      width: double.infinity,
      child: ClipPath(
        clipper: const _ScallopClipper(),
        child: Image.asset(
          _assetPath,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const ColoredBox(
            color: Color(0xFF6D4C41), // plain brown if the image is missing
          ),
        ),
      ),
    );
  }
}

/// Cuts a flat top with a row of curved scallops along the bottom.
class _ScallopClipper extends CustomClipper<Path> {
  const _ScallopClipper();

  @override
  Path getClip(Size size) {
    final w = size.width;
    final h = size.height;
    final top = h * 0.6; // where the flat part ends
    const step = 34.0; // width of one scallop

    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, top);
    for (var x = w; x > 0; x -= step) {
      path.quadraticBezierTo(x - step / 2, h * 1.25, x - step, top);
    }
    path.close();
    return path;
  }

  @override
  bool shouldReclip(_ScallopClipper oldClipper) => false;
}
