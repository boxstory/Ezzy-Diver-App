import 'package:intl/intl.dart';

import 'contact.dart';
import 'json_utils.dart';
import 'task_info.dart';

export 'task_info.dart';

/// The money the driver collects at the door, kept as lossless decimal strings
/// (QAR). [amount] is the single figure the driver asks for; [cod] is the
/// seller's cash-on-delivery money and [fee] is EZZY's delivery fee.
class Collect {
  final String amount;
  final String cod;
  final String fee;
  final String currency;
  const Collect({
    required this.amount,
    required this.cod,
    required this.fee,
    this.currency = 'QAR',
  });

  static Collect? fromJson(Object? j) {
    if (j is! Map) return null;
    return Collect(
      amount: money2(j['amount']),
      cod: money2(j['cod']),
      fee: money2(j['fee']),
      currency: jstr(j['currency'], 'QAR'),
    );
  }

  Map<String, dynamic> toJson() =>
      {'amount': amount, 'cod': cod, 'fee': fee, 'currency': currency};
}

/// Money the driver hands back to the customer (QAR), as a lossless string.
class Refund {
  final String amount;
  final String currency;
  const Refund({required this.amount, this.currency = 'QAR'});

  static Refund? fromJson(Object? j) {
    if (j is! Map) return null;
    return Refund(
      amount: money2(j['amount']),
      currency: jstr(j['currency'], 'QAR'),
    );
  }

  Map<String, dynamic> toJson() => {'amount': amount, 'currency': currency};
}

String? _str(Object? v) {
  if (v == null) return null;
  final s = v is String ? v : v.toString();
  return s.isEmpty ? null : s;
}

/// Structured address block (zone/street/building/...). zone/street/building
/// may arrive as numbers or strings; both are stored as strings.
class Place {
  final String? zone, street, building, unit, area, precision;
  final bool isCustomer;
  const Place({
    this.zone,
    this.street,
    this.building,
    this.unit,
    this.area,
    this.precision,
    this.isCustomer = false,
  });

  static Place? fromJson(Object? j) {
    if (j is! Map) return null;
    return Place(
      zone: _str(j['zone']),
      street: _str(j['street']),
      building: _str(j['building']),
      unit: _str(j['unit']),
      area: _str(j['area']),
      precision: _str(j['precision']),
      isCustomer: j['isCustomer'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'zone': zone,
        'street': street,
        'building': building,
        'unit': unit,
        'area': area,
        'precision': precision,
        'isCustomer': isCustomer,
      };
}

/// The pickup store: its name and office phone (E.164) when known.
class Store {
  final String name;
  final String? officePhone;
  const Store({required this.name, this.officePhone});

  static Store? fromJson(Object? j) {
    if (j is! Map) return null;
    return Store(
      name: _str(j['name']) ?? '',
      officePhone: _str(j['officePhone']),
    );
  }

  Map<String, dynamic> toJson() => {'name': name, 'officePhone': officePhone};
}

enum OrderStatus {
  pending('pending', 'Pending'),
  inProgress('in_progress', 'In Progress'),
  delivered('delivered', 'Delivered'),
  failed('failed', 'Failed'),
  postponed('postponed', 'Postponed');

  const OrderStatus(this.wire, this.label);

  /// Value sent to / received from the backend.
  final String wire;

  /// Text shown to the driver.
  final String label;

  static OrderStatus fromWire(String s) =>
      OrderStatus.values.firstWhere((e) => e.wire == s, orElse: () => OrderStatus.pending);

  bool get isActive => this == pending || this == inProgress || this == postponed;
  bool get isCompleted => this == delivered || this == failed;
}

class OrderItem {
  final String name;
  final int quantity;
  const OrderItem(this.name, this.quantity);

  factory OrderItem.fromJson(Map<String, dynamic> j) =>
      OrderItem(jstr(j['name']), jint(j['quantity']));
  Map<String, dynamic> toJson() => {'name': name, 'quantity': quantity};
}

/// A geographic point (gap 15).
class GeoPoint {
  final double lat;
  final double lng;
  const GeoPoint(this.lat, this.lng);

  static GeoPoint? fromJson(Object? j) {
    if (j is! Map) return null;
    final lat = j['lat'], lng = j['lng'];
    if (lat is! num || lng is! num) return null;
    // 0,0 is a pin nobody set, not a place in the sea off Africa.
    if (lat == 0 && lng == 0) return null;
    return GeoPoint(lat.toDouble(), lng.toDouble());
  }

  Map<String, dynamic> toJson() => {'lat': lat, 'lng': lng};
}

/// A time window. Real timestamps when the backend has them, otherwise a label.
class TimeWindow {
  final DateTime? start;
  final DateTime? end;
  final String? label;
  const TimeWindow({this.start, this.end, this.label});

  factory TimeWindow.fromJson(Object? j) {
    if (j is String) return TimeWindow(label: j);
    if (j is! Map) return const TimeWindow();
    return TimeWindow(
      start: _date(j['start']),
      end: _date(j['end']),
      label: j['label'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'start': start?.toUtc().toIso8601String(),
        'end': end?.toUtc().toIso8601String(),
        'label': label,
      };

  /// Human-readable text, in the phone's local time.
  String display() {
    if (start == null) return label ?? '-';
    final s = start!.toLocal();
    final now = DateTime.now();
    final sameDay = s.year == now.year && s.month == now.month && s.day == now.day;
    final day = sameDay ? '' : '${DateFormat('EEE, MMM d').format(s)} ';
    final e = end?.toLocal();
    // No slot was chosen: the server sends the whole day.
    if (s.hour == 0 && s.minute == 0 && e != null && e.hour == 23 && e.minute == 59) {
      return sameDay ? 'Today' : day.trim();
    }
    final t = DateFormat('h:mm a');
    return end == null ? '$day${t.format(s)}' : '$day${t.format(s)} - ${t.format(end!.toLocal())}';
  }
}

class Order {
  final String id;
  final String recipientName;
  final String? recipientPhone;
  final String address;
  final String city;
  final String zipCode;
  final GeoPoint? location;
  final TimeWindow deliveryWindow;
  final String pickupAddress;
  final String pickupCity;
  final String pickupZipCode;
  final GeoPoint? pickupLocation;
  final TimeWindow pickupWindow;
  final OrderStatus status;
  final List<OrderItem> items;
  final DateTime? completedAt;
  final String? failureReason;

  /// Cash-on-delivery amount for this order (QAR); null or 0 when not COD.
  final int? codAmount;

  /// What the driver collects at the door, as lossless decimal strings; null
  /// when this order collects nothing.
  final Collect? collect;

  /// Money handed back to the customer, when any.
  final Refund? refund;

  /// A free-text note for the driver about this order (gate code, etc.).
  final String? note;

  /// Payment method recorded at delivery (cash/pos/fawran), when known.
  final String? paymentMethod;

  /// A server URL once uploaded, or a local file path while waiting to upload.
  final String? proofOfDelivery;

  /// Server-side version, used to detect conflicting edits.
  final DateTime? updatedAt;

  /// True while a change is saved on the phone but not yet on the server (gap 11).
  final bool pendingSync;

  /// Structured address blocks and pickup store (server-derived, optional).
  final Place? dropoffPlace;
  final Place? pickupPlace;
  final Store? pickupStore;

  /// Call-log contact proof summary (server-derived, optional).
  final ContactSummary? contact;

  /// What the PWA card shows beyond the order itself; null on an older server.
  final TaskInfo? info;

  const Order({
    required this.id,
    required this.recipientName,
    this.recipientPhone,
    required this.address,
    required this.city,
    required this.zipCode,
    this.location,
    required this.deliveryWindow,
    required this.pickupAddress,
    required this.pickupCity,
    required this.pickupZipCode,
    this.pickupLocation,
    required this.pickupWindow,
    required this.status,
    required this.items,
    this.completedAt,
    this.failureReason,
    this.codAmount,
    this.collect,
    this.refund,
    this.note,
    this.paymentMethod,
    this.proofOfDelivery,
    this.updatedAt,
    this.pendingSync = false,
    this.dropoffPlace,
    this.pickupPlace,
    this.pickupStore,
    this.contact,
    this.info,
  });

  int get itemCount => items.fold(0, (sum, i) => sum + i.quantity);

  /// The number the seller and the PWA use; the task number when there is none.
  String get displayNumber => (info?.orderNumber ?? '').isEmpty ? id : info!.orderNumber;

  /// Given to this driver but not accepted yet (the PWA's Assigned tab).
  bool get needsAccept =>
      status.isActive && status != OrderStatus.inProgress && info?.taskStatus == 'assigned';

  /// The PWA's wording. Falls back to [status] while a change waits to sync,
  /// because the server's exact status is then out of date.
  String get statusLabel {
    if (pendingSync || status == OrderStatus.postponed) return status.label;
    return switch (info?.taskStatus) {
      'assigned' => 'Assigned',
      'accepted' => 'Accepted',
      'picked_up' => 'Picked Up',
      'start_ride' || 'in_transit' || 'out_for_delivery' => 'In Transit',
      'contacted' => 'Contacted',
      'non_reachable' => 'Non Reachable',
      'partial_delivery' => 'Partial Delivery',
      'returned_to_shipper' => 'Returned',
      _ => status.label,
    };
  }

  /// Drop-off as one line, without the blank parts.
  String get dropoffText => [address, city].where((s) => s.trim().isNotEmpty).join(', ');
  String get pickupText => [pickupAddress, pickupCity].where((s) => s.trim().isNotEmpty).join(', ');

  Order copyWith({
    TimeWindow? deliveryWindow,
    OrderStatus? status,
    DateTime? completedAt,
    String? failureReason,
    int? codAmount,
    Collect? collect,
    Refund? refund,
    String? note,
    String? paymentMethod,
    String? proofOfDelivery,
    bool? pendingSync,
    GeoPoint? location,
    Place? dropoffPlace,
    ContactSummary? contact,
    TaskInfo? info,
    bool clearCompletedAt = false,
  }) {
    return Order(
      id: id,
      recipientName: recipientName,
      recipientPhone: recipientPhone,
      address: address,
      city: city,
      zipCode: zipCode,
      location: location ?? this.location,
      deliveryWindow: deliveryWindow ?? this.deliveryWindow,
      pickupAddress: pickupAddress,
      pickupCity: pickupCity,
      pickupZipCode: pickupZipCode,
      pickupLocation: pickupLocation,
      pickupWindow: pickupWindow,
      status: status ?? this.status,
      items: items,
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
      failureReason: failureReason ?? this.failureReason,
      codAmount: codAmount ?? this.codAmount,
      collect: collect ?? this.collect,
      refund: refund ?? this.refund,
      note: note ?? this.note,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      proofOfDelivery: proofOfDelivery ?? this.proofOfDelivery,
      updatedAt: updatedAt,
      pendingSync: pendingSync ?? this.pendingSync,
      dropoffPlace: dropoffPlace ?? this.dropoffPlace,
      pickupPlace: pickupPlace,
      pickupStore: pickupStore,
      contact: contact ?? this.contact,
      info: info ?? this.info,
    );
  }

  /// Reads an order from the backend (gap 5). See docs/API.md for the format.
  factory Order.fromJson(Map<String, dynamic> j) {
    final drop = (j['dropoff'] as Map?)?.cast<String, dynamic>() ?? const {};
    final pick = (j['pickup'] as Map?)?.cast<String, dynamic>() ?? const {};
    final recipient = (j['recipient'] as Map?)?.cast<String, dynamic>() ?? const {};
    return Order(
      id: jstr(j['id']),
      recipientName: jstr(recipient['name']),
      recipientPhone: jstrOrNull(recipient['phone']),
      address: jstr(drop['address']),
      city: jstr(drop['city']),
      zipCode: jstr(drop['zip']),
      location: GeoPoint.fromJson(drop['location']),
      deliveryWindow: TimeWindow.fromJson(drop['window']),
      pickupAddress: jstr(pick['address']),
      pickupCity: jstr(pick['city']),
      pickupZipCode: jstr(pick['zip']),
      pickupLocation: GeoPoint.fromJson(pick['location']),
      pickupWindow: TimeWindow.fromJson(pick['window']),
      status: OrderStatus.fromWire(jstr(j['status'], 'pending')),
      // Skip any non-map item and coerce fields so one bad line item never
      // throws a TypeError that fails the whole orders page.
      items: jlist(j['items'])
          .whereType<Map>()
          .map((e) => OrderItem.fromJson(e.cast<String, dynamic>()))
          .toList(),
      completedAt: _date(j['completedAt']),
      failureReason: jstrOrNull(j['failureReason']),
      codAmount: jintOrNull(j['codAmount']),
      collect: Collect.fromJson(j['collect']),
      refund: Refund.fromJson(j['refund']),
      note: jstrOrNull(j['note']),
      paymentMethod: jstrOrNull(j['paymentMethod']),
      proofOfDelivery: jstrOrNull(j['proofUrl']),
      updatedAt: _date(j['updatedAt']),
      dropoffPlace: Place.fromJson(drop['place']),
      pickupPlace: Place.fromJson(pick['place']),
      pickupStore: Store.fromJson(pick['store']),
      contact: ContactSummary.fromJson(j['contact']),
      info: TaskInfo.fromJson(j['card']),
    );
  }

  /// Full, lossless form; fromJson(toJson()) gives back the same order (gap 6).
  Map<String, dynamic> toJson() => {
        'id': id,
        'recipient': {'name': recipientName, 'phone': recipientPhone},
        'dropoff': {
          'address': address,
          'city': city,
          'zip': zipCode,
          'location': location?.toJson(),
          'window': deliveryWindow.toJson(),
          'place': dropoffPlace?.toJson(),
        },
        'pickup': {
          'address': pickupAddress,
          'city': pickupCity,
          'zip': pickupZipCode,
          'location': pickupLocation?.toJson(),
          'window': pickupWindow.toJson(),
          'place': pickupPlace?.toJson(),
          'store': pickupStore?.toJson(),
        },
        'status': status.wire,
        'items': items.map((i) => i.toJson()).toList(),
        'completedAt': completedAt?.toUtc().toIso8601String(),
        'failureReason': failureReason,
        'codAmount': codAmount,
        'collect': collect?.toJson(),
        'refund': refund?.toJson(),
        'note': note,
        'paymentMethod': paymentMethod,
        'proofUrl': proofOfDelivery,
        'card': info?.toJson(),
        'updatedAt': updatedAt?.toUtc().toIso8601String(),
        'contact': contact?.toJson(),
      };
}

class User {
  final String id;
  final String name;
  final String email;
  final String role;
  final String? phone;
  const User({required this.id, required this.name, required this.email, required this.role, this.phone});

  factory User.fromJson(Map<String, dynamic> j) => User(
        id: j['id'] as String,
        name: (j['name'] ?? '') as String,
        email: (j['email'] ?? '') as String,
        role: (j['role'] ?? 'driver') as String,
        phone: j['phone'] as String?,
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'email': email, 'role': role, 'phone': phone};
}

/// What login returns (gap 2): who the driver is plus the tokens that prove it.
class AuthSession {
  final User user;
  final String accessToken;
  final String? refreshToken;
  final DateTime? expiresAt;
  const AuthSession({required this.user, required this.accessToken, this.refreshToken, this.expiresAt});

  bool get isExpired => expiresAt != null && DateTime.now().isAfter(expiresAt!);

  factory AuthSession.fromJson(Map<String, dynamic> j) => AuthSession(
        user: User.fromJson((j['user'] as Map).cast<String, dynamic>()),
        accessToken: j['accessToken'] as String,
        refreshToken: j['refreshToken'] as String?,
        expiresAt: _date(j['expiresAt']),
      );

  Map<String, dynamic> toJson() => {
        'user': user.toJson(),
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'expiresAt': expiresAt?.toUtc().toIso8601String(),
      };
}

/// One page of orders (gap 9).
class OrdersPage {
  final List<Order> orders;
  final String? nextCursor;
  const OrdersPage(this.orders, {this.nextCursor});
}

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;
