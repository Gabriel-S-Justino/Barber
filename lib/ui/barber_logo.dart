import 'package:flutter/material.dart';
import 'brand_theme.dart';

/// Static scissors-and-razor emblem in a frame inspired by barber poles.
class BarberLogo extends StatelessWidget {
  const BarberLogo({super.key, this.size = 260});
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        label:
            'Símbolo de barbearia: tesoura e navalha cruzadas, sem inscrições',
        image: true,
        child: SizedBox(
            width: size,
            child: AspectRatio(
              aspectRatio: 460 / 300,
              child: RepaintBoundary(
                  child: CustomPaint(
                painter: const _BarberFramePainter(),
                child: Center(
                    child: FractionallySizedBox(
                  widthFactor: .64,
                  heightFactor: .84,
                  child: Image.asset(
                    'assets/branding/scissors-razor-emblem.png',
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.high,
                    excludeFromSemantics: true,
                  ),
                )),
              )),
            )),
      );
}

class _BarberFramePainter extends CustomPainter {
  const _BarberFramePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 460, size.height / 300);
    final outer = RRect.fromRectAndRadius(
        const Rect.fromLTWH(1.5, 1.5, 457, 297), const Radius.circular(12));
    canvas.drawRRect(outer, Paint()..color = BrandColors.ice);
    canvas.drawRRect(
        outer,
        Paint()
          ..color = BrandColors.navy
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(13, 13, 434, 274), const Radius.circular(4)),
        Paint()
          ..color = BrandColors.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8);

    void pole(double x) {
      final rect = Rect.fromLTWH(x, 58, 12, 184);
      final body = RRect.fromRectAndRadius(rect, const Radius.circular(5));
      canvas.save();
      canvas.clipRRect(body);
      canvas.drawRect(rect, Paint()..color = Colors.white);
      for (var i = -1; i < 12; i++) {
        final y = 58 + i * 22.0;
        canvas.drawPath(
            Path()
              ..moveTo(x, y + 12)
              ..lineTo(x + 12, y)
              ..lineTo(x + 12, y + 12)
              ..lineTo(x, y + 24)
              ..close(),
            Paint()..color = i.isEven ? BrandColors.navy : BrandColors.primary);
      }
      canvas.restore();
      canvas.drawRRect(
          body,
          Paint()
            ..color = BrandColors.navy
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1);
      final cap = Paint()
        ..color = BrandColors.navy
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(x - 2, 53), Offset(x + 14, 53), cap);
      canvas.drawLine(Offset(x - 2, 247), Offset(x + 14, 247), cap);
    }

    pole(26);
    pole(422);
    for (final point in [
      const Offset(26, 26),
      const Offset(434, 26),
      const Offset(26, 274),
      const Offset(434, 274)
    ]) {
      canvas.drawPath(
          Path()
            ..moveTo(point.dx, point.dy - 3)
            ..lineTo(point.dx + 3, point.dy)
            ..lineTo(point.dx, point.dy + 3)
            ..lineTo(point.dx - 3, point.dy)
            ..close(),
          Paint()..color = BrandColors.primary);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BarberFramePainter oldDelegate) => false;
}
