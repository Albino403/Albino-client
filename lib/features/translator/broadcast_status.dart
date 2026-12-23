/// Example states of a broadcast. No stream is opened in any of them.
///
/// The three failures are the ones client issue #48 asks to explain.
enum BroadcastPhase {
  connecting('연결 중', '방송 플랫폼에 연결하고 있어요', '연결되면 선택한 화면이 시청자에게 보이기 시작해요.'),
  live('방송 중', '방송하고 있어요', '선택한 화면이 시청자에게 보이는 상태예요.'),
  reconnecting('재연결 중', '연결이 끊겨 다시 연결하고 있어요', '연결될 때까지 시청자에게 화면이 멈춰 보일 수 있어요.'),
  invalidKey(
    '키 오류',
    '스트림 키를 확인해 주세요',
    '플랫폼에서 스트림 키를 받아들이지 않았어요. 스튜디오에 나온 키를 다시 붙여 넣어 주세요.',
  ),
  networkLost(
    '네트워크 오류',
    '방송 연결이 끊어졌어요',
    '여러 번 다시 연결했지만 실패했어요. 인터넷 연결을 확인해 주세요.',
  ),
  noEncoder(
    '인코더 없음',
    '이 PC에서 방송을 시작할 수 없어요',
    '방송에 필요한 그래픽 카드 기능을 찾지 못했어요. 그래픽 드라이버를 확인해 주세요.',
  );

  const BroadcastPhase(this.label, this.title, this.detail);

  final String label;
  final String title;
  final String detail;

  bool get failed => index >= invalidKey.index;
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
