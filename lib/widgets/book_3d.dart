import 'package:flutter/material.dart';

/// Draws a cover as a thick book: page edges on the right and bottom,
/// a spine fold on the left and book-like corners.
class Book3D extends StatelessWidget {
  final Widget cover;
  final int pages;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const Book3D({
    super.key,
    required this.cover,
    required this.pages,
    required this.onTap,
    required this.onLongPress,
  });

  static const _coverCorners = BorderRadius.horizontal(
    left: Radius.circular(2),
    right: Radius.circular(6),
  );

  @override
  Widget build(BuildContext context) {
    // Longer books look thicker.
    final depth =
        pages <= 0 ? 7.0 : (4 + pages / 60).clamp(5.0, 11.0).toDouble();

    return AspectRatio(
      aspectRatio: 2 / 3,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Back cover, which also casts the shadow on the shelf.
          Positioned(
            left: 3,
            top: 4,
            right: 0,
            bottom: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF3B2A20),
                borderRadius: _coverCorners,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.45),
                    blurRadius: 7,
                    offset: const Offset(3, 3),
                  ),
                ],
              ),
            ),
          ),
          // The block of pages between the two covers.
          const Positioned(
            left: 3,
            top: 2,
            right: 1.5,
            bottom: 1.5,
            child: CustomPaint(painter: _PagesPainter()),
          ),
          // Front cover.
          Positioned(
            left: 0,
            top: 0,
            right: depth,
            bottom: depth * 0.6,
            child: ClipRRect(
              borderRadius: _coverCorners,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  cover,
                  // Spine: shade, fold line and a thin light edge.
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        stops: [0, 0.05, 0.08, 0.11, 0.2, 1],
                        colors: [
                          Color(0x66000000),
                          Color(0x22FFFFFF),
                          Color(0x55000000),
                          Color(0x2EFFFFFF),
                          Color(0x00000000),
                          Color(0x14000000),
                        ],
                      ),
                    ),
                  ),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(onTap: onTap, onLongPress: onLongPress),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PagesPainter extends CustomPainter {
  const _PagesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        area,
        topRight: const Radius.circular(4),
        bottomRight: const Radius.circular(4),
      ),
      Paint()..color = const Color(0xFFF3EAD3),
    );

    // Thin lines that look like separate sheets.
    final line = Paint()
      ..color = const Color(0x55806A45)
      ..strokeWidth = 0.6;
    for (var i = 2.0; i < 11; i += 2) {
      canvas.drawLine(
        Offset(size.width - i, 2),
        Offset(size.width - i, size.height - i),
        line,
      );
      canvas.drawLine(
        Offset(2, size.height - i),
        Offset(size.width - i, size.height - i),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(_PagesPainter oldDelegate) => false;
}
