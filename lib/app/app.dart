import 'package:albino_client/core/config/app_config.dart';
import 'package:albino_client/core/constants/app_constants.dart';
import 'package:albino_client/core/theme/app_theme.dart';
import 'package:albino_client/features/overlay/overlay_poc_screen.dart';
import 'package:flutter/material.dart';

class AlbinoApp extends StatelessWidget {
  const AlbinoApp({required this.config, super.key});

  final AppConfig config;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: config.environment == AppEnvironment.production
          ? AppConstants.appName
          : '${AppConstants.appName} (Development)',
      theme: AppTheme.light(),
      home: const OverlayPocScreen(),
    );
  }
}
