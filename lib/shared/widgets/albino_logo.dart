import 'package:flutter/material.dart';

class AlbinoLogo extends StatelessWidget {
  const AlbinoLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/images/albino_logo.png',
      width: 28,
      height: 28,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
  }
}
