import 'dart:io';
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
import 'google_auth.dart';

/// The contract between the app and any backend. See docs/API.md.
///
/// Every method throws ApiException on failure.
abstract class ApiService {
  /// Called when the server says the session is no longer valid (gap 3). The
  /// server's own 401 message is passed when there is one (e.g. a switched-off
  /// account's "Your account can no longer use the app. Contact operations."),
  /// so the UI can show it verbatim; null when there is none.
  void Function(String? message)? onUnauthorized;

  /// Whether the server lets drivers edit vehicles and their profile photo.
  /// When false the UI hides those actions instead of letting them fail.
  bool get canEditProfile;

  Future<AuthSession> login(String email, String password);

  /// Signs in with what the website's Google login gave back to the app.
  Future<AuthSession> loginWithGoogle(GoogleGrant grant);

  /// Revokes the session on the server (gap 4). Must not throw when offline.
  Future<void> logout();

  /// Orders assigned to the signed-in driver (gap 9). The server decides
  /// which driver from the token, never from a parameter.
  Future<OrdersPage> getOrders({DateTime? from, DateTime? to, String? cursor, int limit = 50});

  Future<Order> updateOrderStatus(String orderId, OrderStatus status);

  /// Uploads the photo, then marks the order delivered (gap 7).
  /// [receivedBy] and [otp] are optional handover checks (gap B12).
  /// Money is recorded as 2-decimal-place strings (QAR), never floats:
  /// [collectedAmount] is what the driver actually took; [paymentMethod]
  /// (cash/pos/fawran/link) is required by the server when it is > 0. [paymentSplit]
  /// maps methods to the amounts that make up [collectedAmount]; its values
  /// must sum to [collectedAmount]. [paymentReference] accompanies pos/fawran/link,
  /// also as a part of a split.
  /// [feeUnpaidReason] (seller_pays/customer_refused) applies when the delivery
  /// fee was not collected. [refundPaid]/[refundAmount] record a refund handed
  /// to the customer. [signaturePath] is an optional signature image. [lat]/[lng]
  /// are a best-effort GPS fix captured at the door.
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
      double? lng});

  /// Marks the order failed with a free-text [reason]. [reasonCode] is one of
  /// the backend's reason codes; [photoPath] an optional evidence photo; [lat]/
  /// [lng] a best-effort GPS fix.
  Future<Order> addFailureReason(String orderId, String reason,
      {String? reasonCode, String? photoPath, double? lat, double? lng});

  /// Logs the driver's call attempts to the customer. Append-only: the server
  /// keeps every attempt it receives and sets the task status from [outcome]
  /// (`contacted` / `non_reachable`). [trackingUnavailable] says the phone could
  /// not read its call log. Returns the updated order.
  Future<Order> logContactAttempts(String orderId, List<ContactAttempt> attempts,
      {required String outcome, required bool trackingUnavailable});

  /// [when] is a real local date and time (gap 8).
  Future<Order> postponeOrder(String orderId, DateTime when);

  /// Driver corrects the drop-off pin and/or address. Only non-null fields are
  /// sent; the server marks the place precision `by_driver`.
  Future<Order> editOrderLocation(String orderId,
      {double? lat, double? lng, String? zone, String? street, String? building, String? unit});

  /// AI address-parse preview (nothing persisted). ONLINE-ONLY: never queued;
  /// throws ApiException when offline, rate-limited (429) or AI is down (503).
  Future<ParsedAddress> parseOrderAddress(String orderId, String text);

  /// Jobs nobody is on that this driver may take.
  Future<List<OpenJob>> getOpenJobs();

  /// Takes an open job by its numeric task id. Throws with the server's reason
  /// when it is refused (already taken, over the cash limit, ...).
  Future<void> takeJob(int taskId);

  /// Parcels the driver still holds and must bring back.
  Future<List<ParcelReturn>> getParcelsToReturn();

  /// Says the driver gave parcel [id] to the staff. It stays on his list until
  /// they scan it in.
  Future<void> handInParcel(String id);

  /// Collections since the last hand-in by payment method; null when the
  /// server has no such summary.
  Future<CashSummary?> getCashSummary();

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

  // ---------- Phase 3: COD reconcile / detail / hub batches / documents ----------

  /// Pending (collected-but-not-submitted) COD, with per-task breakdown.
  Future<CodPending> getPendingCod();

  /// Submits one task's collected COD to the office. Amount is decided by the
  /// server, never sent by the client. [paymentSplit] ({method: amount}) says
  /// which part was cash and which electronic; only the cash is deposited.
  Future<CodSubmitResult> submitCod(int taskId,
      {String paymentMethod = 'cash', Map<String, String>? paymentSplit, String? notes});

  /// Submits several tasks' COD in one settlement. [paymentMethod] excludes
  /// `pos` (bank/atm/fawran/cash only).
  Future<CodSubmitResult> submitCodBulk(List<int> taskIds,
      {String paymentMethod = 'cash', String? notes});

  /// With no cash to hand in, confirms the electronic payments since the last
  /// hand-in (recorded as a hand-in of 0.00). The server refuses while cash is
  /// still pending.
  Future<CodSubmitResult> confirmElectronic({String? notes});

  /// A single transaction with its detail-only [Transaction.notes].
  Future<Transaction> getTransaction(String code);

  /// A single settlement with its breakdown and nested transactions.
  Future<Settlement> getSettlement(String code);

  /// Hub pickup batches assigned to the driver.
  Future<List<HubBatch>> getHubBatches();

  /// One hub batch with its orders and notes.
  Future<HubBatch> getHubBatch(int id);

  /// Accepts an assigned hub batch (no-op body; only when status==assigned).
  Future<void> acceptHubBatch(int id);

  /// Advances a hub batch to the next [status]; returns the server's new status.
  Future<String> updateHubBatchStatus(int id, String status);

  /// Uploads (or updates) a driver document via multipart; returns the server's
  /// `action` (created|updated).
  Future<String> uploadDocument({
    required String documentType,
    required String documentNo,
    String? expiry,
    String? frontPath,
    String? backPath,
  });

  /// Registers a new vehicle for the signed-in driver; returns the created
  /// vehicle. [vehicleType] is one of the backend's VEHICLE_CHOICES values.
  Future<DriverVehicle> addVehicle({
    required String vehicleType,
    String? vehicleNo,
    String? vehicleModel,
    String? vehicleColor,
    String vehicleStatus = 'active',
  });

  /// Updates one of the driver's own vehicles by [id]; returns the updated
  /// vehicle. Only the given fields change.
  Future<DriverVehicle> updateVehicle(
    int id, {
    String? vehicleType,
    String? vehicleNo,
    String? vehicleModel,
    String? vehicleColor,
    String? vehicleStatus,
  });

  /// Uploads a new profile photo (avatar) from a local [photoPath] via
  /// multipart; returns the stored photo URL.
  Future<String> uploadAvatar(String photoPath);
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
