import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/order.dart';
import '../models/contact.dart';
import '../models/task_mapper.dart';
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

/// Talks to the Django ezzydelivery backend's `/api/v1/driver/...` API, which
/// uses DRF TokenAuthentication and a `DeliveryTask` domain. This adapter maps
/// the app's [ApiService] contract onto those real endpoints (see the Phase 1
/// spec). DRF tokens do not expire or refresh, so a 401 forces re-login.
///
/// Transport (per the plan's Assumptions): every path ends in a trailing slash
/// (Django `APPEND_SLASH`) and auth is the `Token <key>` header, not Bearer —
/// this is the current backend. The clean Bearer/refresh variant lives in
/// [RestApiService] for when the backend migrates.
///
/// [postponeOrder] has no server endpoint yet (Open Question a): it throws a
/// validation error until the backend adds one.
class EzzyApiService implements ApiService {
  EzzyApiService({required String baseUrl, required SessionStore session, http.Client? client})
      : _base = Uri.parse(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/'),
        _session = session,
        _client = client ?? http.Client();

  final Uri _base;
  final SessionStore _session;
  final http.Client _client;

  @override
  void Function(String? message)? onUnauthorized;

  /// The backend has no vehicles/ or avatar/ route.
  @override
  bool get canEditProfile => false;

  // ---------- auth ----------

  @override
  Future<AuthSession> login(String email, String password) async => _saveSession(await _send(
      'POST', 'driver/login/',
      body: {'username': email.trim(), 'password': password}, auth: false));

  @override
  Future<AuthSession> loginWithGoogle(GoogleGrant grant) async => _saveSession(
      await _send('POST', 'driver/google-login/', body: {'code': grant.code, 'verifier': grant.verifier}, auth: false));

  Future<AuthSession> _saveSession(Object? json) async {
    final j = json as Map<String, dynamic>;
    final driver = (j['driver'] as Map?)?.cast<String, dynamic>() ?? const {};
    final profile = (driver['profile'] as Map?)?.cast<String, dynamic>() ?? const {};
    final name = [profile['first_name'], profile['last_name']]
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .join(' ');
    final session = AuthSession(
      user: User(
        id: (driver['driver_id'] ?? '').toString(),
        name: name.isNotEmpty ? name : (driver['driver_code']?.toString() ?? 'Driver'),
        email: (profile['email'] ?? '') as String,
        role: 'driver',
        phone: (driver['driver_phone'] ?? profile['phone']) as String?,
      ),
      accessToken: j['token'] as String,
      refreshToken: null,
      expiresAt: null,
    );
    await _session.save(session);
    return session;
  }

  @override
  Future<void> logout() async {
    try {
      await _send('POST', 'driver/logout/', body: const {});
    } catch (_) {
      // Offline or already expired: still sign out locally.
    } finally {
      await _session.clear();
    }
  }

  // ---------- tasks (the app calls them orders) ----------

  @override
  Future<OrdersPage> getOrders({DateTime? from, DateTime? to, String? cursor, int limit = 50}) async {
    final j = await _send('GET', 'driver/tasks/');
    // Tolerate an empty 200 body or a paginated {results:[…]} wrapper instead of
    // throwing a TypeError on the bare-array assumption.
    final raw = j is List ? j : (j is Map && j['results'] is List ? j['results'] as List : const []);
    final list = raw.whereType<Map>().map((e) => taskToOrder(e.cast<String, dynamic>())).toList();
    return OrdersPage(list, nextCursor: null);
  }

  /// The task number (DLT-...) for a numeric task [id]. The orders API names
  /// orders by task number; this resolves ids saved by older app versions.
  Future<String> taskNumberFor(String id) async {
    final j = await _send('GET', 'driver/tasks/$id/');
    final number = j is Map ? j['dl_task_number'] : null;
    if (number is String && number.isNotEmpty) return number;
    throw const ApiException(ApiErrorKind.notFound, 'Order not found.');
  }

  @override
  Future<Order> updateOrderStatus(String orderId, OrderStatus status) async {
    if (status != OrderStatus.inProgress) {
      final j = await _send('POST', 'driver/tasks/$orderId/status/', body: {'status': status.wire});
      return _orderFrom(j, orderId);
    }
    // "Start" maps to out_for_delivery, but the backend state machine only
    // allows that from `accepted` or later (state_machine.py DRIVER_TRANSITIONS).
    // A freshly assigned task is rejected with a 400 — so on a validation
    // failure we accept the task first, then retry, instead of dropping Start.
    Future<Order> post(String wire) async =>
        _orderFrom(await _send('POST', 'driver/tasks/$orderId/status/', body: {'status': wire}), orderId);
    try {
      return await post('out_for_delivery');
    } on ApiException catch (e) {
      if (e.kind != ApiErrorKind.validation) rethrow;
      await _send('POST', 'driver/tasks/$orderId/status/', body: {'status': 'accepted'});
      return post('out_for_delivery');
    }
  }

  @override
  Future<Order> addFailureReason(String orderId, String reason,
      {String? reasonCode, String? photoPath, double? lat, double? lng}) async {
    // No photo: a plain JSON POST (keeps lat/lng as numbers). With a photo:
    // switch to multipart so the evidence image rides along.
    if (photoPath == null || photoPath.isEmpty) {
      final j = await _send('POST', 'driver/tasks/$orderId/complete/', body: {
        'status': 'failed',
        'notes': reason,
        if (reasonCode != null && reasonCode.isNotEmpty) 'reason_code': reasonCode,
        if (lat != null) 'latitude': lat,
        if (lng != null) 'longitude': lng,
      });
      return _orderFrom(j, orderId);
    }
    final fields = <String, String>{
      'status': 'failed',
      'notes': reason,
      if (reasonCode != null && reasonCode.isNotEmpty) 'reason_code': reasonCode,
      if (lat != null) 'latitude': '$lat',
      if (lng != null) 'longitude': '$lng',
    };
    final j = await _sendMultipartFiles('driver/tasks/$orderId/complete/',
        fields: fields, files: {'photo': photoPath});
    return _orderFrom(j, orderId);
  }

  @override
  Future<Order> logContactAttempts(String orderId, List<ContactAttempt> attempts,
      {required String outcome, required bool trackingUnavailable}) async {
    // The legacy task API has no contact-log route yet, like postpone.
    throw const ApiException(ApiErrorKind.validation, "Contact logging isn't supported by the server yet");
  }

  @override
  Future<Order> postponeOrder(String orderId, DateTime when) async {
    throw const ApiException(ApiErrorKind.validation, "Postpone isn't supported by the server yet");
  }

  @override
  Future<Order> editOrderLocation(String orderId,
      {double? lat, double? lng, String? zone, String? street, String? building, String? unit}) async {
    // The legacy task API has no edit-location route (it exists only on the
    // /api/v1/orders/{id}/location driver API), like postpone.
    throw const ApiException(ApiErrorKind.validation, "Editing the location isn't supported by the server yet");
  }

  @override
  Future<ParsedAddress> parseOrderAddress(String orderId, String text) async {
    // Only the /api/v1/orders/{id}/parse driver API has this; no legacy route.
    throw const ApiException(ApiErrorKind.validation, "Address parsing isn't supported by the server yet");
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
    final fields = <String, String>{
      'status': 'delivered',
      'cod_collected': codCollected ? 'true' : 'false',
    };
    final note = [receivedBy, otp == null || otp.isEmpty ? null : 'code:$otp']
        .whereType<String>()
        .where((s) => s.isNotEmpty)
        .join(' ');
    if (note.isNotEmpty) fields['notes'] = note;
    // Money stays a string end to end — never parsed to a double here.
    if (collectedAmount != null) fields['cod_amount_collected'] = collectedAmount;
    if (paymentMethod != null && paymentMethod.isNotEmpty) fields['payment_method'] = paymentMethod;
    if (paymentSplit != null && paymentSplit.isNotEmpty) fields['payment_split'] = jsonEncode(paymentSplit);
    if (paymentReference != null && paymentReference.isNotEmpty) fields['payment_reference'] = paymentReference;
    if (feeUnpaidReason != null && feeUnpaidReason.isNotEmpty) fields['fee_unpaid_reason'] = feeUnpaidReason;
    if (refundPaid) fields['refund_paid'] = 'true';
    if (refundAmount != null && refundAmount.isNotEmpty) fields['refund_amount'] = refundAmount;
    if (lat != null) fields['latitude'] = '$lat';
    if (lng != null) fields['longitude'] = '$lng';
    final files = <String, String>{
      'photo': photo.path,
      if (signaturePath != null && signaturePath.isNotEmpty) 'signature': signaturePath,
    };
    final j = await _sendMultipartFiles('driver/tasks/$orderId/complete/', fields: fields, files: files);
    return _orderFrom(j, orderId);
  }

  /// The legacy API lists neither open jobs nor returns; only taking a job is here.
  @override
  Future<List<OpenJob>> getOpenJobs() async => const [];

  @override
  Future<void> takeJob(int taskId) async {
    await _send('POST', 'driver/tasks/$taskId/accept/', body: const {});
  }

  @override
  Future<List<ParcelReturn>> getParcelsToReturn() async => const [];

  @override
  Future<void> handInParcel(String id) async =>
      throw const ApiException(ApiErrorKind.validation, "Handing in a parcel isn't supported by this API");

  @override
  Future<CashSummary?> getCashSummary() async => null;

  @override
  Future<String> dailyReport(DateTime day) async => "Daily report isn't available from this server yet.";

  @override
  Future<void> sendLocation(LocationPing ping) async {
    await _send('POST', 'driver/location/',
        body: {'latitude': ping.lat, 'longitude': ping.lng, 'accuracy': ping.accuracyMeters});
  }

  @override
  Future<void> registerDevice(String pushToken, String platform) async {
    await _send('POST', 'driver/device-token/', body: {'token': pushToken, 'platform': platform});
  }

  @override
  Future<void> reportError(String message, String? stack) async {
    // No backend endpoint for crash reports yet; never throw from here.
  }

  // ---------- Phase 2: earnings / notifications / profile ----------

  @override
  Future<DriverStats> getEarningsSummary({String period = 'month'}) async {
    // Dashboard (wallet + today + counts) merged with period performance.
    final dash = await _send('GET', 'driver/dashboard/') as Map<String, dynamic>;
    var stats = DriverStats.fromDashboard(dash);
    final perf = await _send('GET', _q('driver/performance-metrics/', {'period': period}));
    if (perf is Map) stats = stats.withPerformance(perf.cast<String, dynamic>());
    return stats;
  }

  @override
  Future<List<Transaction>> getTransactions({String? type, DateTime? from, DateTime? to}) async {
    final j = await _send('GET', _q('driver/transactions/', {
      if (type != null) 'type': type,
      if (from != null) 'start_date': _ymd(from),
      if (to != null) 'end_date': _ymd(to),
    }));
    final list = (j is Map && j['transactions'] is List) ? j['transactions'] as List : const [];
    return list.map((e) => Transaction.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  @override
  Future<List<Settlement>> getSettlements({String? status}) async {
    final j = await _send('GET', _q('driver/settlements/', {if (status != null) 'status': status}));
    final list = (j is Map && j['settlements'] is List) ? j['settlements'] as List : const [];
    return list.map((e) => Settlement.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  @override
  Future<NotificationsPage> getNotifications({bool unreadOnly = false}) async {
    final j = await _send('GET', _q('driver/notifications/', {if (unreadOnly) 'unread': '1'}));
    return NotificationsPage.fromJson((j as Map).cast<String, dynamic>());
  }

  @override
  Future<int> markNotificationsRead({List<int>? ids}) async {
    final j = await _send('POST', 'driver/notifications/mark-read/',
        body: {if (ids != null) 'ids': ids});
    return (j is Map && j['marked_read'] is int) ? j['marked_read'] as int : (ids?.length ?? 0);
  }

  @override
  Future<DriverProfile> getProfile() async {
    final j = await _send('GET', 'driver/profile/') as Map<String, dynamic>;
    return DriverProfile.fromJson(j);
  }

  @override
  Future<DriverProfile> setAvailability(String availability) async {
    // The status endpoint returns a thin body; re-read the full profile.
    await _send('POST', 'driver/status/', body: {'availability': availability});
    return getProfile();
  }

  // ---------- Phase 3: COD reconcile / detail / hub batches / documents ----------

  @override
  Future<CodPending> getPendingCod() async {
    final j = await _send('GET', 'driver/cod/pending/');
    return CodPending.fromJson((j as Map).cast<String, dynamic>());
  }

  @override
  Future<CodSubmitResult> submitCod(int taskId,
      {String paymentMethod = 'cash', Map<String, String>? paymentSplit, String? notes}) async {
    final j = await _send('POST', 'driver/cod/submit/', body: {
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
    final j = await _send('POST', 'driver/cod/submit-bulk/', body: {
      'task_ids': taskIds,
      'payment_method': paymentMethod,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
    });
    return CodSubmitResult.bulk((j as Map).cast<String, dynamic>());
  }

  @override
  Future<CodSubmitResult> confirmElectronic({String? notes}) async {
    final j = await _send('POST', 'driver/cod/confirm-electronic/', body: {
      if (notes != null && notes.isNotEmpty) 'notes': notes,
    });
    return CodSubmitResult.confirm((j as Map).cast<String, dynamic>());
  }

  @override
  Future<Transaction> getTransaction(String code) async {
    final j = await _send('GET', 'driver/transactions/$code/');
    return Transaction.fromJson(_unwrap(j, 'transaction'));
  }

  @override
  Future<Settlement> getSettlement(String code) async {
    final j = await _send('GET', 'driver/settlements/$code/');
    return Settlement.fromJson(_unwrap(j, 'settlement'));
  }

  @override
  Future<List<HubBatch>> getHubBatches() async {
    final j = await _send('GET', 'driver/hub-batches/');
    final list = j is List ? j : (j is Map && j['batches'] is List ? j['batches'] as List : const []);
    return list.map((e) => HubBatch.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  @override
  Future<HubBatch> getHubBatch(int id) async {
    final j = await _send('GET', 'driver/hub-batches/$id/');
    return HubBatch.fromJson(_unwrap(j, 'batch'));
  }

  @override
  Future<void> acceptHubBatch(int id) async {
    await _send('POST', 'driver/hub-batches/$id/accept/', body: const {});
  }

  @override
  Future<String> updateHubBatchStatus(int id, String status) async {
    final j = await _send('POST', 'driver/hub-batches/$id/status/', body: {'status': status});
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
    final fields = <String, String>{
      'document_type': documentType,
      'document_no': documentNo,
      if (expiry != null && expiry.isNotEmpty) 'document_expiry_date': expiry,
    };
    final files = <String, String>{
      if (frontPath != null && frontPath.isNotEmpty) 'document_file': frontPath,
      if (backPath != null && backPath.isNotEmpty) 'document_file_back': backPath,
    };
    final j = await _sendMultipartFiles('driver/documents/upload/', fields: fields, files: files);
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
    final j = await _send('POST', 'driver/vehicles/', body: {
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
    final j = await _send('PATCH', 'driver/vehicles/$id/', body: {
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
    final j = await _sendMultipartFiles('driver/avatar/',
        fields: const {}, files: {'photo': photoPath});
    final url = (j is Map ? j['photo'] : null);
    return url is String ? url : '';
  }

  /// Detail endpoints may return the object bare or under a wrapper key.
  Map<String, dynamic> _unwrap(Object? j, String key) {
    if (j is Map) {
      final m = j.cast<String, dynamic>();
      final inner = m[key];
      if (inner is Map) return inner.cast<String, dynamic>();
      return m;
    }
    throw const ApiException(ApiErrorKind.server, 'Unexpected response');
  }

  // ---------- plumbing ----------

  /// Appends a query string to a path, encoding values. Empty → unchanged.
  String _q(String path, Map<String, String> params) {
    if (params.isEmpty) return path;
    final qs = params.entries
        .map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    return '$path?$qs';
  }

  String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Builds an [Order] from a mutating endpoint's response. Django returns the
  /// updated task either bare or under a `task` key; if neither is present we
  /// fetch the task detail so the returned Order is always accurate.
  Future<Order> _orderFrom(Object? j, String id) async {
    if (j is Map) {
      final m = j.cast<String, dynamic>();
      final task = m['task'];
      if (task is Map) return taskToOrder(task.cast<String, dynamic>());
      if (m['id'] != null && m['dl_task_status'] != null) return taskToOrder(m);
    }
    final detail = await _send('GET', 'driver/tasks/$id/');
    return taskToOrder((detail as Map).cast<String, dynamic>());
  }

  Future<Map<String, String>> _authHeaders(bool auth) async {
    final h = <String, String>{'Accept': 'application/json'};
    if (auth) {
      final s = await _session.load();
      if (s != null) h['Authorization'] = 'Token ${s.accessToken}';
    }
    return h;
  }

  Future<Object?> _send(String method, String path, {Object? body, bool auth = true}) async {
    final headers = await _authHeaders(auth);
    final uri = _base.resolve(path);
    http.Response res;
    try {
      if (method == 'GET') {
        Future<http.Response> load() => _client.get(uri, headers: headers).timeout(AppConfig.requestTimeout);
        try {
          res = await load();
        } on http.ClientException {
          res = await load(); // the kept-open connection had been closed: loading again is safe
        }
      } else if (method == 'PATCH') {
        headers['Content-Type'] = 'application/json';
        res = await _client
            .patch(uri, headers: headers, body: body == null ? null : jsonEncode(body))
            .timeout(AppConfig.requestTimeout);
      } else {
        headers['Content-Type'] = 'application/json';
        res = await _client
            .post(uri, headers: headers, body: body == null ? null : jsonEncode(body))
            .timeout(AppConfig.requestTimeout);
      }
    } on TimeoutException {
      throw const ApiException(ApiErrorKind.timeout, 'Request timed out');
    } on SocketException catch (e) {
      throw ApiException(ApiErrorKind.network, e.message);
    } on http.ClientException catch (e) {
      throw ApiException(ApiErrorKind.network, e.message);
    }
    return _decode(res, auth);
  }

  /// Multipart POST with any number of optional files, keyed by form field.
  Future<Object?> _sendMultipartFiles(String path,
      {required Map<String, String> fields, required Map<String, String> files}) async {
    final req = http.MultipartRequest('POST', _base.resolve(path));
    req.headers.addAll(await _authHeaders(true));
    req.fields.addAll(fields);
    for (final e in files.entries) {
      req.files.add(await uploadFile(e.key, e.value));
    }
    http.Response res;
    try {
      res = await http.Response.fromStream(await _client.send(req).timeout(AppConfig.uploadTimeout));
    } on TimeoutException {
      throw const ApiException(ApiErrorKind.timeout, 'Upload timed out');
    } on SocketException catch (e) {
      throw ApiException(ApiErrorKind.network, e.message);
    } on http.ClientException catch (e) {
      throw ApiException(ApiErrorKind.network, e.message);
    }
    return _decode(res, true);
  }

  Future<Object?> _decode(http.Response res, bool auth) async {
    Object? json;
    if (res.body.isNotEmpty) {
      try {
        json = jsonDecode(res.body);
      } catch (_) {
        json = null;
      }
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return json;
    if (res.statusCode == 401 && auth) {
      await _session.clear();
      final m = _message(json);
      onUnauthorized?.call(m != null && m.isNotEmpty ? m : null);
    }
    final msg = _message(json) ?? 'HTTP ${res.statusCode}';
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

  /// Pulls a human message out of a DRF error body: `message`/`error`/`detail`,
  /// or the first field error in a `{field: [msg]}` validation body.
  String? _message(Object? json) {
    if (json is Map) {
      for (final k in ['message', 'error', 'detail']) {
        final v = json[k];
        if (v is String && v.isNotEmpty) return v;
      }
      for (final v in json.values) {
        if (v is List && v.isNotEmpty && v.first is String) return v.first as String;
        if (v is String && v.isNotEmpty) return v;
      }
    }
    return null;
  }
}
