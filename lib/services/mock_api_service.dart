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
import '../models/json_utils.dart';
import '../models/parsed_address.dart';
import '../models/driver_work.dart';
import 'api_exception.dart';
import 'api_service.dart';
import 'google_auth.dart';

/// In-memory backend for demos and tests. Used when API_BASE_URL is not set.
class MockApiService implements ApiService {
  /// Without [cashPending] the driver has no cash order: only the electronic payments
  /// settled at the door are left to confirm. [doorRefunds] are open refunds the next
  /// hand-in takes off; [feeCash] is cash held for a job that is not on the list.
  MockApiService({bool cashPending = true, String doorRefunds = '0.00', String feeCash = '0.00'})
      : _doorRefunds = doorRefunds,
        _feeCash = feeCash {
    if (cashPending) return;
    final open = {for (final t in _pendingCod) t['task_id']};
    _pendingCod.clear();
    _electronicItems.removeWhere((item) => open.contains(item['task_id']));
  }

  @override
  void Function(String? message)? onUnauthorized;

  final List<Order> _orders = _seed();

  Future<void> _delay(int ms) => Future.delayed(Duration(milliseconds: ms));

  int _index(String id) {
    final i = _orders.indexWhere((o) => o.id == id);
    if (i == -1) throw const ApiException(ApiErrorKind.notFound, 'Order not found');
    return i;
  }

  /// Last pings, so tests can check location sending.
  final List<LocationPing> pings = [];

  @override
  Future<void> sendLocation(LocationPing ping) async => pings.add(ping);

  @override
  Future<void> registerDevice(String pushToken, String platform) async {}

  @override
  Future<void> reportError(String message, String? stack) async {}

  @override
  bool get canEditProfile => true;

  @override
  Future<List<OpenJob>> getOpenJobs() async => const [];

  @override
  Future<void> takeJob(int taskId) async {}

  @override
  Future<List<ParcelReturn>> getParcelsToReturn() async => const [];

  @override
  Future<void> handInParcel(String id) async {}

  @override
  Future<CashSummary?> getCashSummary() async => null;

  @override
  Future<AuthSession> login(String email, String password) async {
    await _delay(600);
    if (email.trim().toLowerCase() == 'driver@3pl.com' && password == 'password123') {
      return AuthSession(
        user: const User(id: 'user-1', name: 'Alex Ray', email: 'driver@3pl.com', role: 'driver'),
        accessToken: 'mock-token',
        expiresAt: DateTime.now().add(const Duration(days: 7)),
      );
    }
    throw const ApiException(ApiErrorKind.unauthorized, 'Invalid email or password', statusCode: 401);
  }

  @override
  Future<AuthSession> loginWithGoogle(GoogleGrant grant) => login('driver@3pl.com', 'password123');

  @override
  Future<void> logout() async {}

  @override
  Future<OrdersPage> getOrders({DateTime? from, DateTime? to, String? cursor, int limit = 50}) async {
    await _delay(600);
    return OrdersPage(List.unmodifiable(_orders));
  }

  @override
  Future<Order> updateOrderStatus(String orderId, OrderStatus status) async {
    await _delay(300);
    final i = _index(orderId);
    _orders[i] = status.isCompleted
        ? _orders[i].copyWith(status: status, completedAt: DateTime.now())
        : _orders[i].copyWith(status: status, clearCompletedAt: true);
    return _orders[i];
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
    await _delay(500);
    final i = _index(orderId);
    _orders[i] = _orders[i].copyWith(
        proofOfDelivery: photo.path,
        status: OrderStatus.delivered,
        completedAt: DateTime.now(),
        paymentMethod: paymentMethod);
    return _orders[i];
  }

  @override
  Future<Order> addFailureReason(String orderId, String reason,
      {String? reasonCode, String? photoPath, double? lat, double? lng}) async {
    await _delay(300);
    final i = _index(orderId);
    _orders[i] = _orders[i].copyWith(
        failureReason: reason, status: OrderStatus.failed, completedAt: DateTime.now());
    return _orders[i];
  }

  @override
  Future<Order> logContactAttempts(String orderId, List<ContactAttempt> attempts,
      {required String outcome, required bool trackingUnavailable}) async {
    await _delay(300);
    final i = _index(orderId);
    DateTime? last;
    var longest = 0;
    for (final a in attempts) {
      if (last == null || a.startedAt.isAfter(last)) last = a.startedAt;
      if (a.durationSec > longest) longest = a.durationSec;
    }
    _orders[i] = _orders[i].copyWith(
        contact: ContactSummary(
            attempts: attempts.length,
            lastCallAt: last,
            longestDurationSec: longest,
            outcome: outcome,
            trackingUnavailable: trackingUnavailable));
    return _orders[i];
  }

  @override
  Future<Order> postponeOrder(String orderId, DateTime when) async {
    await _delay(300);
    final i = _index(orderId);
    _orders[i] = _orders[i].copyWith(
      deliveryWindow: TimeWindow(start: when),
      status: OrderStatus.postponed,
    );
    return _orders[i];
  }

  @override
  Future<Order> editOrderLocation(String orderId,
      {double? lat, double? lng, String? zone, String? street, String? building, String? unit}) async {
    await _delay(300);
    final i = _index(orderId);
    final cur = _orders[i].dropoffPlace;
    _orders[i] = _orders[i].copyWith(
      location: (lat != null && lng != null) ? GeoPoint(lat, lng) : null,
      dropoffPlace: Place(
        zone: zone ?? cur?.zone,
        street: street ?? cur?.street,
        building: building ?? cur?.building,
        unit: unit ?? cur?.unit,
        area: cur?.area,
        precision: 'by_driver',
        isCustomer: cur?.isCustomer ?? true,
      ),
    );
    return _orders[i];
  }

  @override
  Future<ParsedAddress> parseOrderAddress(String orderId, String text) async {
    await _delay(300);
    String? pick(String key) => RegExp('$key\\s*(\\d+)', caseSensitive: false).firstMatch(text)?.group(1);
    return ParsedAddress(zone: pick('zone'), building: pick('building'), unit: pick('unit'), confidence: 0.8);
  }

  @override
  Future<String> dailyReport(DateTime day) async {
    await _delay(400);
    return localSummary(_orders.where((o) => o.status.isCompleted).toList());
  }

  // ---------- Phase 2 demo data ----------

  String _availability = 'available';
  final List<AppNotification> _notifs = _seedNotifs();

  @override
  Future<DriverStats> getEarningsSummary({String period = 'month'}) async {
    await _delay(400);
    return DriverStats.fromDashboard({
      'driver': {'driver_name': 'Alex Ray'},
      'wallet': {
        'cod_in_hand': '320',
        'available_credit': '680',
        'pending_earnings': '145',
        'wallet_usage_pct': 32.0,
        'is_wallet_warning': false,
        'is_wallet_blocked': false,
      },
      'today_stats': {'total': 6, 'completed': 4, 'in_progress': 1, 'pending': 1},
      'pending_cod_count': 2,
      'unread_notifications': _notifs.where((n) => !n.isRead).length,
    }).withPerformance({
      'period': period,
      'total_deliveries': 42,
      'completed_deliveries': 39,
      'failed_deliveries': 3,
      'success_rate': 92.9,
      'customer_rating': 4.7,
      'rating_count': 28,
      'earnings_this_period': '1240',
      'pending_settlement_amount': '145',
      'total_lifetime_earnings': '18650',
    });
  }

  @override
  Future<List<Transaction>> getTransactions({String? type, DateTime? from, DateTime? to}) async {
    await _delay(400);
    final now = DateTime.now();
    // The list has no statement, as on the server.
    Transaction handIn(Map<String, dynamic> j) => Transaction.fromJson({...j, 'statement': null});
    return [
      for (final j in _handIns.skip(1).toList().reversed) handIn(j),
      Transaction.fromJson({
        'transaction_code': 'TXN-1001', 'transaction_type': 'earning',
        'transaction_type_display': 'Delivery Earning', 'amount': '25',
        'description': 'Delivery #ORD-007', 'payment_method': 'cash', 'task_number': 'T7',
        'created_at': now.subtract(const Duration(hours: 2)).toIso8601String(),
      }),
      Transaction.fromJson({
        'transaction_code': 'TXN-1000', 'transaction_type': 'bonus',
        'transaction_type_display': 'Bonus', 'amount': '50', 'description': 'Weekend bonus',
        'created_at': now.subtract(const Duration(days: 1)).toIso8601String(),
      }),
      handIn(_handIns.first),
    ];
  }

  @override
  Future<List<Settlement>> getSettlements({String? status}) async {
    await _delay(400);
    return [
      Settlement.fromJson({
        'settlement_code': 'STL-2026-12-01', 'status': 'paid', 'status_display': 'Paid',
        'period_start': '2026-12-01', 'period_end': '2026-12-07', 'total_deliveries': 38,
        'gross_earnings': '950', 'deductions': '20', 'bonuses': '100', 'net_amount': '1030',
        'payment_method': 'bank', 'paid_at': '2026-12-09T09:00:00Z',
      }),
    ];
  }

  @override
  Future<NotificationsPage> getNotifications({bool unreadOnly = false}) async {
    await _delay(300);
    final items = unreadOnly ? _notifs.where((n) => !n.isRead).toList() : List.of(_notifs);
    return NotificationsPage(items, unreadCount: _notifs.where((n) => !n.isRead).length);
  }

  @override
  Future<int> markNotificationsRead({List<int>? ids}) async {
    await _delay(200);
    var n = 0;
    for (var i = 0; i < _notifs.length; i++) {
      final hit = ids == null || ids.contains(_notifs[i].id);
      if (hit && !_notifs[i].isRead) {
        _notifs[i] = _notifs[i].copyWith(isRead: true, readAt: DateTime.now());
        n++;
      }
    }
    return n;
  }

  // Mutable so addVehicle/updateVehicle reflect in subsequent getProfile calls.
  final List<Map<String, dynamic>> _vehicles = [
    {
      'id': 1, 'vehicle_type': 'Motorcycle', 'vehicle_no': 'QA-12345',
      'vehicle_model': 'Honda PCX', 'vehicle_color': 'Red',
      'vehicle_status': 'active', 'vehicle_date': '2026-01-10',
    },
  ];
  int _nextVehicleId = 2;
  String? _photoUrl;

  @override
  Future<DriverProfile> getProfile() async {
    await _delay(300);
    return DriverProfile.fromJson({
      'driver_id': 1, 'driver_code': 'DRV1', 'driver_phone': '+97455500001',
      'driver_rating': 4.7, 'driver_rating_count': 28, 'driver_status': 'active',
      if (_photoUrl != null) 'driver_photo': _photoUrl,
      'driver_availability': _availability, 'created_at': '2026-01-10T08:00:00Z',
      'profile': {'first_name': 'Alex', 'last_name': 'Ray', 'email': 'driver@3pl.com'},
      'driver_vehicle': _vehicles.map((v) => Map<String, dynamic>.from(v)).toList(),
      'driver_document': [
        {
          'id': 1, 'document_type': 'QID', 'document_no': '28912345678',
          'document_issued_from': 'Qatar', 'document_expiry_date': '2027-06-30',
        },
        {
          'id': 2, 'document_type': 'Driving License', 'document_no': 'DL-99887',
          'document_issued_from': 'Qatar', 'document_expiry_date': '2028-03-15',
        },
      ],
    });
  }

  @override
  Future<DriverProfile> setAvailability(String availability) async {
    await _delay(200);
    _availability = availability;
    return getProfile();
  }

  // ---------- Phase 3 demo data ----------

  final List<Map<String, dynamic>> _pendingCod = [
    {
      'task_id': 7, 'task_number': 'T7', 'order_number': 'ORD-007',
      'customer_name': 'Michael Davis', 'cod_collected_amount': '120.00',
      'cod_collected_at': '2026-12-20T08:10:00Z',
      'payment_method': 'split', 'cash_amount': '100.00', 'collected_total': '120.00',
      'needs_handin': true,
      'legs': [
        {'method': 'pos', 'amount': '20.00', 'reference': ''},
      ],
    },
    {
      'task_id': 9, 'task_number': 'T9', 'order_number': 'ORD-009',
      'customer_name': 'Sara Hassan', 'cod_collected_amount': '200.50',
      'cod_collected_at': '2026-12-20T09:25:00Z',
      'payment_method': 'cash', 'cash_amount': '200.50', 'collected_total': '200.50', 'legs': [],
      'needs_handin': true,
    },
  ];

  /// Electronic money the next hand-in closes: the card part of T7, and a job
  /// paid by Fawran at the door (settled there, so not pending).
  final List<Map<String, dynamic>> _electronicItems = [
    {
      'task_id': 11, 'task_number': 'T11', 'order_number': 'ORD-011',
      'customer_name': 'Layla Noor', 'collected_at': '2026-12-20T10:05:00Z',
      'legs': [
        {'method': 'fawran', 'amount': '75.00', 'reference': 'FW-011'},
      ],
    },
    {
      'task_id': 7, 'task_number': 'T7', 'order_number': 'ORD-007',
      'customer_name': 'Michael Davis', 'collected_at': '2026-12-20T08:10:00Z',
      'legs': [
        {'method': 'pos', 'amount': '20.00', 'reference': ''},
      ],
    },
  ];

  final List<Map<String, dynamic>> _hubBatches = [
    {
      'id': 1, 'batch_number': 'HB-2026-001', 'status': 'assigned', 'order_count': 3,
      'driver_earnings': '45.00', 'pickup_location_title': 'Souq Waqif Hub',
      'hub_warehouse_name': 'Central Warehouse', 'hub_warehouse_address': 'Industrial Area, Doha',
      'notes': 'Fragile parcels on top shelf.',
      'orders': [
        {'order_number': 'ORD-101', 'customer_name': 'Ahmed Ali', 'customer_address': 'West Bay, Doha', 'cod_amount': 150},
        {'order_number': 'ORD-102', 'customer_name': 'Layla Noor', 'customer_address': 'Al Sadd, Doha', 'cod_amount': 0},
        {'order_number': 'ORD-103', 'customer_name': 'Omar Yousef', 'customer_address': 'Lusail', 'cod_amount': 90},
      ],
    },
    {
      'id': 2, 'batch_number': 'HB-2026-002', 'status': 'accepted', 'order_count': 2,
      'driver_earnings': '30.00', 'pickup_location_title': 'Airport Hub',
      'hub_warehouse_name': 'East Depot', 'hub_warehouse_address': 'Ras Bufontas',
      'notes': '',
      'orders': [
        {'order_number': 'ORD-201', 'customer_name': 'Noor Khan', 'customer_address': 'Msheireb', 'cod_amount': 0},
        {'order_number': 'ORD-202', 'customer_name': 'Fatima Said', 'customer_address': 'Al Wakrah', 'cod_amount': 75},
      ],
    },
  ];

  static const _hubFlow = ['assigned', 'accepted', 'in_progress', 'arrived', 'collected', 'at_hub'];

  String _doorRefunds;
  final String _feeCash;

  /// Cash still held: the card part of a job is not the driver's to hand in.
  String _totalPendingCod() {
    final held = sumMoney([_feeCash, ..._pendingCod.map((t) => t['cash_amount'] as String)]);
    final net = subtractMoney(held, _doorRefunds);
    return aboveZero(net) ? net : '0.00';
  }

  /// COD hand-ins, oldest first: one from before, then those made in this session.
  late final List<Map<String, dynamic>> _handIns = [
    _handIn(
      'TXN-0998',
      at: DateTime.now().subtract(const Duration(days: 3)),
      cash: '430.00',
      cashItems: [
        {
          'task_id': 5, 'task_number': 'T5', 'order_number': 'ORD-005',
          'customer_name': 'Omar Yousef', 'collected_at': '2026-12-17T09:40:00Z', 'amount': '250.00',
        },
        {
          'task_id': 4, 'task_number': 'T4', 'order_number': 'ORD-004',
          'customer_name': 'Noor Khan', 'collected_at': null, 'amount': '200.00',
        },
      ],
      electronicItems: [
        {
          'task_id': 3, 'task_number': 'T3', 'order_number': 'ORD-003',
          'customer_name': 'Fatima Said', 'collected_at': '2026-12-17T08:15:00Z',
          'legs': [
            {'method': 'fawran', 'amount': '120.00', 'reference': 'FW-003'},
            {'method': 'pos', 'amount': '60.00', 'reference': ''},
          ],
        },
      ],
    ),
  ];

  /// A hand-in as the server's transaction detail sends it.
  Map<String, dynamic> _handIn(
    String code, {
    required DateTime at,
    required String cash,
    required List<Map<String, dynamic>> cashItems,
    required List<Map<String, dynamic>> electronicItems,
    String paymentMethod = 'cash',
    String? notes,
  }) {
    final totals = _totalsOf(electronicItems);
    return {
      'transaction_code': code, 'transaction_type': 'cod_deposit',
      'transaction_type_display': 'COD Deposit to Admin', 'amount': cash,
      'description': cashItems.isEmpty
          ? 'Electronic payments confirmed, no cash handed in'
          : 'COD handed in for ${cashItems.length} order(s)',
      'payment_method': paymentMethod, 'notes': notes,
      'cod_in_hand_after': _totalPendingCod(), 'wallet_balance_after': '680',
      'pending_earnings_after': '145', 'created_at': at.toIso8601String(),
      'statement': {
        'cash': cash,
        'cash_items': cashItems,
        'cash_adjustment':
            subtractMoney(cash, sumMoney(cashItems.map((i) => i['amount'] as String))),
        'electronic_totals': totals,
        'electronic_items': electronicItems,
        'total': sumMoney([cash, ...totals.values]),
      },
    };
  }

  /// One order of [_pendingCod] as a line of a statement.
  static Map<String, dynamic> _cashItem(Map<String, dynamic> task, String amount) => {
        for (final key in const ['task_id', 'task_number', 'order_number', 'customer_name'])
          key: task[key],
        'collected_at': task['cod_collected_at'],
        'amount': amount,
      };

  /// What a hand-in of [cash] deposits. It closes the open refunds.
  String _deposit(String cash) {
    final net = subtractMoney(cash, _doorRefunds);
    _doorRefunds = '0.00';
    return net;
  }

  Map<String, String> _electronicTotals() => _totalsOf(_electronicItems);

  static Map<String, String> _totalsOf(List<Map<String, dynamic>> items) => {
        for (final key in const ['fawran', 'link', 'card', 'bank', 'atm'])
          key: sumMoney([
            for (final item in items)
              for (final leg in item['legs'] as List)
                if (leg['method'] == (key == 'card' ? 'pos' : key)) leg['amount'] as String,
          ]),
      };

  @override
  Future<CodPending> getPendingCod() async {
    await _delay(300);
    return CodPending.fromJson({
      'count': _pendingCod.length,
      'total_pending_cod': _totalPendingCod(),
      'door_refunds': _doorRefunds,
      'tasks': List.of(_pendingCod),
      'electronic_items': List.of(_electronicItems),
      'electronic_totals': _electronicTotals(),
    });
  }

  @override
  Future<CodSubmitResult> submitCod(int taskId,
      {String paymentMethod = 'cash', Map<String, String>? paymentSplit, String? notes}) async {
    await _delay(400);
    final i = _pendingCod.indexWhere((t) => t['task_id'] == taskId);
    if (i == -1) throw const ApiException(ApiErrorKind.notFound, 'Task not pending');
    final task = _pendingCod.removeAt(i);
    var cash = task['cash_amount'] as String;
    var legs = task['legs'] as List;
    if (paymentSplit != null && paymentSplit.isNotEmpty) {
      cash = sumMoney([paymentSplit['cash'] ?? '0']);
      legs = [
        for (final MapEntry(:key, :value) in paymentSplit.entries)
          if (key != 'cash')
            {'method': key == 'card' ? 'pos' : key, 'amount': sumMoney([value]), 'reference': ''},
      ];
      _electronicItems
        ..removeWhere((item) => item['task_id'] == taskId)
        ..add({..._cashItem(task, cash)..remove('amount'), 'legs': legs});
    }
    final totals = _electronicTotals();
    final deposit = _deposit(cash);
    _handIns.add(_handIn('TXN-COD-$taskId',
        at: DateTime.now(),
        cash: deposit,
        cashItems: [if (aboveZero(cash)) _cashItem(task, cash)],
        electronicItems: List.of(_electronicItems),
        paymentMethod: paymentMethod,
        notes: notes));
    _electronicItems.clear();
    return CodSubmitResult.single({
      'cash_submitted': deposit,
      'legs': legs,
      'electronic_totals': totals,
      'transaction_code': 'TXN-COD-$taskId',
      'task_id': taskId,
      'task_number': task['task_number'],
      'cod_amount': task['cod_collected_amount'],
      'cod_in_hand': _totalPendingCod(),
      'submitted_at': DateTime.now().toIso8601String(),
    });
  }

  @override
  Future<CodSubmitResult> submitCodBulk(List<int> taskIds,
      {String paymentMethod = 'cash', String? notes}) async {
    await _delay(500);
    final settled = <Map<String, dynamic>>[];
    for (final id in taskIds) {
      final i = _pendingCod.indexWhere((t) => t['task_id'] == id);
      if (i != -1) settled.add(_pendingCod.removeAt(i));
    }
    // Nothing handed in closes nothing.
    final totals = settled.isEmpty ? <String, String>{} : _electronicTotals();
    final code = 'TXN-COD-BULK-${DateTime.now().millisecondsSinceEpoch}';
    var deposit = '0.00';
    if (settled.isNotEmpty) {
      deposit = _deposit(sumMoney(settled.map((t) => t['cash_amount'] as String)));
      _handIns.add(_handIn(code,
          at: DateTime.now(),
          cash: deposit,
          cashItems: [
            for (final t in settled)
              if (aboveZero(t['cash_amount'] as String)) _cashItem(t, t['cash_amount'] as String),
          ],
          electronicItems: List.of(_electronicItems),
          paymentMethod: paymentMethod,
          notes: notes));
      _electronicItems.clear();
    }
    return CodSubmitResult.bulk({
      'transaction_code': code,
      'submitted_amount': sumMoney(settled.map((t) => t['cod_collected_amount'] as String)),
      'cash_submitted': deposit,
      'electronic_totals': totals,
      'payment_method': paymentMethod,
      'cod_in_hand_after': _totalPendingCod(),
      'tasks_settled': settled.length,
      'submitted_at': DateTime.now().toIso8601String(),
    });
  }

  @override
  Future<CodSubmitResult> confirmElectronic({String? notes}) async {
    await _delay(400);
    if (sumMoney([_doorRefunds]) != '0.00') {
      throw ApiException(ApiErrorKind.validation,
          'A refund paid at the door ($_doorRefunds QAR) is still open. '
          'It is settled with your next cash hand-in.',
          statusCode: 400);
    }
    if (_totalPendingCod() != '0.00') {
      throw ApiException(ApiErrorKind.validation,
          'You still hold ${_totalPendingCod()} QAR in cash. Submit the cash; '
          'that also confirms your electronic payments.',
          statusCode: 400);
    }
    if (_electronicItems.isEmpty) {
      throw const ApiException(ApiErrorKind.validation,
          'There is no electronic money to confirm since your last hand-in.',
          statusCode: 400);
    }
    final totals = _electronicTotals();
    final code = 'TXN-COD-CONFIRM-${DateTime.now().millisecondsSinceEpoch}';
    _handIns.add(_handIn(code,
        at: DateTime.now(),
        cash: '0.00',
        cashItems: [],
        electronicItems: List.of(_electronicItems),
        paymentMethod: '',
        notes: notes));
    _electronicItems.clear();
    return CodSubmitResult.confirm({
      'transaction_code': code,
      'cash_submitted': '0.00',
      'electronic_totals': totals,
      'submitted_at': DateTime.now().toIso8601String(),
    });
  }

  @override
  Future<Transaction> getTransaction(String code) async {
    await _delay(300);
    for (final j in _handIns) {
      if (j['transaction_code'] == code) return Transaction.fromJson(j);
    }
    return Transaction.fromJson({
      'transaction_code': code, 'transaction_type': 'earning',
      'transaction_type_display': 'Delivery Earning', 'amount': '25',
      'description': 'Delivery #ORD-007', 'payment_method': 'cash', 'task_number': 'T7',
      'notes': 'Auto-credited on delivery confirmation.',
      'cod_in_hand_after': '320', 'wallet_balance_after': '680', 'pending_earnings_after': '145',
      'created_at': DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
    });
  }

  @override
  Future<Settlement> getSettlement(String code) async {
    await _delay(300);
    return Settlement.fromJson({
      'settlement_code': code, 'status': 'paid', 'status_display': 'Paid',
      'period_start': '2026-12-01', 'period_end': '2026-12-07', 'total_deliveries': 38,
      'gross_earnings': '950', 'deductions': '20', 'bonuses': '100', 'net_amount': '1030',
      'total_delivery_charges': '990', 'payment_method': 'bank',
      'notes': 'Weekly settlement.', 'paid_at': '2026-12-09T09:00:00Z',
      'transactions': [
        {'transaction_code': 'TXN-1001', 'transaction_type': 'earning',
         'transaction_type_display': 'Delivery Earning', 'amount': '25', 'description': 'ORD-007',
         'created_at': '2026-12-02T10:00:00Z'},
        {'transaction_code': 'TXN-1000', 'transaction_type': 'bonus',
         'transaction_type_display': 'Bonus', 'amount': '50', 'description': 'Weekend bonus',
         'created_at': '2026-12-03T10:00:00Z'},
      ],
    });
  }

  @override
  Future<List<HubBatch>> getHubBatches() async {
    await _delay(400);
    return _hubBatches.map((b) => HubBatch.fromJson(b)).toList();
  }

  @override
  Future<HubBatch> getHubBatch(int id) async {
    await _delay(300);
    final b = _hubBatches.firstWhere((b) => b['id'] == id,
        orElse: () => throw const ApiException(ApiErrorKind.notFound, 'Batch not found'));
    return HubBatch.fromJson(b);
  }

  @override
  Future<void> acceptHubBatch(int id) async {
    await _delay(300);
    final b = _hubBatches.firstWhere((b) => b['id'] == id,
        orElse: () => throw const ApiException(ApiErrorKind.notFound, 'Batch not found'));
    if (b['status'] != 'assigned') {
      throw const ApiException(ApiErrorKind.validation, 'Batch is not awaiting acceptance');
    }
    b['status'] = 'accepted';
  }

  @override
  Future<String> updateHubBatchStatus(int id, String status) async {
    await _delay(300);
    final b = _hubBatches.firstWhere((b) => b['id'] == id,
        orElse: () => throw const ApiException(ApiErrorKind.notFound, 'Batch not found'));
    if (!_hubFlow.contains(status)) {
      throw const ApiException(ApiErrorKind.validation, 'Unknown status');
    }
    b['status'] = status;
    return status;
  }

  @override
  Future<String> uploadDocument({
    required String documentType,
    required String documentNo,
    String? expiry,
    String? frontPath,
    String? backPath,
  }) async {
    await _delay(500);
    return 'created';
  }

  @override
  Future<DriverVehicle> addVehicle({
    required String vehicleType,
    String? vehicleNo,
    String? vehicleModel,
    String? vehicleColor,
    String vehicleStatus = 'active',
  }) async {
    await _delay(400);
    final row = <String, dynamic>{
      'id': _nextVehicleId++,
      'vehicle_type': vehicleType,
      if (vehicleNo != null) 'vehicle_no': vehicleNo,
      if (vehicleModel != null) 'vehicle_model': vehicleModel,
      if (vehicleColor != null) 'vehicle_color': vehicleColor,
      'vehicle_status': vehicleStatus,
    };
    _vehicles.add(row);
    return DriverVehicle.fromJson(Map<String, dynamic>.from(row));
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
    await _delay(400);
    final i = _vehicles.indexWhere((v) => v['id'] == id);
    if (i == -1) throw const ApiException(ApiErrorKind.notFound, 'Vehicle not found');
    final row = _vehicles[i];
    if (vehicleType != null) row['vehicle_type'] = vehicleType;
    if (vehicleNo != null) row['vehicle_no'] = vehicleNo;
    if (vehicleModel != null) row['vehicle_model'] = vehicleModel;
    if (vehicleColor != null) row['vehicle_color'] = vehicleColor;
    if (vehicleStatus != null) row['vehicle_status'] = vehicleStatus;
    return DriverVehicle.fromJson(Map<String, dynamic>.from(row));
  }

  @override
  Future<String> uploadAvatar(String photoPath) async {
    await _delay(400);
    _photoUrl = 'https://mock.local/media/${photoPath.split(RegExp(r'[\\/]')).last}';
    return _photoUrl!;
  }

  static List<AppNotification> _seedNotifs() {
    final now = DateTime.now();
    return [
      AppNotification.fromJson({
        'id': 3, 'title': 'New task assigned', 'message': 'Order ORD-002 is ready for pickup',
        'notification_type': 'delivery_assigned', 'related_task_id': 2, 'is_read': false,
        'created_at': now.subtract(const Duration(minutes: 20)).toIso8601String(),
      }),
      AppNotification.fromJson({
        'id': 2, 'title': 'COD reminder', 'message': 'You have 2 COD orders to settle',
        'notification_type': 'cod_collected', 'is_read': false,
        'created_at': now.subtract(const Duration(hours: 5)).toIso8601String(),
      }),
      AppNotification.fromJson({
        'id': 1, 'title': 'Settlement paid', 'message': 'Your weekly settlement has been paid',
        'notification_type': 'earnings_settled', 'is_read': true,
        'created_at': now.subtract(const Duration(days: 2)).toIso8601String(),
      }),
    ];
  }

  static List<Order> _seed() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    TimeWindow w(int h1, int h2) =>
        TimeWindow(start: today.add(Duration(hours: h1)), end: today.add(Duration(hours: h2)));
    Order o(String id, String name, String phone, String addr, String city, String zip, TimeWindow win,
            String pAddr, TimeWindow pWin, OrderStatus s, List<OrderItem> items,
            {DateTime? done, String? reason, String? proof}) =>
        Order(
          id: id, recipientName: name, recipientPhone: phone, address: addr, city: city, zipCode: zip,
          deliveryWindow: win, pickupAddress: pAddr, pickupCity: city, pickupZipCode: zip,
          pickupWindow: pWin, status: s, items: items,
          completedAt: done, failureReason: reason, proofOfDelivery: proof,
        );
    const y = TimeWindow(label: 'Yesterday');
    return [
      o('ORD-001', 'John Doe', '+15550000001', '123 Maple Street', 'Springfield', '12345', w(10, 12),
          '100 Main St', w(8, 9), OrderStatus.pending,
          const [OrderItem('Large Box', 1), OrderItem('Small Envelope', 2)]),
      o('ORD-002', 'Jane Smith', '+15550000002', '456 Oak Avenue', 'Springfield', '12345', w(11, 13),
          '200 Commerce Way', w(9, 10), OrderStatus.pending, const [OrderItem('Medium Parcel', 3)]),
      o('ORD-003', 'Peter Jones', '+15550000003', '789 Pine Lane', 'Shelbyville', '54321', w(13, 15),
          '300 Industrial Park', w(11, 12), OrderStatus.inProgress, const [OrderItem('Electronics Kit', 1)]),
      o('ORD-004', 'Mary Williams', '+15550000004', '101 Birch Road', 'Springfield', '12345', w(14, 16),
          '100 Main St', w(12, 13), OrderStatus.pending, const [OrderItem('Clothing Bag', 1)]),
      o('ORD-005', 'David Brown', '+15550000005', '212 Cedar Blvd', 'Shelbyville', '54321', w(9, 11),
          '300 Industrial Park', w(7, 8), OrderStatus.delivered, const [OrderItem('Document Tube', 1)],
          done: now.subtract(const Duration(days: 1)), proof: 'https://i.imgur.com/k8S43dG.jpeg'),
      o('ORD-006', 'Susan Miller', '+15550000006', '333 Elm Street', 'Springfield', '12345', y,
          '200 Commerce Way', y, OrderStatus.failed, const [OrderItem('Fragile Vase', 1)],
          done: now.subtract(const Duration(days: 2)),
          reason: 'Recipient was not home to sign for the package. No safe place to leave it.'),
      o('ORD-007', 'Michael Davis', '+15550000007', '444 Spruce Way', 'Springfield', '12345', y,
          '100 Main St', y, OrderStatus.delivered, const [OrderItem('Book Set', 1)],
          done: now.subtract(const Duration(days: 1))),
    ];
  }
}

/// Plain summary used by the mock and as an offline fallback.
String localSummary(List<Order> c) {
  if (c.isEmpty) return 'No completed orders found to generate a report.';
  final ok = c.where((o) => o.status == OrderStatus.delivered).length;
  final failed = c.where((o) => o.status == OrderStatus.failed).toList();
  final b = StringBuffer()
    ..writeln('Deliveries attempted: ${c.length}')
    ..writeln('Successful: $ok')
    ..writeln('Failed: ${failed.length}');
  for (final o in failed) {
    b.writeln('  - ${o.displayNumber}: ${o.failureReason ?? "no reason given"}');
  }
  b.writeln('\nGreat work today!');
  return b.toString();
}
