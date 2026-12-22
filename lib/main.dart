import 'package:albino_client/app/app.dart';
import 'package:albino_client/core/config/app_config.dart';
import 'package:albino_client/features/translator/control_popup_app.dart';
import 'package:flutter/material.dart';

void main() {
  final config = AppConfig.fromEnvironment();
  runApp(AlbinoApp(config: config));
}

@pragma('vm:entry-point')
void controlMain() {
  runApp(const ControlPopupApp());
}
