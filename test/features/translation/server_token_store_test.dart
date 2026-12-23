import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/features/translation/data/server_token_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(NativeChannel.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final school = Uri.parse('https://school.example/base');
  final other = Uri.parse('https://other.example');
  late Map<Object?, Object?> credentials;
  var fails = false;

  setUp(() {
    credentials = {};
    fails = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (fails) throw PlatformException(code: 'server_token_failed');
      final arguments = call.arguments as Map;
      final server = arguments['server'];
      switch (call.method) {
        case 'serverToken.read':
          return credentials[server];
        case 'serverToken.write':
          credentials[server] = arguments['token'];
        case 'serverToken.delete':
          credentials.remove(server);
      }
      return null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('keeps a token for its own server only', () async {
    await ServerTokenStore().save(school, 'abc');
    expect(credentials, {'https://school.example': 'abc'});

    final store = ServerTokenStore();
    await store.load(school);
    await store.load(other);
    expect(store.tokenFor(school), 'abc');
    expect(store.tokenFor(other), isNull);

    await store.delete(school);
    expect(store.tokenFor(school), isNull);
    expect(credentials, isEmpty);
  });

  test('runs without a token when it cannot be read', () async {
    credentials['https://school.example'] = 'line\nbreak';
    final store = ServerTokenStore();
    await store.load(school);
    expect(store.tokenFor(school), isNull);
    fails = true;
    await store.load(school);
    expect(store.tokenFor(school), isNull);
  });

  test('keeps the previous token when saving fails', () async {
    final store = ServerTokenStore();
    await store.save(school, 'abc');
    fails = true;
    await expectLater(
      store.save(school, 'new'),
      throwsA(isA<NativePlatformException>()),
    );
    expect(store.tokenFor(school), 'abc');
  });

  test('accepts only header-safe tokens', () {
    expect(ServerTokenStore.isValid('aZ09-_~'), isTrue);
    for (final token in ['', 'a b', '토큰', 'a\r\nX: y', 'a' * 513]) {
      expect(ServerTokenStore.isValid(token), isFalse);
    }
  });
}
