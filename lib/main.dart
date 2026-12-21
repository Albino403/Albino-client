import 'package:albino_client/app/app.dart';
import 'package:albino_client/core/config/app_config.dart';
import 'package:flutter/material.dart';

void main() {
  final config = AppConfig.fromEnvironment();
  runApp(AlbinoApp(config: config));
}
