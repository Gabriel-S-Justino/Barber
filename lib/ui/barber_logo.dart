import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'brand_theme.dart';

/// Native vector wordmark. Plays once on entry; hover, tap or keyboard replay it.
class BarberLogo extends StatefulWidget {
  const BarberLogo({super.key, this.size = 260});
  final double size;
  @override
  State<BarberLogo> createState() => _BarberLogoState();
}

class _BarberLogoState extends State<BarberLogo>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1400));
  bool played = false;
  bool reduceMotion = true;
  bool focused = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      controller.stop();
      controller.value = 0;
    } else if (!played) {
      played = true;
      controller.forward();
    }
  }

  void replay() {
    if (!reduceMotion) controller.forward(from: 0);
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'BARBER, barbearia. Animar tesoura',
        button: true,
        onTap: replay,
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          onShowFocusHighlight: (value) => setState(() => focused = value),
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent()
          },
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
              replay();
              return null;
            })
          },
          child: MouseRegion(
              onEnter: (_) => replay(),
              child: GestureDetector(
                excludeFromSemantics: true,
                onTap: replay,
                child: Container(
                  width: widget.size,
                  height: widget.size * .59,
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: focused
                              ? BrandColors.paleBlue
                              : Colors.transparent,
                          width: 2)),
                  child: RepaintBoundary(
                      child:
                          CustomPaint(painter: _WordmarkPainter(controller))),
                ),
              )),
        ),
      );
}

class _WordmarkPainter extends CustomPainter {
  _WordmarkPainter(this.animation) : super(repaint: animation);
  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 340, size.height / 200);
    const color = BrandColors.paleBlue;
    void text(String value, double x, double y, double fontSize,
        {double spacing = 0, FontWeight weight = FontWeight.w700}) {
      final painter = TextPainter(
          text: TextSpan(
              text: value,
              style: TextStyle(
                  fontFamily: 'Roboto',
                  color: color,
                  fontSize: fontSize,
                  fontWeight: weight,
                  letterSpacing: spacing,
                  height: 1)),
          textDirection: TextDirection.ltr)
        ..layout();
      painter.paint(canvas, Offset(x, y));
      painter.dispose();
    }

    text('BAR', 12, 67, 49, spacing: -2);
    text('BER', 222, 67, 49, spacing: -2);
    // Two short closing gestures, then a quiet resting pose.
    final t = animation.value;
    final pulse =
        t < .8 ? math.pow(math.sin(t / .8 * math.pi * 2), 2).toDouble() : 0.0;
    final angle = .34 - pulse * .24;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(170, 75);
      canvas.rotate(side * angle);
      final blade = Path()
        ..moveTo(-1.8, 4)
        ..lineTo(-3, -62)
        ..quadraticBezierTo(6, -48, 3, 4)
        ..close();
      canvas.drawPath(blade, fill);
      final shank = Path()
        ..moveTo(0, 2)
        ..lineTo(0, 28)
        ..quadraticBezierTo(0, 34, 4 * side, 37);
      canvas.drawPath(shank, stroke);
      canvas.drawOval(
          Rect.fromCenter(center: const Offset(0, 48), width: 22, height: 28),
          stroke);
      if (side == 1) {
        canvas.drawPath(
            Path()
              ..moveTo(10, 55)
              ..quadraticBezierTo(17, 63, 21, 57),
            stroke);
      }
      canvas.restore();
    }
    canvas.drawCircle(const Offset(170, 75), 5, fill);
    canvas.drawCircle(
        const Offset(170, 75), 1.8, Paint()..color = BrandColors.navy);
    canvas.drawLine(
        const Offset(12, 155), const Offset(88, 155), stroke..strokeWidth = .8);
    canvas.drawLine(const Offset(252, 155), const Offset(328, 155), stroke);
    text('BARBEARIA', 104, 148, 12, spacing: 3, weight: FontWeight.w500);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WordmarkPainter oldDelegate) =>
      oldDelegate.animation != animation;
}
