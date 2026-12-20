import 'dart:io';
import '../models/order.dart';
import '../models/driver_profile.dart';
import '../models/transaction.dart';
import '../models/settlement.dart';
import '../models/driver_stats.dart';
import '../models/app_notification.dart';

/// The contract between the app and any backend. See docs/API.md.
///
/// Every method throws ApiException on failure.
abstract class ApiService {
  /// Called when the server says the session is no longer valid (gap 3).
  void Function()? onUnauthorized;

  Future<AuthSession> login(String email, String password);

  /// Revokes the session on the server (gap 4). Must not throw when offline.
  Future<void> logout();

  /// Orders assigned to the signed-in driver (gap 9). The server decides
  /// which driver from the token, never from a parameter.
  Future<OrdersPage> getOrders({DateTime? from, DateTime? to, String? cursor, int limit = 50});

  Future<Order> updateOrderStatus(String orderId, OrderStatus status);

  /// Uploads the photo, then marks the order delivered (gap 7).
  /// [receivedBy] and [otp] are optional handover checks (gap B12).
  /// For COD orders the backend requires [codCollected] with [codAmountCollected]
  /// and a [paymentMethod] (cash/pos/fawran).
  Future<Order> addProofOfDelivery(String orderId, File photo,
      {String? receivedBy,
      String? otp,
      bool codCollected = false,
      int? codAmountCollected,
      String? paymentMethod});

  Future<Order> addFailureReason(String orderId, String reason);

  /// [when] is a real local date and time (gap 8).
  Future<Order> postponeOrder(String orderId, DateTime when);

  /// End-of-day summary written by the server (gap 14).
  Future<String> dailyReport(DateTime day);

  /// Driver's current position while on duty (gap B4).
  Future<void> sendLocation(LocationPing ping);

  /// Registers this phone for push notifications (gap B6).
  Future<void> registerDevice(String pushToken, String platform);

  /// Crash and error reports from the field (gap B13). Must never throw.
  Future<void> reportError(String message, String? stack);

  // ---------- Phase 2: earnings / notifications / profile ----------

  /// Earnings summary = dashboard (wallet + today) merged with
  /// performance-metrics for [period] (week | month | all).
  Future<DriverStats> getEarningsSummary({String period = 'month'});

  /// Wallet transactions, newest first. Optional server filters.
  Future<List<Transaction>> getTransactions({String? type, DateTime? from, DateTime? to});

  /// Settlement periods, newest first. Optional [status] filter.
  Future<List<Settlement>> getSettlements({String? status});

  /// In-app notification feed + unread count.
  Future<NotificationsPage> getNotifications({bool unreadOnly = false});

  /// Marks [ids] read, or all unread when [ids] is null. Returns the count marked.
  Future<int> markNotificationsRead({List<int>? ids});

  /// The signed-in driver's profile/identity.
  Future<DriverProfile> getProfile();

  /// Sets driver availability (offline/available/on_delivery/on_break/returning)
  /// and returns the refreshed profile.
  Future<DriverProfile> setAvailability(String availability);
}

class LocationPing {
  final double lat;
  final double lng;
  final double accuracyMeters;
  final DateTime at;
  const LocationPing(this.lat, this.lng, this.accuracyMeters, this.at);

  Map<String, dynamic> toJson() =>
      {'lat': lat, 'lng': lng, 'accuracy': accuracyMeters, 'at': at.toUtc().toIso8601String()};
}
