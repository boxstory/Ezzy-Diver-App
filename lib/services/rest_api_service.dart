import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/order.dart';
import '../models/contact.dart';
import '../models/driver_profile.dart';
import '../models/driver_vehicle.dart';
import '../models/transaction.dart';
import '../models/settlement.dart';
import '../models/driver_stats.dart';
import '../models/app_notification.dart';
import '../models/cod_pending.dart';
import '../models/cod_submit_result.dart';
import '../models/hub_batch.dart';
import '../models/parsed_address.dart';
import '../models/driver_work.dart';
import 'api_exception.dart';
import 'api_service.dart';
import 'google_auth.dart';
import 'session_store.dart';
import 'upload_file.dart';

/// Outcome of a token refresh. [unreachable] means the refresh *response was
/// lost* (no answer), which must not sign the driver out — see [RestApiService._refresh].
enum _RefreshOutcome { refreshed, rejected, unreachable }

/// Talks to the REST backend described in docs/API.md (gap 1).
class RestApiService implements ApiService {
  RestApiService({required String baseUrl, required SessionStore session, http.Client? client})
      : _base = Uri.parse(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/'),
        _session = session,
        _client = client ?? http.Client();

  final Uri _base;
  final SessionStore _session;
  final http.Client _client;
  Future<_RefreshOutcome>? _refreshing;

  @override
  void Function(String? message)? onUnauthorized;

  /// Backoff before retrying a refresh whose response was lost. A test seam so
  /// the retry can be exercised without a real delay.
  @visibleForTesting
  Duration refreshRetryBackoff = const Duration(seconds: 1);

  /// The backend has no vehicles/ or avatar/ route.
  @override
  bool get canEditProfile => false;

  // ---------- auth ----------

  @override
  Future<AuthSession> login(String email, String password) async {
    final j = await _send('POST', 'auth/login',
        body: {'email': email.trim(), 'password': password}, auth: false);
    return _saveSession(j);
  }

  @override
  Future<AuthSession> loginWithGoogle(GoogleGrant grant) async =>
      _saveSession(await _send('POST', 'auth/google', body: {'code': grant.code, 'verifier': grant.verifier}, auth: false));

  Future<AuthSession> _saveSession(Object? j) async {
    final s = AuthSession.fromJson(j as Map<String, dynamic>);
    await _session.save(s);
    return s;
  }

  @override
  Future<void> logout() async {
    try {
      await _send('POST', 'auth/logout', body: {'refreshToken': (await _session.load())?.refreshToken});
    } catch (_) {
      // Offline or already expired: still sign out locally.
    } finally {
      await _session.clear();
    }
  }

  /// Swaps the refresh token for a new access token. Only one refresh runs at a
  /// time. A refresh whose *response is lost* (timeout / dropped connection) is
  /// retried with the SAME refresh token — the backend honours it for 60 seconds
  /// (docs/BACKEND_CHANGES.md, Sessions) — rather than signing the driver out on
  /// a momentary blip. A refresh the server actually answers (any status) is its
  /// verdict and is final.
  Future<_RefreshOutcome> _refresh() {
    return _refreshing ??= () async {
      try {
        final token = (await _session.load())?.refreshToken;
        if (token == null) return _RefreshOutcome.rejected;
        const maxTries = 4; // 1 try + 3 retries; ~7s of backoff, well under 60s
        for (var i = 0; i < maxTries; i++) {
          try {
            final j = await _send('POST', 'auth/refresh',
                body: {'refreshToken': token}, auth: false, retryOn401: false);
            await _session.save(AuthSession.fromJson(j as Map<String, dynamic>));
            return _RefreshOutcome.refreshed;
          } on ApiException catch (e) {
            // A response we received (any status) is the server's verdict: stop.
            if (e.statusCode != null) return _RefreshOutcome.rejected;
            // No response — the refresh was lost. Retry with the same token.
            if (i == maxTries - 1) return _RefreshOutcome.unreachable;
            await Future<void>.delayed(refreshRetryBackoff * (1 << i));
          }
        }
        return _RefreshOutcome.unreachable;
      } catch (_) {
        // An unexpected error is treated as a lost response, not a sign-out.
        return _RefreshOutcome.unreachable;
      } finally {
        _refreshing = null;
      }
    }();
  }

  // ---------- orders ----------

  @override
  Future<OrdersPage> getOrders({DateTime? from, DateTime? to, String? cursor, int limit = 50}) async {
    // Blank/omitted paging params are never sent: a null date or an empty
    // cursor means "not a filter", not an empty-string query value.
    final j = await _send('GET', 'driver/orders', query: {
      if (from != null) 'from': from.toUtc().toIso8601String(),
      if (to != null) 'to': to.toUtc().toIso8601String(),
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
      'limit': '$limit',
    }) as Map<String, dynamic>;
    final list = (j['orders'] as List).map((e) => Order.fromJson((e as Map).cast<String, dynamic>())).toList();
    return OrdersPage(list, nextCursor: j['nextCursor'] as String?);
  }

  @override
  Future<Order> updateOrderStatus(String orderId, OrderStatus status) async =>
      _order(await _send('POST', 'orders/${Uri.encodeComponent(orderId)}/status', body: {'status': status.wire}));

  @override
  Future<Order> addFailureReason(String orderId, String reason,
      {String? reasonCode, String? photoPath, double? lat, double? lng}) async {
    if (photoPath == null || photoPath.isEmpty) {
      return _order(await _send('POST', 'orders/${Uri.encodeComponent(orderId)}/fail', body: {
        'reason': reason,
        if (reasonCode != null && reasonCode.isNotEmpty) 'reasonCode': reasonCode,
        if (lat != null) 'lat': lat,
        if (lng != null) 'lng': lng,
      }));
    }
    Future<http.BaseRequest> build() async {
      final req = http.MultipartRequest('POST', _url('orders/${Uri.encodeComponent(orderId)}/fail'));
      req.fields['reason'] = reason;
      if (reasonCode != null && reasonCode.isNotEmpty) req.fields['reasonCode'] = reasonCode;
      if (lat != null) req.fields['lat'] = '$lat';
      if (lng != null) req.fields['lng'] = '$lng';
      req.files.add(await http.MultipartFile.fromPath('photo', photoPath));
      return req;
    }
    return _order(await _sendRaw(build, timeout: AppConfig.uploadTimeout));
  }

  @override
  Future<Order> logContactAttempts(String orderId, List<ContactAttempt> attempts,
          {required String outcome, required bool trackingUnavailable}) async =>
      _order(await _send('POST', 'orders/${Uri.encodeComponent(orderId)}/contact', body: {
        'attempts': attempts.map((a) => a.toJson()).toList(),
        'outcome': outcome,
        'trackingUnavailable': trackingUnavailable,
      }));

  @override
  Future<Order> postponeOrder(String orderId, DateTime when) async =>
      _order(await _send('POST', 'orders/${Uri.encodeComponent(orderId)}/postpone',
          body: {'scheduledAt': when.toUtc().toIso8601String()}));

  @override
  Future<Order> editOrderLocation(String orderId,
          {double? lat, double? lng, String? zone, String? street, String? building, String? unit}) async =>
      _order(await _send('POST', 'orders/${Uri.encodeComponent(orderId)}/location', body: {
        if (lat != null) 'lat': lat,
        if (lng != null) 'lng': lng,
        if (zone != null) 'zone': zone,
        if (street != null) 'street': street,
        if (building != null) 'building': building,
        if (unit != null) 'unit': unit,
      }));

  @override
  Future<ParsedAddress> parseOrderAddress(String orderId, String text) async {
    final j = await _send('POST', 'orders/${Uri.encodeComponent(orderId)}/parse', body: {'text': text});
    return ParsedAddress.fromJson((j as Map).cast<String, dynamic>());
  }

  @override
  Future<Order> addProofOfDelivery(String orderId, File photo,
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
    Future<http.BaseRequest> build() async {
      final req = http.MultipartRequest('POST', _url('orders/${Uri.encodeComponent(orderId)}/proof'));
      req.files.add(await http.MultipartFile.fromPath('photo', photo.path));
      if (receivedBy != null && receivedBy.isNotEmpty) req.fields['receivedBy'] = receivedBy;
      if (otp != null && otp.isNotEmpty) req.fields['otp'] = otp;
      req.fields['codCollected'] = codCollected ? 'true' : 'false';
      // Money is sent as strings; never float-parsed.
      if (collectedAmount != null) req.fields['collectedAmount'] = collectedAmount;
      if (paymentMethod != null && paymentMethod.isNotEmpty) req.fields['paymentMethod'] = paymentMethod;
      if (paymentSplit != null && paymentSplit.isNotEmpty) req.fields['paymentSplit'] = jsonEncode(paymentSplit);
      if (paymentReference != null && paymentReference.isNotEmpty) req.fields['paymentReference'] = paymentReference;
      if (feeUnpaidReason != null && feeUnpaidReason.isNotEmpty) req.fields['feeUnpaidReason'] = feeUnpaidReason;
      if (refundPaid) req.fields['refundPaid'] = 'true';
      if (refundAmount != null && refundAmount.isNotEmpty) req.fields['refundAmount'] = refundAmount;
      if (lat != null) req.fields['lat'] = '$lat';
      if (lng != null) req.fields['lng'] = '$lng';
      if (signaturePath != null && signaturePath.isNotEmpty) {
        req.files.add(await http.MultipartFile.fromPath('signature', signaturePath));
      }
      return req;
    }
    return _order(await _sendRaw(build, timeout: AppConfig.uploadTimeout));
  }

  @override
  Future<List<OpenJob>> getOpenJobs() async {
    final j = await _send('GET', 'driver/jobs');
    final raw = (j is Map && j['jobs'] is List) ? j['jobs'] as List : const [];
    return raw.whereType<Map>().map((e) => OpenJob.fromJson(e.cast<String, dynamic>())).toList();
  }

  @override
  Future<void> takeJob(int taskId) async =>
      throw const ApiException(ApiErrorKind.validation, "Taking a job isn't supported by this API");

  @override
  Future<List<ParcelReturn>> getParcelsToReturn() async {
    // Reached straight from handIn (which catches only ApiException), so a
    // malformed 2xx body must never throw a TypeError out of it.
    final j = await _send('GET', 'driver/returns');
    final raw = (j is Map && j['returns'] is List) ? j['returns'] as List : const [];
    return raw.whereType<Map>().map((e) => ParcelReturn.fromJson(e.cast<String, dynamic>())).toList();
  }

  @override
  Future<void> handInParcel(String id) async {
    await _send('POST', 'driver/returns/${Uri.encodeComponent(id)}/hand-in', body: const {});
  }

  @override
  Future<CashSummary?> getCashSummary() async =>
      CashSummary.fromJson((await _send('GET', 'driver/cash') as Map).cast<String, dynamic>());

  @override
  Future<String> dailyReport(DateTime day) async {
    final d = '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
    final j = await _send('GET', 'driver/reports/daily', query: {'date': d});
    return (j is Map && j['report'] != null) ? j['report'].toString() : '';
  }

  @override
  Future<void> sendLocation(LocationPing ping) async {
    await _send('POST', 'driver/location', body: ping.toJson());
  }

  @override
  Future<void> registerDevice(String pushToken, String platform) async {
    await _send('POST', 'driver/devices', body: {'token': pushToken, 'platform': platform});
  }

  @override
  Future<void> reportError(String message, String? stack) async {
    try {
      final s = await _session.load();
      await _send('POST', 'app/errors',
          auth: s != null,
          retryOn401: false,
          body: {
            'message': message.length > 2000 ? message.substring(0, 2000) : message,
            'stack': (stack != null && stack.length > 8000) ? stack.substring(0, 8000) : stack,
            'platform': Platform.operatingSystem,
            'at': DateTime.now().toUtc().toIso8601String(),
          });
    } catch (_) {
      // Never let error reporting cause another error.
    }
  }

  // ---------- Phase 2 (generic REST shapes) ----------

  @override
  Future<DriverStats> getEarningsSummary({String period = 'month'}) async {
    final dash = await _send('GET', 'driver/dashboard') as Map<String, dynamic>;
    var stats = DriverStats.fromDashboard(dash);
    final perf = await _send('GET', 'driver/performance-metrics', query: {'period': period});
    if (perf is Map) stats = stats.withPerformance(perf.cast<String, dynamic>());
    return stats;
  }

  @override
  Future<List<Transaction>> getTransactions({String? type, DateTime? from, DateTime? to}) async {
    final j = await _send('GET', 'driver/transactions', query: {
      if (type != null) 'type': type,
      if (from != null) 'start_date': _ymd(from),
      if (to != null) 'end_date': _ymd(to),
    });
    return _txnList(j);
  }

  @override
  Future<List<Settlement>> getSettlements({String? status}) async {
    final j = await _send('GET', 'driver/settlements', query: {if (status != null) 'status': status});
    final raw = (j is Map && j['settlements'] is List) ? j['settlements'] as List : (j is List ? j : const []);
    return raw.whereType<Map>().map((e) => Settlement.fromJson(e.cast<String, dynamic>())).toList();
  }

  @override
  Future<NotificationsPage> getNotifications({bool unreadOnly = false}) async {
    final j = await _send('GET', 'driver/notifications', query: {if (unreadOnly) 'unread': '1'});
    return NotificationsPage.fromJson((j as Map).cast<String, dynamic>());
  }

  @override
  Future<int> markNotificationsRead({List<int>? ids}) async {
    final j = await _send('POST', 'driver/notifications/mark-read', body: {if (ids != null) 'ids': ids});
    return (j is Map && j['marked_read'] is int) ? j['marked_read'] as int : (ids?.length ?? 0);
  }

  @override
  Future<DriverProfile> getProfile() async =>
      DriverProfile.fromJson((await _send('GET', 'driver/profile') as Map).cast<String, dynamic>());

  @override
  Future<DriverProfile> setAvailability(String availability) async {
    await _send('POST', 'driver/status', body: {'availability': availability});
    return getProfile();
  }

  // ---------- Phase 3 (generic REST shapes) ----------

  @override
  Future<CodPending> getPendingCod() async =>
      CodPending.fromJson((await _send('GET', 'driver/cod/pending') as Map).cast<String, dynamic>());

  @override
  Future<CodSubmitResult> submitCod(int taskId,
      {String paymentMethod = 'cash', Map<String, String>? paymentSplit, String? notes}) async {
    final j = await _send('POST', 'driver/cod/submit', body: {
      'task_id': taskId,
      'payment_method': paymentMethod,
      if (paymentSplit != null && paymentSplit.isNotEmpty) 'payment_split': paymentSplit,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
    });
    return CodSubmitResult.single((j as Map).cast<String, dynamic>());
  }

  @override
  Future<CodSubmitResult> submitCodBulk(List<int> taskIds,
      {String paymentMethod = 'cash', String? notes}) async {
    final j = await _send('POST', 'driver/cod/submit-bulk', body: {
      'task_ids': taskIds,
      'payment_method': paymentMethod,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
    });
    return CodSubmitResult.bulk((j as Map).cast<String, dynamic>());
  }

  @override
  Future<CodSubmitResult> confirmElectronic({String? notes}) async {
    final j = await _send('POST', 'driver/cod/confirm-electronic', body: {
      if (notes != null && notes.isNotEmpty) 'notes': notes,
    });
    return CodSubmitResult.confirm((j as Map).cast<String, dynamic>());
  }

  @override
  Future<Transaction> getTransaction(String code) async => Transaction.fromJson(
      (await _send('GET', 'driver/transactions/${Uri.encodeComponent(code)}') as Map).cast<String, dynamic>());

  @override
  Future<Settlement> getSettlement(String code) async => Settlement.fromJson(
      (await _send('GET', 'driver/settlements/${Uri.encodeComponent(code)}') as Map).cast<String, dynamic>());

  @override
  Future<List<HubBatch>> getHubBatches() async {
    final j = await _send('GET', 'driver/hub-batches');
    final raw = j is List ? j : (j is Map && j['batches'] is List ? j['batches'] as List : const []);
    return raw.map((e) => HubBatch.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  @override
  Future<HubBatch> getHubBatch(int id) async =>
      HubBatch.fromJson((await _send('GET', 'driver/hub-batches/$id') as Map).cast<String, dynamic>());

  @override
  Future<void> acceptHubBatch(int id) async {
    await _send('POST', 'driver/hub-batches/$id/accept', body: const {});
  }

  @override
  Future<String> updateHubBatchStatus(int id, String status) async {
    final j = await _send('POST', 'driver/hub-batches/$id/status', body: {'status': status});
    final s = (j is Map ? j['status'] : null);
    return s is String && s.isNotEmpty ? s : status;
  }

  @override
  Future<String> uploadDocument({
    required String documentType,
    required String documentNo,
    String? expiry,
    String? frontPath,
    String? backPath,
  }) async {
    Future<http.BaseRequest> build() async {
      final req = http.MultipartRequest('POST', _url('driver/documents/upload'));
      req.fields['document_type'] = documentType;
      req.fields['document_no'] = documentNo;
      if (expiry != null && expiry.isNotEmpty) req.fields['document_expiry_date'] = expiry;
      if (frontPath != null && frontPath.isNotEmpty) {
        req.files.add(await http.MultipartFile.fromPath('document_file', frontPath));
      }
      if (backPath != null && backPath.isNotEmpty) {
        req.files.add(await http.MultipartFile.fromPath('document_file_back', backPath));
      }
      return req;
    }
    final j = await _sendRaw(build, timeout: AppConfig.uploadTimeout);
    final action = (j is Map ? j['action'] : null);
    return action is String && action.isNotEmpty ? action : 'created';
  }

  @override
  Future<DriverVehicle> addVehicle({
    required String vehicleType,
    String? vehicleNo,
    String? vehicleModel,
    String? vehicleColor,
    String vehicleStatus = 'active',
  }) async {
    final j = await _send('POST', 'driver/vehicles', body: {
      'vehicle_type': vehicleType,
      if (vehicleNo != null) 'vehicle_no': vehicleNo,
      if (vehicleModel != null) 'vehicle_model': vehicleModel,
      if (vehicleColor != null) 'vehicle_color': vehicleColor,
      'vehicle_status': vehicleStatus,
    });
    return DriverVehicle.fromJson((j as Map).cast<String, dynamic>());
  }

  @override
  Future<DriverVehicle> updateVehicle(
    int id, {
    String? vehicleType,
    String? vehicleNo,
    String? vehicleModel,
    String? vehicleColor,
    String? vehicleStatus,
  }) async {
    final j = await _send('PATCH', 'driver/vehicles/$id', body: {
      if (vehicleType != null) 'vehicle_type': vehicleType,
      if (vehicleNo != null) 'vehicle_no': vehicleNo,
      if (vehicleModel != null) 'vehicle_model': vehicleModel,
      if (vehicleColor != null) 'vehicle_color': vehicleColor,
      if (vehicleStatus != null) 'vehicle_status': vehicleStatus,
    });
    return DriverVehicle.fromJson((j as Map).cast<String, dynamic>());
  }

  @override
  Future<String> uploadAvatar(String photoPath) async {
    Future<http.BaseRequest> build() async {
      final req = http.MultipartRequest('POST', _url('driver/avatar'));
      req.files.add(await uploadFile('photo', photoPath));
      return req;
    }
    final j = await _sendRaw(build, timeout: AppConfig.uploadTimeout);
    final url = (j is Map ? j['photo'] : null);
    return url is String ? url : '';
  }

  // ---------- plumbing ----------

  Order _order(Object? j) => Order.fromJson((j as Map).cast<String, dynamic>());

  List<Transaction> _txnList(Object? j) {
    final raw = (j is Map && j['transactions'] is List) ? j['transactions'] as List : (j is List ? j : const []);
    return raw.whereType<Map>().map((e) => Transaction.fromJson(e.cast<String, dynamic>())).toList();
  }

  String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Uri _url(String path, [Map<String, String>? query]) =>
      _base.resolve(path).replace(queryParameters: (query == null || query.isEmpty) ? null : query);

  Future<Object?> _send(String method, String path,
      {Map<String, Object?>? body, Map<String, String>? query, bool auth = true, bool retryOn401 = true}) {
    Future<http.BaseRequest> build() async {
      final r = http.Request(method, _url(path, query));
      if (body != null) {
        r.headers['Content-Type'] = 'application/json';
        r.body = jsonEncode(body);
      }
      return r;
    }
    return _sendRaw(build, auth: auth, retryOn401: retryOn401);
  }

  Future<Object?> _sendRaw(Future<http.BaseRequest> Function() build,
      {bool auth = true, bool retryOn401 = true, Duration timeout = AppConfig.requestTimeout}) async {
    final req = await build();
    req.headers['Accept'] = 'application/json';
    if (auth) {
      final s = await _session.load();
      if (s != null) req.headers['Authorization'] = 'Bearer ${s.accessToken}';
    }

    http.Response res;
    try {
      Future<http.Response> send(http.BaseRequest r) async =>
          http.Response.fromStream(await _client.send(r).timeout(timeout));
      try {
        res = await send(req);
      } on http.ClientException {
        // The kept-open connection had been closed. Loading again is safe; a
        // change is not sent twice here, the offline queue looks after it.
        if (req.method != 'GET') rethrow;
        res = await send((await build())..headers.addAll(req.headers));
      }
    } on TimeoutException {
      throw const ApiException(ApiErrorKind.timeout, 'Request timed out');
    } on SocketException catch (e) {
      throw ApiException(ApiErrorKind.network, e.message);
    } on http.ClientException catch (e) {
      throw ApiException(ApiErrorKind.network, e.message);
    }

    if (res.statusCode == 401 && auth && retryOn401) {
      final message = _messageOf(res);
      // A switched-off account ("...can no longer use the app...") is final:
      // show its message and sign out without a pointless refresh (spec §2c).
      if (!_accountDisabled(message)) {
        final outcome = await _refresh();
        if (outcome == _RefreshOutcome.refreshed) {
          return _sendRaw(build, auth: auth, retryOn401: false, timeout: timeout);
        }
        // Lost refresh response: keep the session so the next call retries with
        // the same (still-valid for 60s) refresh token, rather than sign out.
        if (outcome == _RefreshOutcome.unreachable) return _decode(res);
      }
      await _session.clear();
      onUnauthorized?.call(message.isEmpty ? null : message);
    }
    return _decode(res);
  }

  /// The server's `{"message": "..."}` text, or '' when there is none.
  static String _messageOf(http.Response res) {
    if (res.body.isEmpty) return '';
    try {
      final j = jsonDecode(res.body);
      if (j is Map && j['message'] is String) return j['message'] as String;
    } catch (_) {}
    return '';
  }

  /// A 401 that means the account was switched off, not merely expired.
  static bool _accountDisabled(String message) =>
      message.toLowerCase().contains('no longer use');

  Object? _decode(http.Response res) {
    Object? json;
    if (res.body.isNotEmpty) {
      try {
        json = jsonDecode(res.body);
      } catch (_) {
        json = null;
      }
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return json;

    final msg = (json is Map && json['message'] is String) ? json['message'] as String : 'HTTP ${res.statusCode}';
    final kind = switch (res.statusCode) {
      400 || 422 => ApiErrorKind.validation,
      401 => ApiErrorKind.unauthorized,
      403 => ApiErrorKind.forbidden,
      404 => ApiErrorKind.notFound,
      408 => ApiErrorKind.timeout,
      409 => ApiErrorKind.conflict,
      429 => ApiErrorKind.rateLimited,
      >= 500 => ApiErrorKind.server,
      _ => ApiErrorKind.unknown,
    };
    throw ApiException(kind, msg, statusCode: res.statusCode);
  }
}
