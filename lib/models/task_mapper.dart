import 'order.dart';

/// Maps a backend `DeliveryTask.dl_task_status` to the app's [OrderStatus].
/// See the spec's status table. Unknown/early states fall back to `pending`.
OrderStatus mapTaskStatus(String dl) {
  switch (dl) {
    case 'delivered':
      return OrderStatus.delivered;
    case 'failed':
    case 'rejected':
    case 'cancelled':
    case 'non_reachable':
      return OrderStatus.failed;
    case 'picked_up':
    case 'start_ride':
    case 'out_for_delivery':
    case 'in_transit':
    case 'contacted':
    case 'address_pending':
    case 'customer_confiration_pending':
    case 'customer_delaying':
    case 'dl_pending_payment':
      return OrderStatus.inProgress;
    case 'for_review':
    case 'pending':
    case 'assigned':
    case 'accepted':
    default:
      return OrderStatus.pending;
  }
}

/// Builds an [Order] from a Django `DeliveryTask` JSON map (either the list
/// serializer or the detail serializer). Missing fields degrade gracefully:
/// unknown geo/items/pickup become empty, so the UI never crashes on a lean
/// list payload.
Order taskToOrder(Map<String, dynamic> j) {
  String str(Object? v) => v?.toString() ?? '';
  // The list serializer flattens customer_*/cod_amount to the top level; the
  // detail serializer (returned by status/complete/detail endpoints) nests
  // them under `order`. Read top-level first, then fall back to `order`, so a
  // mutation response never blanks out the Order's name/address/COD.
  final order = j['order'] is Map ? (j['order'] as Map) : const {};
  Object? field(String key) => j[key] ?? order[key];
  final date = j['dl_task_date'];
  return Order(
    id: str(j['id']),
    recipientName: str(field('customer_name')),
    recipientPhone: field('customer_phone')?.toString(),
    address: str(field('customer_address')),
    city: '',
    zipCode: '',
    location: null,
    deliveryWindow: TimeWindow(label: date?.toString()),
    pickupAddress: '',
    pickupCity: '',
    pickupZipCode: '',
    pickupLocation: null,
    pickupWindow: const TimeWindow(),
    status: mapTaskStatus(str(j['dl_task_status'])),
    items: const [],
    codAmount: (field('cod_amount') as num?)?.toInt(),
    paymentMethod: field('payment_method') as String?,
    updatedAt: j['updated_at'] is String ? DateTime.tryParse(j['updated_at'] as String) : null,
  );
}
