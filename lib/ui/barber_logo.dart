import 'package:flutter/material.dart';

class BarberLogo extends StatelessWidget {
  const BarberLogo({super.key, this.size = 260});
  final double size;

  @override
  Widget build(BuildContext context) =>
      Image.asset('assets/branding/barber-logo.png',
          width: size,
          height: size,
          fit: BoxFit.contain,
          semanticLabel: 'BARBER • tesoura de barbearia integrada ao logotipo',
          filterQuality: FilterQuality.high);
}
