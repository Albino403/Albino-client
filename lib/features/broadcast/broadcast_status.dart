import 'package:albino_client/core/platform/platform_text.dart';

/// Where a broadcast is. Failures explain what the user can do. (#48)
enum BroadcastPhase {
  connecting('연결 중', '방송 플랫폼에 연결하고 있어요', '연결되면 선택한 화면이 시청자에게 보이기 시작해요.'),
  live('방송 중', '방송하고 있어요', '선택한 화면과 PC 소리가 시청자에게 전달되고 있어요.'),
  reconnecting('재연결 중', '연결이 끊겨 다시 연결하고 있어요', '연결될 때까지 시청자에게 화면이 멈춰 보일 수 있어요.'),
  invalidKey(
    '키 오류',
    '스트림 키를 확인해 주세요',
    '플랫폼이 연결을 받아들이지 않았어요. 스튜디오에 나온 송출 주소와 키를 다시 붙여 넣고, '
        '플랫폼에서 라이브 방송이 켜져 있는지 확인해 주세요.',
  ),
  networkLost(
    '네트워크 오류',
    '방송 연결이 끊어졌어요',
    '여러 번 다시 연결했지만 실패했어요. 인터넷 연결을 확인해 주세요.',
  ),
  unreachable('연결 실패', '방송 서버에 연결하지 못했어요', '인터넷 연결과 송출 주소를 확인해 주세요.'),
  noEncoder(
    '인코더 없음',
    '이 PC에서 방송을 시작할 수 없어요',
    '방송에 필요한 그래픽 카드 기능을 찾지 못했어요. 그래픽 드라이버를 확인해 주세요.',
  ),
  targetClosed('화면 닫힘', '방송하던 화면이 닫혀 방송을 끝냈어요', '방송할 창이나 모니터를 다시 선택해 주세요.'),
  targetProtected(
    '보호된 화면',
    '이 화면은 방송할 수 없어요',
    '캡처를 막아 둔 창이에요. 다른 창이나 모니터를 선택해 주세요.',
  ),
  failed('오류', '방송 중 문제가 생겨 멈췄어요', '잠시 후 다시 시작해 주세요. 계속되면 앱을 다시 켜 주세요.');

  const BroadcastPhase(this.label, this.title, this._detail);

  /// Explains a native error code.
  factory BroadcastPhase.fromError(String code) => switch (code) {
    'stream_rejected' => invalidKey,
    'stream_network_lost' => networkLost,
    'stream_connect_failed' => unreachable,
    'stream_no_encoder' => noEncoder,
    'capture_target_closed' => targetClosed,
    'capture_target_protected' => targetProtected,
    _ => failed,
  };

  final String label;
  final String title;
  final String _detail;

  String get detail => this == noEncoder && PlatformText.isMacOS
      // Drivers are a part of macOS.
      ? '방송에 필요한 그래픽 카드 기능을 찾지 못했어요. macOS를 업데이트해 주세요.'
      : _detail;

  bool get isFailure => index >= invalidKey.index;

  /// Whether the same settings may work when tried again.
  bool get canRetry =>
      this == networkLost || this == unreachable || this == failed;
}

enum BroadcastPlatform {
  // Default address from client issue #47.
  youtube('유튜브', 'rtmp://a.rtmp.youtube.com/live2', '송출 주소'),
  chzzk('치지직', '', '치지직 스튜디오에 나온 주소'),
  custom('직접 입력', '', 'rtmp:// 또는 rtmps:// 주소');

  const BroadcastPlatform(this.label, this.address, this.addressHint);

  final String label;
  final String address;
  final String addressHint;
}

/// Picture sizes and bitrates that both platforms accept.
enum BroadcastQuality {
  p1080f60(1920, 1080, 60, 8000),
  p1080f30(1920, 1080, 30, 6000),
  p720f60(1280, 720, 60, 6000),
  p720f30(1280, 720, 30, 4500);

  const BroadcastQuality(this.width, this.height, this.fps, this.bitrateKbps);

  final int width;
  final int height;
  final int fps;
  final int bitrateKbps;

  String get label => '${height}p · ${fps}fps · $bitrateKbps kbps';
}
