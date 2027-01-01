import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import '../config.dart';
import '../models/contact.dart';
import '../models/driver_work.dart';
import '../models/order.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';
import '../services/offline_queue.dart';
import '../services/secure_cache.dart';

class OrdersProvider extends ChangeNotifier {
  OrdersProvider(this._api, this._queue, [SecureCache? cache]) : _cache = cache ?? SecureCache() {
    _loadCache();
  }

  static const _cacheKey = 'ezzy_orders_cache';

  /// Encrypted-at-rest store: the order cache holds customer names, addresses
  /// and phone numbers, so it must not sit in plain SharedPreferences.
  final SecureCache _cache;

  /// Shows the last known orders at once, even with no signal (gap B7).
  Future<void> _loadCache() async {
    try {
      final raw = await _cache.read(_cacheKey);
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
      await _cache.write(_cacheKey, jsonEncode(orders.map((o) => o.toJson()).toList()));
    } catch (_) {}
  }
  final ApiService _api;
  final OfflineQueue _queue;

  List<Order> orders = [];

  /// Jobs nobody is on yet, and parcels to bring back. Online only.
  List<OpenJob> openJobs = const [];
  List<ParcelReturn> toReturn = const [];
  bool isLoading = false;
  String? error;
  int pendingCount = 0;

  /// The last refresh found no connection: what is shown may be old.
  bool offline = false;

  /// Why the server refused the last change to an order; the order was put back
  /// as it was. Cleared by the next try.
  final _refused = <String, String>{};
  String? refusal(String orderId) => _refused[orderId];

  /// Counts this driver's own changes, so a list asked for before one of them
  /// does not undo it on the screen when it arrives after.
  int _changes = 0;
  final _changedAt = <String, int>{};

  /// Messages for the UI to show once (sync results, rejected changes).
  final _messages = StreamController<String>.broadcast();
  Stream<String> get messages => _messages.stream;

  Timer? _timer;

  /// Looks again sooner than the usual refresh while there is no connection.
  Timer? _retry;
  bool _syncing = false;

  List<Order> get assigned => orders.where((o) => o.status.isActive).toList();
  /// Waiting for this driver to accept, and accepted jobs still to finish.
  List<Order> get toAccept => orders.where((o) => o.needsAccept).toList();
  List<Order> get inHand => orders.where((o) => o.status.isActive && !o.needsAccept).toList();
  List<Order> get completed => orders.where((o) => o.status.isCompleted).toList();

  /// Starts periodic refresh while the dashboard is open (gap 12).
  void startAutoRefresh() {
    _timer?.cancel();
    _timer = Timer.periodic(AppConfig.pollInterval, (_) => fetch(silent: true));
  }

  void stopAutoRefresh() {
    _timer?.cancel();
    _timer = null;
    _retry?.cancel();
  }

  /// Sends queued changes, then loads every page of today's orders (gap 9, 11).
  Future<void> fetch({bool silent = false}) async {
    if (_syncing || _claiming) return;
    _syncing = true;
    if (!silent) {
      isLoading = true;
      error = null;
      notifyListeners();
    }
    try {
      await _flushQueue();
      final asked = _changes;
      final now = DateTime.now();
      final from = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 30));
      // Without an end date the server stops at today and hides jobs already
      // assigned for later. A job can be postponed at most 60 days ahead.
      final to = DateTime(now.year, now.month, now.day).add(const Duration(days: 60));
      final all = <Order>[];
      String? cursor;
      do {
        final page = await _api.getOrders(from: from, to: to, cursor: cursor);
        all.addAll(page.orders);
        cursor = page.nextCursor;
      } while (cursor != null);

      // Keep local, unsynced versions of orders on top of server data.
      // Only while a change is really waiting: a refused one must not stay on show.
      final unsent = {for (final a in await _queue.items()) a.orderId};
      final keep = {
        for (final o in orders)
          if ((o.pendingSync && unsent.contains(o.id)) || (_changedAt[o.id] ?? 0) > asked) o.id: o,
      };
      orders = [for (final o in all) keep[o.id] ?? o];
      error = null;
      offline = false;
      unawaited(_saveCache());
      await _loadWork();
    } on ApiException catch (e) {
      if (!silent || orders.isEmpty) error = e.isRetryable ? 'Offline: showing last known orders.' : e.userMessage;
      if (orders.isNotEmpty && e.isRetryable) error = null;
      offline = e.isRetryable;
    } catch (_) {
      if (!silent) error = 'Failed to fetch orders.';
    } finally {
      isLoading = false;
      _syncing = false;
      _retry?.cancel();
      if (offline && _timer != null) {
        _retry = Timer(AppConfig.offlineRetryInterval, () => fetch(silent: true));
      }
      notifyListeners();
    }
  }

  /// Never fails the order list: an older server without these routes, or a lost
  /// signal, just keeps what was there.
  Future<void> _loadWork() async {
    try {
      final jobs = await _api.getOpenJobs();
      final returns = await _api.getParcelsToReturn();
      openJobs = jobs;
      toReturn = returns;
    } on ApiException catch (_) {
      // Keep the last lists.
    }
  }

  /// Takes an open job. Returns the server's reason when it is refused, else null.
  /// Not queued offline: someone else may take the job meanwhile.
  Future<String?> takeJob(OpenJob job) async {
    try {
      await _api.takeJob(job.taskId);
    } on ApiException catch (e) {
      return e.kind == ApiErrorKind.network || e.kind == ApiErrorKind.timeout
          ? 'No connection. The job was not taken.'
          : e.userMessage;
    }
    openJobs = [for (final j in openJobs) if (j.taskId != job.taskId) j];
    notifyListeners();
    await fetch(silent: true);
    return null;
  }

  /// Tells the office this parcel was given to the staff. Returns the server's
  /// reason when refused, else null. Online only, like [takeJob].
  Future<String?> handIn(ParcelReturn parcel) async {
    try {
      await _api.handInParcel(parcel.id);
      toReturn = await _api.getParcelsToReturn();
    } on ApiException catch (e) {
      unawaited(fetch(silent: true));
      return e.kind == ApiErrorKind.network || e.kind == ApiErrorKind.timeout
          ? 'No connection. Check the parcel again when you are online.'
          : e.userMessage;
    }
    notifyListeners();
    return null;
  }

  /// The parcel to bring back that a scanned label stands for.
  static ParcelReturn? matchParcel(String code, Iterable<ParcelReturn> among) {
    final q = code.trim().toLowerCase();
    if (q.length < 4) return null; // Too short to point at one parcel.
    Iterable<String> codes(ParcelReturn p) => {p.displayNumber.toLowerCase(), p.id.toLowerCase()};
    final exact = among.where((p) => codes(p).contains(q)).firstOrNull;
    if (exact != null) return exact;
    final close = among.where((p) => codes(p).any(q.contains)).toList();
    return close.length == 1 ? close.single : null; // Never guess between two parcels.
  }

  /// The order a scanned label or typed code stands for. Labels carry the order
  /// number, sometimes with a prefix, so either side may contain the other.
  static Order? matchCode(String code, Iterable<Order> among) {
    final q = code.trim().toLowerCase();
    if (q.isEmpty) return null;
    Iterable<String> codes(Order o) => {o.displayNumber.toLowerCase(), o.id.toLowerCase()};
    for (final o in among) {
      if (codes(o).contains(q)) return o;
    }
    if (q.length < 4) return null; // Too short to point at one parcel.
    for (final o in among) {
      if (codes(o).any((c) => c.contains(q) || q.contains(c))) return o;
    }
    return null;
  }

  /// Every order a code may stand for: just the exact one when there is one,
  /// otherwise all that come close, so the driver picks instead of the app guessing.
  static List<Order> matchCodes(String code, Iterable<Order> among) {
    final q = code.trim().toLowerCase();
    if (q.isEmpty) return const [];
    Set<String> codes(Order o) => {o.displayNumber.toLowerCase(), o.id.toLowerCase()};
    final exact = among.where((o) => codes(o).contains(q)).toList();
    if (exact.isNotEmpty || q.length < 4) return exact;
    // A label with a prefix holds the whole number: the longest one is the order.
    final inside = among.where((o) => codes(o).any(q.contains)).toList()
      ..sort((a, b) => b.displayNumber.length.compareTo(a.displayNumber.length));
    if (inside.isNotEmpty) return [inside.first];
    return among.where((o) => codes(o).any((c) => c.contains(q))).toList();
  }

  /// Accepts a job the office gave this driver. Returns the server's reason when
  /// refused, else null. Online only, like [takeJob].
  Future<String?> acceptOrder(Order order) async {
    final info = order.info;
    if (info == null) return 'This order cannot be accepted here.';
    try {
      await _api.takeJob(info.taskId);
    } on ApiException catch (e) {
      return e.kind == ApiErrorKind.network || e.kind == ApiErrorKind.timeout
          ? 'No connection. The order was not accepted.'
          : e.userMessage;
    }
    _replace(order.copyWith(info: info.withStatus('accepted')));
    await fetch(silent: true);
    return null;
  }

  Future<void> _flushQueue() async {
    final r = await _queue.flush(_api);
    for (final o in r.synced) {
      _replace(o.copyWith(pendingSync: await _queue.hasPendingFor(o.id)), notify: false);
    }
    for (final m in r.rejected) {
      final number = orders.where((o) => o.id == m.orderId).firstOrNull?.displayNumber ?? m.orderId;
      _messages.add('$number was not saved: ${m.reason}');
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

  /// Total: null when the order is no longer in the list (dropped by a poll
  /// that got a 404/403/cancelled, or cleared on logout/reset). Callers no-op
  /// rather than throwing a StateError out of a button handler.
  Order? _find(String id) => orders.where((o) => o.id == id).firstOrNull;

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
    if (previous == null) return; // Order gone from under us; nothing to apply.
    _refused.remove(orderId);
    _changedAt[orderId] = ++_changes;
    _replace(optimistic.copyWith(pendingSync: true));
    final action = await _queue.add(orderId, type, data);
    pendingCount = (await _queue.items()).length;
    notifyListeners();

    // Only send now if nothing older is waiting for this order.
    final first = (await _queue.items()).firstWhere((a) => a.orderId == orderId);
    if (first.id != action.id) return;

    try {
      final saved = await _queue.send(action, _api);
      await _queue.remove(action.id);
      _changedAt[orderId] = ++_changes;
      _replace(saved.copyWith(pendingSync: await _queue.hasPendingFor(orderId)));
    } on ApiException catch (e) {
      if (e.isRetryable || e.kind == ApiErrorKind.unauthorized) {
        // Keep the change queued (retryable) or wait for re-auth.
        _messages.add(_queue.saved
            ? e.queuedMessage
            : 'Not sent yet, and this phone could not store it. Keep the app open until you are back online.');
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
          _refused[orderId] = e.userMessage;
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

  Future<void> start(String id) async {
    final o = _find(id);
    if (o == null) return;
    await _apply(id, 'start', {}, o.copyWith(status: OrderStatus.inProgress, clearCompletedAt: true));
  }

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
          double? lng}) async {
    final o = _find(id);
    if (o == null) return;
    await _apply(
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
          o.copyWith(
              status: OrderStatus.delivered,
              proofOfDelivery: photo.path,
              paymentMethod: paymentMethod,
              completedAt: DateTime.now()));
  }

  Future<void> fail(String id, String reason,
      {String? reasonCode, String? photoPath, double? lat, double? lng}) async {
    final o = _find(id);
    if (o == null) return;
    await _apply(
        id,
        'fail',
        {
          'reason': reason,
          'reasonCode': reasonCode,
          'photoPath': photoPath,
          'lat': lat,
          'lng': lng,
        },
        o.copyWith(status: OrderStatus.failed, failureReason: reason, completedAt: DateTime.now()));
  }

  Future<void> postpone(String id, DateTime when) async {
    final o = _find(id);
    if (o == null) return;
    await _apply(id, 'postpone', {'when': when.toIso8601String()},
        o.copyWith(status: OrderStatus.postponed, deliveryWindow: TimeWindow(start: when)));
  }

  /// Driver corrects the drop-off pin/address. Optimistic: the place shows as
  /// "By Driver" at once; the server response corrects it on sync.
  Future<void> editLocation(String id,
      {double? lat, double? lng, String? zone, String? street, String? building, String? unit}) async {
    final order = _find(id);
    if (order == null) return;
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

  static const _ownerKey = 'ezzy_orders_owner';

  /// Nothing is sent while it is being settled whose work is on this phone.
  bool _claiming = false;

  /// Called on sign-in: what another driver left on this phone is not this one's.
  /// Their orders go; their unsent changes stay stored until they sign in again.
  Future<void> claim(String driverId) async {
    _claiming = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final owner = prefs.getString(_ownerKey);
      final stored = await _queue.signIn(driverId, previous: owner);
      if (owner != null && owner != driverId) await _forgetOrders();
      // Kept as it was when the phone's store is locked, so old work is not
      // taken for this driver's next time.
      if (stored) await prefs.setString(_ownerKey, driverId);
      // The saved orders may have been shown before it was known whose work waits.
      final unsent = {for (final a in await _queue.items()) a.orderId};
      orders = [for (final o in orders) o.copyWith(pendingSync: unsent.contains(o.id))];
      pendingCount = (await _queue.items()).length;
      final others = await _queue.othersWaiting();
      if (others > 0) {
        _messages.add('$others unsent change(s) of another driver are kept on this phone. '
            'They are sent when that driver signs in here again.');
      }
      notifyListeners();
    } finally {
      _claiming = false;
    }
  }

  /// Clears everything of this driver on logout, unsent changes too.
  Future<void> reset() async {
    await _queue.clear();
    await _forgetOrders();
  }

  /// The next driver sees nothing of the last one.
  Future<void> _forgetOrders() async {
    stopAutoRefresh();
    orders = [];
    openJobs = const [];
    toReturn = const [];
    pendingCount = 0;
    offline = false;
    _refused.clear();
    await _cache.remove(_cacheKey);
    notifyListeners();
  }

  @override
  void dispose() {
    stopAutoRefresh();
    _messages.close();
    super.dispose();
  }
}
