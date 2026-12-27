import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Wordmark for "ECO POS", drawn by hand so no external assets are required.
class EcoLogo extends StatelessWidget {
  const EcoLogo({
    super.key,
    this.width = 92,
    this.color = EcoColors.logoGreen,
  });

  final double width;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: width * 24 / 105,
      child: CustomPaint(painter: _EcoLogoPainter(color)),
    );
  }
}

class _EcoLogoPainter extends CustomPainter {
  _EcoLogoPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 105;
    canvas.save();
    canvas.scale(scale, scale);

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // E
    final e = Path()
      ..moveTo(19.0, 4.6)
      ..lineTo(9.2, 4.6)
      ..cubicTo(5.9, 4.6, 4.0, 6.1, 4.0, 8.1)
      ..cubicTo(4.0, 10.0, 5.7, 10.8, 9.0, 10.8)
      ..lineTo(14.8, 10.8)
      ..moveTo(9.0, 10.8)
      ..cubicTo(5.7, 10.8, 4.0, 12.4, 4.0, 14.5)
      ..cubicTo(4.0, 16.8, 5.9, 18.6, 9.2, 18.6)
      ..lineTo(18.4, 18.6);
    canvas.drawPath(e, paint);

    // C
    final cRect = Rect.fromCircle(center: const Offset(29.0, 11.8), radius: 8.2);
    canvas.drawArc(cRect, 0.72, 4.84, false, paint);

    // O
    canvas.drawCircle(const Offset(47.6, 11.8), 8.2, paint);

    // P
    final p = Path()
      ..moveTo(63.6, 19.8)
      ..lineTo(63.6, 4.7)
      ..lineTo(68.4, 4.7)
      ..cubicTo(73.0, 4.7, 74.6, 6.8, 74.6, 9.4)
      ..cubicTo(74.6, 12.0, 73.0, 14.1, 68.4, 14.1)
      ..lineTo(63.6, 14.1);
    canvas.drawPath(p, paint);

    // O
    canvas.drawCircle(const Offset(84.2, 11.8), 8.2, paint);

    // S
    final s = Path()
      ..moveTo(101.6, 6.2)
      ..cubicTo(99.8, 4.4, 97.0, 4.1, 94.8, 4.8)
      ..cubicTo(92.5, 5.5, 91.2, 6.8, 91.2, 8.4)
      ..cubicTo(91.2, 11.9, 101.3, 10.7, 101.3, 15.2)
      ..cubicTo(101.3, 17.2, 99.3, 19.0, 96.2, 19.0)
      ..cubicTo(94.2, 19.0, 92.4, 18.4, 91.0, 17.2);
    canvas.drawPath(s, paint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _EcoLogoPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Empty-state artwork for "Tidak ada transaksi": fanned papers and a pencil.
class TransactionEmptyIllustration extends StatelessWidget {
  const TransactionEmptyIllustration({super.key, this.width = 126});

  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: width * 98 / 126,
      child: CustomPaint(painter: _TransactionEmptyPainter()),
    );
  }
}

class _TransactionEmptyPainter extends CustomPainter {
  void _drawPoly(
    Canvas canvas,
    List<Offset> points, {
    required Color fill,
    Color stroke = Colors.white,
    double strokeWidth = 1.5,
  }) {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final scaleX = size.width / 126;
    final scaleY = size.height / 98;
    final scale = math.min(scaleX, scaleY);
    final dx = (size.width - 126 * scale) / 2;
    final dy = (size.height - 98 * scale) / 2;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(scale, scale);

    const fill = Color(0xFF9E9E9E);
    const fillDark = Color(0xFF949494);
    final whiteLine = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round;

    // 1. Flat bottom-right isometric page.
    _drawPoly(
      canvas,
      const [
        Offset(17, 63),
        Offset(64, 92),
        Offset(115, 62),
        Offset(68, 34),
      ],
      fill: fillDark,
    );

    // Two crisp ruled lines on the right page.
    canvas.drawLine(const Offset(61, 79), const Offset(99, 57), whiteLine);
    canvas.drawLine(const Offset(53, 73), const Offset(87, 53), whiteLine);

    // 2. Three fanned pages opening upward-left from the spine.
    // Back page (highest fan)
    _drawPoly(
      canvas,
      const [
        Offset(17, 63),
        Offset(68, 34),
        Offset(46, 13),
        Offset(5, 39),
      ],
      fill: fill,
    );
    // Middle page
    _drawPoly(
      canvas,
      const [
        Offset(17, 63),
        Offset(68, 34),
        Offset(54, 15),
        Offset(8, 46),
      ],
      fill: fill,
    );
    // Front fanned page
    _drawPoly(
      canvas,
      const [
        Offset(17, 63),
        Offset(68, 34),
        Offset(58, 22),
        Offset(12, 54),
      ],
      fill: fill,
    );

    // 3. Diagonal pencil pointing down-right onto the flat page.
    canvas.save();
    canvas.translate(58, 35);
    canvas.rotate(0.68);

    final whiteOutline = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.45
      ..strokeJoin = StrokeJoin.round;

    // Eraser end cap
    final cap = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-39, -5.2, -31, 5.2),
      const Radius.circular(1.8),
    );
    canvas.drawRRect(cap, Paint()..color = fill);
    canvas.drawRRect(cap, whiteOutline);

    // Main barrel
    final barrel = Path()
      ..addRect(const Rect.fromLTRB(-31, -5.2, 22, 5.2));
    canvas.drawPath(barrel, Paint()..color = fill);
    canvas.drawPath(barrel, whiteOutline);

    // Subtle longitudinal highlight stripe on barrel
    canvas.drawLine(
      const Offset(-30, -1.6),
      const Offset(21, -1.6),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 1.15,
    );

    // Conical tip
    final tip = Path()
      ..moveTo(22, -5.2)
      ..lineTo(39, 0)
      ..lineTo(22, 5.2)
      ..close();
    canvas.drawPath(tip, Paint()..color = fillDark);
    canvas.drawPath(tip, whiteOutline);
    canvas.drawLine(
      const Offset(22, 0),
      const Offset(34, 0),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 1.0,
    );

    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Google Drive triangle logo used on the backup screen.
class GoogleDriveLogo extends StatelessWidget {
  const GoogleDriveLogo({super.key, this.size = 68});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 64 / 70,
      child: CustomPaint(painter: _GoogleDrivePainter()),
    );
  }
}

class _GoogleDrivePainter extends CustomPainter {
  void _polygon(Canvas canvas, List<Offset> points, Color color) {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 70;
    canvas.save();
    canvas.scale(scale, scale);

    // Top cap (dark green)
    _polygon(canvas, const [Offset(25, 3), Offset(45, 3), Offset(35, 21.5)], const Color(0xFF0F9D58));
    // Left band
    _polygon(canvas, const [Offset(25, 3), Offset(35, 21.5), Offset(24, 46), Offset(3, 46)], const Color(0xFF1DA462));
    // Right band
    _polygon(canvas, const [Offset(45, 3), Offset(67, 46), Offset(46, 46), Offset(35, 21.5)], const Color(0xFFFFBA00));
    // Bottom band
    _polygon(canvas, const [Offset(3, 46), Offset(24, 46), Offset(46, 46), Offset(58, 61), Offset(12, 61)], const Color(0xFF2684FC));
    // Bottom right corner
    _polygon(canvas, const [Offset(46, 46), Offset(67, 46), Offset(58, 61)], const Color(0xFFEA4335));

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Small decorative leaf-like accent, used on empty placeholders.
class SoftLeafBackground extends StatelessWidget {
  const SoftLeafBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        painter: _LeafPainter(),
        size: const Size(double.infinity, double.infinity),
      ),
    );
  }
}

class _LeafPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = EcoColors.green.withValues(alpha: 0.08)
      ..style = PaintingStyle.fill;
    final angle = math.pi / 5;
    canvas.save();
    canvas.translate(size.width * 0.9, size.height * 0.95);
    canvas.rotate(angle);
    canvas.drawOval(const Rect.fromLTWH(-80, -30, 160, 60), paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
