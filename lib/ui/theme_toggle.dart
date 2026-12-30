import 'package:flutter/material.dart';
import 'brand_theme.dart';

class ThemeControl extends InheritedWidget {
  const ThemeControl(
      {super.key,
      required this.isDark,
      required this.onToggle,
      required super.child});
  final bool isDark;
  final VoidCallback onToggle;

  @override
  bool updateShouldNotify(ThemeControl oldWidget) => oldWidget.isDark != isDark;
}

class ThemeToggleButton extends StatelessWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context) {
    final control = context.dependOnInheritedWidgetOfExactType<ThemeControl>();
    if (control == null) return const SizedBox.shrink();
    return IconButton.filledTonal(
      tooltip: control.isDark ? 'Ativar tema claro' : 'Ativar tema escuro',
      style: IconButton.styleFrom(
          backgroundColor: context.brandColors.goldSurface,
          foregroundColor: context.brandColors.gold),
      onPressed: control.onToggle,
      icon: Icon(control.isDark
          ? Icons.light_mode_outlined
          : Icons.dark_mode_outlined),
    );
  }
}
