import 'driver_work.dart';
import 'order.dart';

/// The PWA task list's search, filters and sort, applied on the phone.
class TaskFilter {
  final String query;

  /// all | doha (zones up to 50) | qatar (above 50), as the PWA splits them.
  final String area;
  final String? zone;

  /// Null for all; otherwise one of the values offered by the tab.
  final String? status;

  /// code | date | zone | status
  final String sort;
  const TaskFilter({this.query = '', this.area = 'all', this.zone, this.status, this.sort = 'code'});

  bool get isActive => query.trim().isNotEmpty || area != 'all' || zone != null || status != null;

  static const activeStatuses = {
    'accepted': 'Accepted',
    'picked_up': 'Picked Up',
    'in_transit': 'In Transit',
    'contacted': 'Contacted',
    'non_reachable': 'Non Reachable',
  };
  static const historyStatuses = {'delivered': 'Delivered', 'failed': 'Failed'};

  static int? _zoneOf(Order o) => int.tryParse(o.dropoffPlace?.zone ?? '');

  /// Every zone present in [orders], lowest first.
  static List<String> zonesIn(Iterable<Order> orders) {
    final zones = orders.map(_zoneOf).whereType<int>().toSet().toList()..sort();
    return [for (final z in zones) '$z'];
  }

  static String _group(Order o) {
    if (o.status == OrderStatus.delivered) return 'delivered';
    if (o.status == OrderStatus.failed) return 'failed';
    return switch (o.info?.taskStatus) {
      'start_ride' || 'in_transit' || 'out_for_delivery' => 'in_transit',
      final s? => s,
      null => o.status == OrderStatus.inProgress ? 'in_transit' : 'accepted',
    };
  }

  /// AOP067-1395-AB759 sorts on AB759: the PWA's "By Task #".
  static String _code(Order o) => o.id.substring(o.id.lastIndexOf('-') + 1);

  bool _matches(Order o) {
    final z = _zoneOf(o);
    if (area == 'doha' && (z == null || z > 50)) return false;
    if (area == 'qatar' && (z == null || z <= 50)) return false;
    if (zone != null && '$z' != zone) return false;
    if (status != null && _group(o) != status) return false;
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final text = [o.recipientName, o.displayNumber, o.id, o.info?.seller ?? ''].join(' ').toLowerCase();
    if (text.contains(q)) return true;
    final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.isNotEmpty && (o.recipientPhone ?? '').replaceAll(RegExp(r'[^0-9]'), '').contains(digits);
  }

  /// The parcels to bring back that the search finds. Only the search hides one:
  /// a parcel has no area, zone or status, and must not drop out of sight for that.
  List<ParcelReturn> applyToReturns(Iterable<ParcelReturn> parcels) {
    final q = query.trim().toLowerCase();
    return [
      for (final p in parcels)
        if ([p.recipient, p.displayNumber, p.id, p.seller].join(' ').toLowerCase().contains(q)) p,
    ];
  }

  List<Order> apply(Iterable<Order> orders) {
    final out = orders.where(_matches).toList();
    int byCode(Order a, Order b) {
      final c = _code(b).compareTo(_code(a));
      return c != 0 ? c : (b.info?.taskId ?? 0).compareTo(a.info?.taskId ?? 0);
    }

    int then(int first, Order a, Order b) => first != 0 ? first : byCode(a, b);
    final old = DateTime(2000);
    out.sort(switch (sort) {
      'date' => (a, b) => then((b.info?.date ?? old).compareTo(a.info?.date ?? old), a, b),
      'zone' => (a, b) => then((_zoneOf(a) ?? 999).compareTo(_zoneOf(b) ?? 999), a, b),
      'status' => (a, b) => then(a.statusLabel.compareTo(b.statusLabel), a, b),
      _ => byCode,
    });
    return out;
  }
}
