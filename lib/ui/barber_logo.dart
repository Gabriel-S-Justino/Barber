import 'package:flutter/material.dart';

/// Displays only the reference emblem, without a frame or added lettering.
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
              aspectRatio: 460 / 340,
              child: Image.asset(
                'assets/branding/scissors-razor-emblem.png',
                fit: BoxFit.contain,
                alignment: Alignment.center,
                filterQuality: FilterQuality.high,
                excludeFromSemantics: true,
              ),
            )),
      );
}
