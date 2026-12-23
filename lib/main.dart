import 'package:albino_client/app/app.dart';
import 'package:albino_client/core/config/app_config.dart';
import 'package:albino_client/core/storage/json_file.dart';
import 'package:albino_client/features/settings/data/settings_store.dart';
import 'package:albino_client/features/translation/data/server_token_store.dart';
import 'package:albino_client/features/translator/control_popup_app.dart';
import 'package:flutter/material.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();
  final dataDirectory = JsonFile.appDirectory();
  final settings = await SettingsStore(dataDirectory).load();
  if (config.apiBaseUrl case final server?) {
    await ServerTokenStore.shared.load(server);
  }
  runApp(
    AlbinoApp(
      config: config,
      initialSettings: settings,
      dataDirectory: dataDirectory,
    ),
  );
}

@pragma('vm:entry-point')
void controlMain() {
  runApp(const ControlPopupApp());
}
