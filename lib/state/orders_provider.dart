import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import '../config.dart';
import '../models/contact.dart';
import '../models/order.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';
import '../services/offline_queue.dart';

class OrdersProvider extends ChangeNotifier {
  OrdersProvider(this._api, this._queue) {
    _loadCache();
  }

  static const _cacheKey = 'ezzy_orders_cache';

  /// Shows the last known orders at once, even with no signal (gap B7).
  Future<void> _loadCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null || orders.isNotEmpty) return;
      final list = (jsonDecode(raw) as List)
          .map((e) => Order.fromJson((e as Map).cast<String, dynamic>()))
          .toList();
      final pendingIds = (await _queue.items()).map((a) => a.orderId).toSet();
      orders = [for (final o in list) o.copyWith(pendingSync: pendingIds.contains(o.id))];
      pendingCount = (await _queue.items()).length;
      notifyListeners();
    } catch (_) {
      // A broken cache is not worth crashing for.
    }
  }

  Future<void> _saveCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, jsonEncode(orders.map((o) => o.toJson()).toList()));
    } catch (_) {}
  }
  final ApiService _api;
  final OfflineQueue _queue;

  List<Order> orders = [];
  bool isLoading = false;
  String? error;
  int pendingCount = 0;

  /// Messages for the UI to show once (sync results, rejected changes).
  final _messages = StreamController<String>.broadcast();
  Stream<String> get messages => _messages.stream;

  Timer? _timer;
  bool _syncing = false;

  List<Order> get assigned => orders.where((o) => o.status.isActive).toList();
  List<Order> get completed => orders.where((o) => o.status.isCompleted).toList();

  /// Starts periodic refresh while the dashboard is open (gap 12).
  void startAutoRefresh() {
    _timer?.cancel();
    _timer = Timer.periodic(AppConfig.pollInterval, (_) => fetch(silent: true));
  }

  void stopAutoRefresh() {
    _timer?.cancel();
    _timer = null;
  }

  /// Sends queued changes, then loads every page of today's orders (gap 9, 11).
  Future<void> fetch({bool silent = false}) async {
    if (_syncing) return;
    _syncing = true;
    if (!silent) {
      isLoading = true;
      error = null;
      notifyListeners();
    }
    try {
      await _flushQueue();
      final now = DateTime.now();
      final from = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 7));
      final all = <Order>[];
      String? cursor;
      do {
        final page = await _api.getOrders(from: from, cursor: cursor);
        all.addAll(page.orders);
        cursor = page.nextCursor;
      } while (cursor != null);

      // Keep local, unsynced versions of orders on top of server data.
      final pending = {for (final o in orders.where((o) => o.pendingSync)) o.id: o};
      orders = [for (final o in all) pending[o.id] ?? o];
      error = null;
      unawaited(_saveCache());
    } on ApiException catch (e) {
      if (!silent || orders.isEmpty) error = e.isRetryable ? 'Offline: showing last known orders.' : e.userMessage;
      if (orders.isNotEmpty && e.isRetryable) error = null;
    } catch (_) {
      if (!silent) error = 'Failed to fetch orders.';
    } finally {
      isLoading = false;
      _syncing = false;
      notifyListeners();
    }
  }

  Future<void> _flushQueue() async {
    final r = await _queue.flush(_api);
    for (final o in r.synced) {
      _replace(o.copyWith(pendingSync: await _queue.hasPendingFor(o.id)), notify: false);
    }
    for (final m in r.rejected) {
      _messages.add('Change not accepted: $m');
    }
    pendingCount = (await _queue.items()).length;
  }

  void _replace(Order u, {bool notify = true}) {
    orders = [for (final o in orders) o.id == u.id ? u : o];
    unawaited(_saveCache());
    if (notify) notifyListeners();
  }

  /// True while the driver has an order on the road (used for GPS sharing).
  bool get hasActiveDelivery => orders.any((o) => o.status == OrderStatus.inProgress);

  Order _find(String id) => orders.firstWhere((o) => o.id == id);

  /// Records call attempts as contact proof. Best-effort: the summary is shown
  /// at once and a failed send is ignored (never removes the order).
  Future<void> logContact(String orderId, List<ContactAttempt> attempts,
      {required String outcome, required bool trackingUnavailable}) async {
    final order = orders.where((o) => o.id == orderId).firstOrNull;
    if (order == null) return;
    DateTime? last;
    var longest = 0;
    for (final a in attempts) {
      if (last == null || a.startedAt.isAfter(last)) last = a.startedAt;
      if (a.durationSec > longest) longest = a.durationSec;
    }
    _replace(order.copyWith(
        contact: ContactSummary(
            attempts: attempts.length,
            lastCallAt: last,
            longestDurationSec: longest,
            outcome: outcome,
            trackingUnavailable: trackingUnavailable)));
    try {
      final saved = await _api.logContactAttempts(orderId, attempts,
          outcome: outcome, trackingUnavailable: trackingUnavailable);
      _replace(saved);
    } catch (_) {
      // Best-effort: keep the optimistic summary.
    }
  }

  /// Shows the change at once, saves it to the queue, then tries to send it.
  /// If there is no signal, it stays queued and syncs on the next refresh.
  Future<void> _apply(String orderId, String type, Map<String, dynamic> data, Order optimistic) async {
    final previous = _find(orderId);
    _replace(optimistic.copyWith(pendingSync: true));
    final action = await _queue.add(orderId, type, data);
    pendingCount = (await _queue.items()).length;
    notifyListeners();

    // Only send now if nothing older is waiting for this order.
    final first = (await _queue.items()).firstWhere((a) => a.orderId == orderId);
    if (first.id != action.id) return;

    try {
      final saved = await action.run(_api);
      await _queue.remove(action.id);
      _replace(saved.copyWith(pendingSync: await _queue.hasPendingFor(orderId)));
    } on ApiException catch (e) {
      if (e.isRetryable || e.kind == ApiErrorKind.unauthorized) {
        // Keep the change queued (retryable) or wait for re-auth.
        _messages.add(e.userMessage);
      } else {
        await _queue.remove(action.id);
        // Drop-and-reload on a 404 (order not found), a 403 (reassigned), or a
        // 409 that says the order was cancelled; the order is gone from under
        // the driver (spec §2.2, §5). Every other non-retryable failure rolls
        // the optimistic change back and keeps the order. (An expired proof-photo
        // 404 is a different path — it is handled by the image's errorBuilder and
        // never reaches here.)
        final cancelled =
            e.kind == ApiErrorKind.conflict && e.message.toLowerCase().contains('cancelled');
        if (e.kind == ApiErrorKind.forbidden || e.kind == ApiErrorKind.notFound || cancelled) {
          orders = [for (final o in orders) if (o.id != orderId) o];
          unawaited(_saveCache());
          _messages.add(e.userMessage);
          unawaited(fetch(silent: true));
        } else {
          _replace(previous);
          _messages.add(e.userMessage);
          if (e.kind == ApiErrorKind.conflict) unawaited(fetch(silent: true));
        }
      }
    } finally {
      pendingCount = (await _queue.items()).length;
      notifyListeners();
    }
  }

  Future<void> start(String id) =>
      _apply(id, 'start', {}, _find(id).copyWith(status: OrderStatus.inProgress, clearCompletedAt: true));

  Future<void> deliver(String id, File photo,
          {String? receivedBy,
          String? otp,
          bool codCollected = false,
          String? collectedAmount,
          String? paymentMethod,
          Map<String, String>? paymentSplit,
          String? paymentReference,
          String? feeUnpaidReason,
          bool refundPaid = false,
          String? refundAmount,
          String? signaturePath,
          double? lat,
          double? lng}) =>
      _apply(
          id,
          'deliver',
          {
            'path': photo.path,
            'receivedBy': receivedBy,
            'otp': otp,
            'codCollected': codCollected,
            'collectedAmount': collectedAmount,
            'paymentMethod': paymentMethod,
            // Stored as a JSON string so it survives SharedPreferences round-trips.
            'paymentSplit': paymentSplit == null ? null : jsonEncode(paymentSplit),
            'paymentReference': paymentReference,
            'feeUnpaidReason': feeUnpaidReason,
            'refundPaid': refundPaid,
            'refundAmount': refundAmount,
            'signaturePath': signaturePath,
            'lat': lat,
            'lng': lng,
          },
          _find(id).copyWith(
              status: OrderStatus.delivered,
              proofOfDelivery: photo.path,
              paymentMethod: paymentMethod,
              completedAt: DateTime.now()));

  Future<void> fail(String id, String reason,
          {String? reasonCode, String? photoPath, double? lat, double? lng}) =>
      _apply(
          id,
          'fail',
          {
            'reason': reason,
            'reasonCode': reasonCode,
            'photoPath': photoPath,
            'lat': lat,
            'lng': lng,
          },
          _find(id).copyWith(status: OrderStatus.failed, failureReason: reason, completedAt: DateTime.now()));

  Future<void> postpone(String id, DateTime when) => _apply(id, 'postpone', {'when': when.toIso8601String()},
      _find(id).copyWith(status: OrderStatus.postponed, deliveryWindow: TimeWindow(start: when)));

  /// Driver corrects the drop-off pin/address. Optimistic: the place shows as
  /// "By Driver" at once; the server response corrects it on sync.
  Future<void> editLocation(String id,
      {double? lat, double? lng, String? zone, String? street, String? building, String? unit}) {
    final order = _find(id);
    final cur = order.dropoffPlace;
    final place = Place(
        zone: zone ?? cur?.zone,
        street: street ?? cur?.street,
        building: building ?? cur?.building,
        unit: unit ?? cur?.unit,
        area: cur?.area,
        precision: 'by_driver',
        isCustomer: cur?.isCustomer ?? true);
    return _apply(
        id,
        'edit_location',
        {'lat': lat, 'lng': lng, 'zone': zone, 'street': street, 'building': building, 'unit': unit},
        order.copyWith(
            dropoffPlace: place, location: (lat != null && lng != null) ? GeoPoint(lat, lng) : null));
  }

  /// Clears everything on logout so the next driver sees nothing of this one.
  Future<void> reset() async {
    stopAutoRefresh();
    orders = [];
    pendingCount = 0;
    await _queue.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_cacheKey);
    notifyListeners();
  }

  @override
  void dispose() {
    stopAutoRefresh();
    _messages.close();
    super.dispose();
  }
}
