final class NativePlatformInfo {
  const NativePlatformInfo({
    required this.operatingSystem,
    required this.nativeApiVersion,
    required this.processId,
    required this.is64BitProcess,
  });

  factory NativePlatformInfo.fromMap(Map<Object?, Object?> map) {
    return NativePlatformInfo(
      operatingSystem: _read<String>(map, 'operatingSystem'),
      nativeApiVersion: _read<int>(map, 'nativeApiVersion'),
      processId: _read<int>(map, 'processId'),
      is64BitProcess: _read<bool>(map, 'is64BitProcess'),
    );
  }

  final String operatingSystem;
  final int nativeApiVersion;
  final int processId;
  final bool is64BitProcess;

  static T _read<T>(Map<Object?, Object?> map, String key) {
    final value = map[key];
    if (value is! T) {
      throw FormatException('Expected $key to be $T.');
    }
    return value;
  }
}
