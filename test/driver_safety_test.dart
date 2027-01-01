import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezzy_delivery/models/cod_pending.dart';
import 'package:ezzy_delivery/models/cod_submit_result.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/screens/report_screen.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/api_service.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/config.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';
import 'package:ezzy_delivery/services/proof_camera.dart';
import 'package:ezzy_delivery/services/secure_cache.dart';
import 'package:ezzy_delivery/state/cod_reconcile_provider.dart';
import 'package:ezzy_delivery/state/orders_provider.dart';
import 'package:ezzy_delivery/widgets/dialogs.dart';

/// The mistakes a driver or a bad signal can cause, and what the app does then.
Order order(String id, {OrderStatus status = OrderStatus.inProgress, Collect? collect, Refund? refund}) => Order(
      id: id,
      recipientName: 'Alya',
      address: 'Doha',
      city: 'Doha',
      zipCode: '1',
      deliveryWindow: const TimeWindow(),
      pickupAddress: 'Hub',
      pickupCity: 'Doha',
      pickupZipCode: '1',
      pickupWindow: const TimeWindow(),
      status: status,
      items: const [],
      collect: collect,
      refund: refund,
    );

class _Api extends MockApiService {
  List<Order> server = [order('ORD-1'), order('ORD-2')];
  final failing = <String, ApiException>{};
  final sent = <String>[];
  Exception? broken;
  String? photo;

  @override
  Future<OrdersPage> getOrders({DateTime? from, DateTime? to, String? cursor, int limit = 50}) async =>
      OrdersPage(List.of(server));

  @override
  Future<Order> addFailureReason(String orderId, String reason,
      {String? reasonCode, String? photoPath, double? lat, double? lng}) async {
    if (photoPath != null) photo = File(photoPath).readAsStringSync();
    if (broken != null) throw broken!;
    if (failing[orderId] case final e?) throw e;
    sent.add(orderId);
    return order(orderId, status: OrderStatus.failed);
  }
}

/// A phone whose secure store can be locked for a while.
class _Store extends SecureCache {
  String? value;
  bool locked = false;
  @override
  Future<String?> read(String key) async => locked ? throw const SecureCacheLocked() : value;
  @override
  Future<bool> write(String key, String v) async {
    if (locked) return false;
    value = v;
    return true;
  }
}

class _SilentOffice extends MockApiService {
  int loads = 0;
  @override
  Future<CodPending> getPendingCod() async {
    loads++;
    return const CodPending(count: 1, totalPendingCod: '50.00', tasks: [
      CodPendingTask(taskId: 1, taskNumber: 'T1', codCollectedAmount: '50.00'),
    ]);
  }

  @override
  Future<CodSubmitResult> submitCod(int taskId,
          {String paymentMethod = 'cash', Map<String, String>? paymentSplit, String? notes}) async =>
      throw const ApiException(ApiErrorKind.timeout, '');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('a change waiting to be sent', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('ezzy'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('keeps its photo when the phone empties the camera cache, then cleans up', () async {
      final taken = File('${dir.path}/camera.jpg')..writeAsStringSync('photo');
      final queue = OfflineQueue(folder: () async => dir);
      final a = await queue.add('ORD-1', 'fail', {'reason': 'x', 'photoPath': taken.path});
      taken.deleteSync();
      final api = _Api();
      final r = await queue.flush(api);
      expect(api.photo, 'photo');
      expect(r.synced.single.id, 'ORD-1');
      expect(File(a.data['photoPath'] as String).existsSync(), isFalse);
      expect(await queue.items(), isEmpty);
    });

    test('is reported, not tried for ever, when its photo is gone', () async {
      final queue = OfflineQueue(folder: () async => dir);
      await queue.add('ORD-1', 'fail', {'reason': 'x', 'photoPath': '${dir.path}/none.jpg'});
      await queue.add('ORD-2', 'fail', {'reason': 'y'});
      final r = await queue.flush(_Api());
      expect(r.rejected.single.reason, contains('photo is no longer'));
      expect(r.synced.single.id, 'ORD-2');
    });

    test('is kept when a Wi-Fi login page breaks the secure connection', () async {
      final queue = OfflineQueue(folder: () async => dir);
      await queue.add('ORD-1', 'fail', {'reason': 'x'});
      final api = _Api()..broken = const HandshakeException('bad certificate');
      final r = await queue.flush(api);
      expect(r.rejected, isEmpty);
      expect((await queue.items()).single.orderId, 'ORD-1');
      api.broken = null;
      expect((await queue.flush(api)).synced.single.id, 'ORD-1');
    });

    test('does not hold up other orders when the server fails on it', () async {
      final queue = OfflineQueue(folder: () async => dir);
      await queue.add('ORD-1', 'fail', {'reason': 'x'});
      await queue.add('ORD-2', 'fail', {'reason': 'y'});
      final api = _Api()..failing['ORD-1'] = const ApiException(ApiErrorKind.server, '');
      await queue.flush(api);
      expect(api.sent, ['ORD-2']);
      expect((await queue.items()).single.orderId, 'ORD-1');
    });
  });

  test('a locked secure store never wipes the deliveries waiting in it', () async {
    final store = _Store();
    await OfflineQueue(cache: store).add('ORD-1', 'fail', {'reason': 'x'});

    // The app starts again while the store does not answer, and one more is done.
    store.locked = true;
    final queue = OfflineQueue(cache: store);
    await queue.add('ORD-2', 'fail', {'reason': 'y'});
    expect(queue.saved, isFalse);
    expect(store.value, isNot(contains('ORD-2')));

    store.locked = false;
    final api = _Api()..failing['ORD-1'] = const ApiException(ApiErrorKind.network, '');
    await queue.flush(api);
    expect(queue.saved, isTrue);
    expect([for (final a in await OfflineQueue(cache: store).items()) a.orderId], ['ORD-1', 'ORD-2']);
  });

  test('a change refused later goes back to what the server has', () async {
    final api = _Api()..failing['ORD-1'] = const ApiException(ApiErrorKind.network, '');
    final p = OrdersProvider(api, OfflineQueue());
    await p.fetch();
    await p.fail('ORD-1', 'x');
    expect(p.orders.first.status, OrderStatus.failed);
    expect(p.pendingCount, 1);
    api.failing['ORD-1'] = const ApiException(ApiErrorKind.conflict, 'This order is already delivered.');
    final said = p.messages.first;
    await p.fetch();
    expect(await said, contains('This order is already delivered.'));
    expect(p.orders.first.status, OrderStatus.inProgress);
    expect(p.pendingCount, 0);
  });

  test('a refusal is kept so the form can be corrected', () async {
    final api = _Api()..failing['ORD-1'] = const ApiException(ApiErrorKind.validation, 'Add a photo.');
    final p = OrdersProvider(api, OfflineQueue());
    await p.fetch();
    await p.fail('ORD-1', 'x');
    expect(p.refusal('ORD-1'), 'Add a photo.');
    api.failing.clear();
    await p.fail('ORD-1', 'x');
    expect(p.refusal('ORD-1'), isNull);
  });

  test('another driver signing in does not get the last one\'s orders', () async {
    final p = OrdersProvider(_Api(), OfflineQueue());
    await p.claim('1');
    await p.fetch();
    await p.claim('1');
    expect(p.orders, isNotEmpty);
    await p.claim('2');
    expect(p.orders, isEmpty);
  });

  test('a part of a number shows every match; a whole number only its order', () {
    final all = [order('ORD-0016'), order('ORD-00161'), order('ORD-0099')];
    List<String> ids(String q) => [for (final o in OrdersProvider.matchCodes(q, all)) o.id];
    expect(ids('0016'), ['ORD-0016', 'ORD-00161']);
    expect(ids('ord-0016'), ['ORD-0016']);
    expect(ids('LBL-ORD-00161-X'), ['ORD-00161']);
    expect(ids('00'), isEmpty);
  });

  test('cash is never called saved when the office did not answer', () async {
    final api = _SilentOffice();
    final p = CodReconcileProvider(api);
    await p.load();
    p.selectAll();
    expect(await p.submitSelected(), isFalse);
    expect(p.error, contains('check it before you submit again'));
    expect(api.loads, 2);
  });

  test('the release build talks to the live site', () {
    expect(resolveBaseUrl('prod', ''), 'https://ezzydelivery.qa/api/v1/');
  });

  test('a photo taken when Android closed the app comes back once', () async {
    expect(await ProofCamera.recover(lost: () async => 'p.jpg'), isNull);
    SharedPreferences.setMockInitialValues({'ezzy_photo_for': 'ORD-1'});
    final photo = await ProofCamera.recover(lost: () async => 'p.jpg');
    expect(photo?.orderId, 'ORD-1');
    expect(photo?.path, 'p.jpg');
    expect(await ProofCamera.recover(lost: () async => 'p.jpg'), isNull);
  });

  test('only a queued change is described as saved', () {
    const e = ApiException(ApiErrorKind.network, '');
    expect(e.userMessage, isNot(contains('saved')));
    expect(e.queuedMessage, contains('saved'));
  });

  Future<ProofResult? Function()> open(WidgetTester tester, Order o, {ProofResult? again, String? why}) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ProofResult? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => result = await showProofDialog(context, o, again: again, why: why),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return () => result;
  }

  const collect = Collect(amount: '250.00', cod: '250.00', fee: '0.00');

  testWidgets('a wrong amount is asked about; a refused form comes back filled in', (tester) async {
    final result = await open(tester, order('ORD-1', collect: collect),
        again: const ProofResult('p.jpg', collectedAmount: '25.00', paymentMethod: 'cash', otp: '1234'),
        why: 'Wrong delivery code.');
    expect(find.textContaining('Wrong delivery code.'), findsOneWidget);
    expect(find.text('1234'), findsOneWidget);
    expect(find.text('QAR 225.00 less than QAR 250.00'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Confirm delivery'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change it'));
    await tester.pumpAndSettle();
    expect(result(), isNull);
    await tester.enterText(find.widgetWithText(TextField, 'Amount collected (QAR)'), '250');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Confirm delivery'));
    await tester.pumpAndSettle();
    expect(result()?.collectedAmount, '250');
  });

  testWidgets('closing a started delivery asks first', (tester) async {
    await open(tester, order('ORD-1'), again: const ProofResult('p.jpg'));
    await tester.tap(find.byTooltip('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm delivery'), findsWidgets);
    await tester.tap(find.byTooltip('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('a refund must be paid before the delivery is confirmed', (tester) async {
    await open(tester, order('ORD-1', refund: const Refund(amount: '30.00')), again: const ProofResult('p.jpg'));
    expect(find.textContaining('Pay the refund'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(find.textContaining('Pay the refund'), findsNothing);
  });

  testWidgets('the report opens by itself and can be switched to yesterday', (tester) async {
    await tester.pumpWidget(Provider<ApiService>.value(
        value: MockApiService(), child: const MaterialApp(home: Scaffold(body: ReportScreen(orders: [])))));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(SelectableText), findsOneWidget);
    await tester.tap(find.text('Yesterday'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(SelectableText), findsOneWidget);
  });
}
