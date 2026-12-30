import 'package:flutter/material.dart';
import 'brand_theme.dart';

/// Static barber shears with slender blades, offset rings and a finger rest.
class BarberLogo extends StatelessWidget {
  const BarberLogo({super.key, this.size = 260});
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'BARBER, barbearia. Tesoura clássica de barbeiro',
        image: true,
        child: SizedBox(
            width: size,
            child: const AspectRatio(
              aspectRatio: 460 / 270,
              child: RepaintBoundary(
                  child: CustomPaint(painter: _BarberShearsPainter())),
            )),
      );
}

class _BarberShearsPainter extends CustomPainter {
  const _BarberShearsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 460, size.height / 270);
    canvas.save();
    // Optical balance: shears rise to the right, leaving room for the caption.
    canvas.translate(230, 116);
    canvas.rotate(-.25);
    canvas.scale(.9);
    canvas.translate(-230, -110);
    final ink = Paint()..color = BrandColors.navy;

    void arm(bool fingerSide) {
      canvas.save();
      canvas.translate(150, 110);
      canvas.rotate(fingerSide ? -.17 : .17);
      canvas.saveLayer(const Rect.fromLTWH(-150, -110, 460, 220), Paint());
      final blade = Path()
        ..moveTo(-8, -10)
        ..cubicTo(20, -15, 205, -8, 292, 0)
        ..cubicTo(216, 8, 80, 17, 6, 14)
        ..quadraticBezierTo(-8, 13, -8, -10)
        ..close();
      final neck = Path()
        ..moveTo(-2, -8)
        ..cubicTo(-28, 0, -52, 18, -77, 27)
        ..lineTo(-67, 46)
        ..cubicTo(-37, 27, -6, 20, 14, 9)
        ..close();
      final ring = Path()
        ..fillType = PathFillType.evenOdd
        ..addOval(Rect.fromCenter(
            center: const Offset(-100, 48),
            width: fingerSide ? 60 : 54,
            height: fingerSide ? 70 : 62))
        ..addOval(Rect.fromCenter(
            center: const Offset(-100, 48),
            width: fingerSide ? 40 : 35,
            height: fingerSide ? 48 : 42));
      if (!fingerSide) {
        canvas.save();
        canvas.scale(1, -1);
      }
      canvas.drawPath(neck, ink);
      canvas.drawPath(ring, ink);
      if (fingerSide) {
        canvas.drawPath(
            Path()
              ..moveTo(-118, 75)
              ..cubicTo(-126, 83, -138, 88, -145, 80),
            Paint()
              ..color = BrandColors.navy
              ..style = PaintingStyle.stroke
              ..strokeWidth = 6
              ..strokeCap = StrokeCap.round);
      }
      if (!fingerSide) canvas.restore();
      canvas.drawPath(blade, ink);
      if (fingerSide) {
        final label = TextPainter(
            text: TextSpan(
                text: 'BARBER',
                style: TextStyle(
                  fontFamily: 'BarberCondensed',
                  foreground: Paint()..blendMode = BlendMode.clear,
                  fontWeight: FontWeight.w700,
                  fontSize: 22,
                  letterSpacing: 1.2,
                  height: 1,
                )),
            textDirection: TextDirection.ltr)
          ..layout();
        canvas.save();
        canvas.clipPath(blade);
        label.paint(canvas, const Offset(42, -9));
        canvas.restore();
        label.dispose();
      }
      canvas.restore();
      canvas.restore();
    }

    arm(false);
    arm(true);
    canvas.drawCircle(const Offset(150, 110), 9, ink);
    canvas.drawCircle(
        const Offset(150, 110), 4.5, Paint()..color = BrandColors.ice);
    canvas.drawLine(
        const Offset(148, 108),
        const Offset(152, 112),
        Paint()
          ..color = BrandColors.navy
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round);
    canvas.restore();
    final caption = TextPainter(
        text: const TextSpan(
          text: 'CORTES & BARBAS',
          style: TextStyle(
              fontFamily: 'BarberCondensed',
              fontSize: 14,
              fontWeight: FontWeight.w400,
              letterSpacing: 2.8,
              color: BrandColors.primary,
              height: 1),
        ),
        textDirection: TextDirection.ltr)
      ..layout();
    caption.paint(canvas, const Offset(225, 214));
    caption.dispose();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BarberShearsPainter oldDelegate) => false;
}
