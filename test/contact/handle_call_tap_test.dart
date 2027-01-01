import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/contact/call_log_source.dart';
import 'package:ezzy_delivery/services/contact/contact_tracker.dart';
import 'package:ezzy_delivery/widgets/task_widgets.dart';

class _FakeLauncher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  final launched = <String>[];
  @override
  final LinkDelegate? linkDelegate = null;
  @override
  Future<bool> canLaunch(String url) async => true;
  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add(url);
    return true;
  }
}

class _NoopSource implements CallLogSource {
  @override
  Future<bool> ensureAccess() async => false;
  @override
  Future<List<RawCall>> outgoingSince(DateTime from) async => const [];
}

Order _order() => Order(
      id: 'ORD-1',
      recipientName: 'Alya',
      recipientPhone: '55551234',
      address: 'West Bay',
      city: 'Doha',
      zipCode: '38',
      deliveryWindow: const TimeWindow(),
      pickupAddress: 'Hub',
      pickupCity: 'Doha',
      pickupZipCode: '1',
      pickupWindow: const TimeWindow(),
      status: OrderStatus.inProgress,
      items: const [],
      collect: Collect(amount: '1.00', cod: '1.00', fee: '0.00'),
    );

void main() {
  late _FakeLauncher launcher;
  late BuildContext ctx;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    launcher = _FakeLauncher();
    UrlLauncherPlatform.instance = launcher;
  });

  Future<void> pumpHost(WidgetTester tester) async {
    await tester.pumpWidget(Provider<ContactTracker>(
      create: (_) => ContactTracker(source: _NoopSource(), isAndroid: true),
      child: MaterialApp(
        home: Builder(builder: (c) {
          ctx = c;
          return const SizedBox();
        }),
      ),
    ));
  }

  testWidgets('non-Android: dialer launches', (tester) async {
    await pumpHost(tester);
    await tester.runAsync(() => handleCallTap(ctx, _order(), isAndroid: false));
    expect(launcher.launched, ['tel:55551234']);
  });

  testWidgets('Android, permission denied, widget unmounted mid-flow: dialer still launches',
      (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (call) async => call.method == 'checkPermissionStatus' ? 0 : null,
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/permissions/methods'), null));
    await pumpHost(tester);
    await tester.runAsync(() async {
      final f = handleCallTap(ctx, _order(), isAndroid: true);
      await tester.pumpWidget(const SizedBox()); // unmount before awaits resolve
      await f;
    });
    expect(launcher.launched, ['tel:55551234']);
  });
}
