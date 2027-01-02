import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/app_notification.dart';
import '../models/cod_pending.dart';
import '../models/cod_submit_result.dart';
import '../models/contact.dart';
import '../models/driver_profile.dart';
import '../models/driver_stats.dart';
import '../models/driver_vehicle.dart';
import '../models/driver_work.dart';
import '../models/hub_batch.dart';
import '../models/json_utils.dart';
import '../models/order.dart';
import '../models/parsed_address.dart';
import '../models/settlement.dart';
import '../models/transaction.dart';
import 'api_exception.dart';
import 'api_service.dart';
import 'google_auth.dart';
import 'ezzy_api_service.dart';
import 'rest_api_service.dart';
import 'session_store.dart';

/// Joins the two driver APIs the Django backend serves under /api/v1/:
///
/// - the orders API (Bearer, [RestApiService]): list, start, deliver, fail,
///   postpone, edit location, daily report, GPS, push and crash reports;
/// - the wallet/profile API (DRF token, [EzzyApiService]): earnings, COD,
///   settlements, notifications, profile, documents and hub batches.
///
/// Signing in opens both sessions, and losing either one ends both.
class HybridApiService implements ApiService {
  HybridApiService({
    required String baseUrl,
    required SessionStore ordersSession,
    required SessionStore walletSession,
    http.Client? client,
  })  : _ordersSession = ordersSession,
        _walletSession = walletSession,
        _orders = RestApiService(baseUrl: baseUrl, session: ordersSession, client: client),
        _wallet = EzzyApiService(baseUrl: baseUrl, session: walletSession, client: client) {
    _orders.onUnauthorized = _sessionLost;
    _wallet.onUnauthorized = _sessionLost;
  }

  final SessionStore _ordersSession;
  final SessionStore _walletSession;
  final RestApiService _orders;
  final EzzyApiService _wallet;
  bool _signingOut = false;

  @override
  void Function(String? message)? onUnauthorized;

  @override
  bool get canEditProfile => _wallet.canEditProfile;

  // ---------- auth ----------

  void _sessionLost([String? message]) {
    if (_signingOut) return; // The driver is leaving anyway.
    unawaited(_clearSessions());
    onUnauthorized?.call(message);
  }

  Future<void> _clearSessions() => Future.wait([_ordersSession.clear(), _walletSession.clear()]);

  @override
  Future<AuthSession> login(String email, String password) =>
      _openBoth((api) => api.login(email, password));

  @override
  Future<AuthSession> loginWithGoogle(GoogleGrant grant) =>
      _openBoth((api) => api.loginWithGoogle(grant));

  Future<AuthSession> _openBoth(Future<AuthSession> Function(ApiService api) signIn) async {
    final session = await signIn(_orders);
    try {
      if (session.user.role != 'driver') {
        throw const ApiException(ApiErrorKind.forbidden, 'This account is not a driver account.');
      }
      await signIn(_wallet);
    } catch (_) {
      // Half a sign-in would leave part of the app broken: undo the first one.
      await _orders.logout();
      await _walletSession.clear();
      rethrow;
    }
    return session;
  }

  @override
  Future<void> logout() async {
    _signingOut = true;
    try {
      await Future.wait([_orders.logout(), _wallet.logout()]);
    } finally {
      _signingOut = false;
    }
  }

  // ---------- orders API ----------

  static final _oldId = RegExp(r'^\d+$');

  /// The orders API names an order by its task number (DLT-...). Changes saved
  /// offline by an older version hold the numeric task id, so look those up
  /// rather than lose an unsent delivery.
  Future<String> _number(String orderId) async =>
      _oldId.hasMatch(orderId) ? await _wallet.taskNumberFor(orderId) : orderId;

  @override
  Future<OrdersPage> getOrders({DateTime? from, DateTime? to, String? cursor, int limit = 50}) =>
      _orders.getOrders(from: from, to: to, cursor: cursor, limit: limit);

  @override
  Future<Order> updateOrderStatus(String orderId, OrderStatus status) async =>
      _orders.updateOrderStatus(await _number(orderId), status);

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
          double? lng}) async =>
      _orders.addProofOfDelivery(await _number(orderId), photo,
          receivedBy: receivedBy,
          otp: otp,
          codCollected: codCollected,
          collectedAmount: collectedAmount,
          paymentMethod: paymentMethod,
          paymentSplit: paymentSplit,
          paymentReference: paymentReference,
          feeUnpaidReason: feeUnpaidReason,
          refundPaid: refundPaid,
          refundAmount: refundAmount,
          signaturePath: signaturePath,
          lat: lat,
          lng: lng);

  @override
  Future<Order> addFailureReason(String orderId, String reason,
          {String? reasonCode, String? photoPath, double? lat, double? lng}) async =>
      _orders.addFailureReason(await _number(orderId), reason,
          reasonCode: reasonCode, photoPath: photoPath, lat: lat, lng: lng);

  @override
  Future<Order> logContactAttempts(String orderId, List<ContactAttempt> attempts,
          {required String outcome, required bool trackingUnavailable}) async =>
      _orders.logContactAttempts(await _number(orderId), attempts,
          outcome: outcome, trackingUnavailable: trackingUnavailable);

  @override
  Future<Order> postponeOrder(String orderId, DateTime when) async =>
      _orders.postponeOrder(await _number(orderId), when);

  @override
  Future<Order> editOrderLocation(String orderId,
          {double? lat, double? lng, String? zone, String? street, String? building, String? unit}) async =>
      _orders.editOrderLocation(await _number(orderId),
          lat: lat, lng: lng, zone: zone, street: street, building: building, unit: unit);

  @override
  Future<ParsedAddress> parseOrderAddress(String orderId, String text) async =>
      _orders.parseOrderAddress(await _number(orderId), text);

  @override
  Future<List<OpenJob>> getOpenJobs() => _orders.getOpenJobs();

  @override
  Future<void> takeJob(int taskId) => _wallet.takeJob(taskId);

  @override
  Future<List<ParcelReturn>> getParcelsToReturn() => _orders.getParcelsToReturn();

  @override
  Future<void> handInParcel(String id) => _orders.handInParcel(id);

  @override
  Future<CashSummary?> getCashSummary() => _orders.getCashSummary();

  @override
  Future<String> dailyReport(DateTime day) => _orders.dailyReport(day);

  @override
  Future<void> sendLocation(LocationPing ping) => _orders.sendLocation(ping);

  @override
  Future<void> registerDevice(String pushToken, String platform) =>
      _orders.registerDevice(pushToken, platform);

  @override
  Future<void> reportError(String message, String? stack) => _orders.reportError(message, stack);

  // ---------- wallet/profile API ----------

  @override
  Future<DriverStats> getEarningsSummary({String period = 'month'}) =>
      _wallet.getEarningsSummary(period: period);

  @override
  Future<List<Transaction>> getTransactions({String? type, DateTime? from, DateTime? to}) =>
      _wallet.getTransactions(type: type, from: from, to: to);

  @override
  Future<List<Settlement>> getSettlements({String? status}) => _wallet.getSettlements(status: status);

  @override
  Future<NotificationsPage> getNotifications({bool unreadOnly = false}) =>
      _wallet.getNotifications(unreadOnly: unreadOnly);

  @override
  Future<int> markNotificationsRead({List<int>? ids}) => _wallet.markNotificationsRead(ids: ids);

  @override
  Future<DriverProfile> getProfile() => _wallet.getProfile();

  @override
  Future<DriverProfile> setAvailability(String availability) => _wallet.setAvailability(availability);

  @override
  Future<CodPending> getPendingCod() async {
    // The wallet API lists the full amount collected, card part included.
    final pending = await _wallet.getPendingCod();
    if (pending.tasks.every((t) => t.cashAmount != null)) {
      return pending.cashOnly({
        // A cash job refunded in full holds 0.00 but stays open until handed in.
        for (final t in pending.tasks)
          if (t.needsHandin ?? aboveZero(t.cashAmount!)) t.taskId: t.cashAmount!,
      });
    }
    // An older server: ask the orders API what cash each job still holds.
    try {
      final handin = (await _orders.getCashSummary())?.handin;
      return handin == null ? pending : pending.cashOnly(handin);
    } on ApiException catch (_) {
      return pending;
    }
  }

  @override
  Future<CodSubmitResult> submitCod(int taskId,
          {String paymentMethod = 'cash', Map<String, String>? paymentSplit, String? notes}) =>
      _wallet.submitCod(taskId,
          paymentMethod: paymentMethod, paymentSplit: paymentSplit, notes: notes);

  @override
  Future<CodSubmitResult> submitCodBulk(List<int> taskIds,
          {String paymentMethod = 'cash', String? notes}) =>
      _wallet.submitCodBulk(taskIds, paymentMethod: paymentMethod, notes: notes);

  @override
  Future<CodSubmitResult> confirmElectronic({String? notes}) =>
      _wallet.confirmElectronic(notes: notes);

  @override
  Future<Transaction> getTransaction(String code) => _wallet.getTransaction(code);

  @override
  Future<Settlement> getSettlement(String code) => _wallet.getSettlement(code);

  @override
  Future<List<HubBatch>> getHubBatches() => _wallet.getHubBatches();

  @override
  Future<HubBatch> getHubBatch(int id) => _wallet.getHubBatch(id);

  @override
  Future<void> acceptHubBatch(int id) => _wallet.acceptHubBatch(id);

  @override
  Future<String> updateHubBatchStatus(int id, String status) =>
      _wallet.updateHubBatchStatus(id, status);

  @override
  Future<String> uploadDocument({
    required String documentType,
    required String documentNo,
    String? expiry,
    String? frontPath,
    String? backPath,
  }) =>
      _wallet.uploadDocument(
          documentType: documentType,
          documentNo: documentNo,
          expiry: expiry,
          frontPath: frontPath,
          backPath: backPath);

  @override
  Future<DriverVehicle> addVehicle({
    required String vehicleType,
    String? vehicleNo,
    String? vehicleModel,
    String? vehicleColor,
    String vehicleStatus = 'active',
  }) =>
      _wallet.addVehicle(
          vehicleType: vehicleType,
          vehicleNo: vehicleNo,
          vehicleModel: vehicleModel,
          vehicleColor: vehicleColor,
          vehicleStatus: vehicleStatus);

  @override
  Future<DriverVehicle> updateVehicle(
    int id, {
    String? vehicleType,
    String? vehicleNo,
    String? vehicleModel,
    String? vehicleColor,
    String? vehicleStatus,
  }) =>
      _wallet.updateVehicle(id,
          vehicleType: vehicleType,
          vehicleNo: vehicleNo,
          vehicleModel: vehicleModel,
          vehicleColor: vehicleColor,
          vehicleStatus: vehicleStatus);

  @override
  Future<String> uploadAvatar(String photoPath) => _wallet.uploadAvatar(photoPath);
}
