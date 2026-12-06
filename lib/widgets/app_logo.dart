import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Smart Serve logo (assets/images/logo.png): blue tile with a house + check mark.
class AppLogo extends StatelessWidget {
  final double size;
  final bool showName;
  const AppLogo({super.key, this.size = 84, this.showName = false});

  @override
  Widget build(BuildContext context) {
    final mark = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.22),
        boxShadow: [BoxShadow(color: AppColors.blue.withValues(alpha: 0.25), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.22),
        child: Image.asset('assets/images/logo.png', width: size, height: size, fit: BoxFit.cover),
      ),
    );
    if (!showName) return mark;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      mark,
      SizedBox(height: size * 0.22),
      RichText(
        text: TextSpan(
          style: TextStyle(fontSize: size * 0.32, fontWeight: FontWeight.w800, letterSpacing: 1.2),
          children: const [
            TextSpan(text: 'SMART ', style: TextStyle(color: AppColors.navy)),
            TextSpan(text: 'SERVE', style: TextStyle(color: AppColors.blue)),
          ],
        ),
      ),
    ]);
  }
}
