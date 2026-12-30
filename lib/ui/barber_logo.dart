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
                child: SizedBox(
                    width: widget.size,
                    child: AspectRatio(
                        aspectRatio: 460 / 190,
                        child: Container(
                          decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                  color: focused
                                      ? BrandColors.primary
                                      : Colors.transparent,
                                  width: 2)),
                          child: RepaintBoundary(
                              child: CustomPaint(
                                  painter: _WordmarkPainter(controller))),
                        ))),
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
    canvas.scale(size.width / 460, size.height / 190);
    final t = animation.value;
    final pulse =
        t < .8 ? math.pow(math.sin(t / .8 * math.pi * 2), 2).toDouble() : 0.0;
    final angle = pulse * .055;
    final ink = Paint()..color = BrandColors.navy;

    void arm(bool upper) {
      canvas.save();
      canvas.translate(154, 96);
      canvas.rotate(upper ? angle : -angle);
      canvas.saveLayer(const Rect.fromLTWH(-150, -100, 460, 200), Paint());
      final blade = Path()
        ..moveTo(-5, 5)
        ..cubicTo(35, -63, 145, -75, 290, -56)
        ..cubicTo(210, -10, 140, 14, 50, 16)
        ..quadraticBezierTo(10, 16, -5, 5)
        ..close();
      final neck = Path()
        ..moveTo(8, -12)
        ..lineTo(-88, 20)
        ..lineTo(-74, 48)
        ..lineTo(19, 10)
        ..close();
      final ring = Path()
        ..fillType = PathFillType.evenOdd
        ..addOval(Rect.fromCenter(
            center: const Offset(-100, 48), width: 70, height: 78))
        ..addOval(Rect.fromCenter(
            center: const Offset(-100, 48), width: 42, height: 48));
      if (!upper) {
        canvas.save();
        canvas.scale(1, -1);
      }
      canvas.drawPath(neck, ink);
      canvas.drawPath(ring, ink);
      canvas.drawPath(blade, ink);
      if (upper) {
        canvas.drawPath(
            Path()
              ..moveTo(-121, 76)
              ..quadraticBezierTo(-151, 93, -143, 68)
              ..lineTo(-136, 71)
              ..quadraticBezierTo(-135, 83, -125, 70)
              ..close(),
            ink);
      }
      if (!upper) canvas.restore();
      // Actual negative space cut into the silhouette, not an overlaid label.
      final cut = Paint()..blendMode = BlendMode.clear;
      final label = TextPainter(
          text: TextSpan(
              text: upper ? 'BARBER' : 'BARBEARIA',
              style: TextStyle(
                fontFamily: 'Roboto',
                foreground: cut,
                fontWeight: upper ? FontWeight.w700 : FontWeight.w500,
                fontSize: upper ? 32 : 13,
                letterSpacing: upper ? 2.3 : 3.5,
                height: 1,
              )),
          textDirection: TextDirection.ltr)
        ..layout();
      canvas.save();
      final clip = upper
          ? blade
          : blade.transform(Matrix4.diagonal3Values(1, -1, 1).storage);
      canvas.clipPath(clip);
      label.paint(canvas, upper ? const Offset(57, -47) : const Offset(67, 29));
      canvas.restore();
      label.dispose();
      canvas.restore();
      canvas.restore();
    }

    arm(false);
    arm(true);
    canvas.drawCircle(const Offset(154, 96), 11, ink);
    canvas.drawCircle(
        const Offset(154, 96), 5, Paint()..color = BrandColors.ice);
    canvas.drawLine(
        const Offset(152, 94),
        const Offset(156, 98),
        Paint()
          ..color = BrandColors.navy
          ..strokeWidth = 1.5);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WordmarkPainter oldDelegate) =>
      oldDelegate.animation != animation;
}
