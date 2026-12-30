import 'package:flutter/material.dart';

/// Displays only the reference emblem, without additional artwork or lettering.
class BarberLogo extends StatelessWidget {
  const BarberLogo({super.key, this.size = 260});
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        label:
            'Logotipo de barbearia com tesoura, navalha, poste, pente e moldura ornamental',
        image: true,
        child: SizedBox(
            width: size,
            child: AspectRatio(
              aspectRatio: 460 / 340,
              child: Image.asset(
                Theme.of(context).brightness == Brightness.dark
                    ? 'assets/branding/logo-dark-transparent.png'
                    : 'assets/branding/logo-light-transparent.png',
                fit: BoxFit.contain,
                alignment: Alignment.center,
                filterQuality: FilterQuality.high,
                excludeFromSemantics: true,
              ),
            )),
      );
}
