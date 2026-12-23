import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/push_service.dart';

class _RecordingApi extends MockApiService {
  final devices = <List<String>>[];
  @override
  Future<void> registerDevice(String pushToken, String platform) async {
    devices.add([pushToken, platform]);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('start registers the device token once and refreshes orders on push', () async {
    final api = _RecordingApi();
    final push = PushService(api);
    final messages = StreamController<RemoteMessage>.broadcast();
    push.debugTokenFetcher = () async => 'tok-123';
    push.debugOnMessage = messages.stream;

    var changed = 0;
    final alerts = <String>[];
    await push.start(() => changed++, onNewOrder: alerts.add);

    expect(api.devices.length, 1);
    expect(api.devices.first.first, 'tok-123');
    expect(changed, 0);

    messages.add(const RemoteMessage());
    await Future<void>.delayed(Duration.zero);
    expect(changed, 1);
    expect(alerts, isEmpty); // A silent refresh says nothing to the driver.

    messages.add(const RemoteMessage(notification: RemoteNotification(title: 'New order assigned')));
    await Future<void>.delayed(Duration.zero);
    expect(changed, 2);
    expect(alerts, ['New order assigned']);

    await messages.close();
    await push.stop();
  });
}
