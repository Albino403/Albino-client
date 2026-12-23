import 'package:flutter/material.dart';

class AlbinoLogo extends StatelessWidget {
  const AlbinoLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFE3E5ED)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Image.asset(
        'assets/images/albino_logo.png',
        width: 26,
        height: 26,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
      ),
    );
  }
}
