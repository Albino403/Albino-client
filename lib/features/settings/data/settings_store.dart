import 'dart:io';

import 'package:albino_client/core/storage/json_file.dart';
import 'package:albino_client/features/settings/domain/app_settings.dart';

final class SettingsStore {
  /// [directory]가 null이면 저장하지 않고 기본값만 제공한다.
  SettingsStore(Directory? directory)
    : _file = directory == null
          ? null
          : JsonFile(
              File('${directory.path}${Platform.pathSeparator}settings.json'),
            );

  final JsonFile? _file;

  Future<AppSettings> load() async => AppSettings.fromJson(await _file?.read());

  Future<void> save(AppSettings settings) async {
    try {
      await _file?.write(settings.toJson());
    } on FileSystemException {
      // 이번 실행에는 선택한 값이 그대로 적용되므로 번역을 막지 않는다.
    }
  }
}
