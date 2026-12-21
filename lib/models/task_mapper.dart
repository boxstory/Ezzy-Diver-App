import 'order.dart';
import 'json_utils.dart';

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

  // Build the money the driver collects at the door. `cod_amount` is the
  // seller's COD, `delivery_fee` is EZZY's fee, `total_collectable` (when the
  // backend supplies it) is the single figure to ask for; otherwise sum the
  // two in minor units so there is no float drift. Null when nothing is due.
  final codRaw = field('cod_amount');
  final totalRaw = field('total_collectable');
  Collect? collect;
  if (codRaw != null || totalRaw != null) {
    final cod = money2(codRaw);
    final fee = field('delivery_fee') != null ? money2(field('delivery_fee')) : '0.00';
    final amount = totalRaw != null ? money2(totalRaw) : sumMoney([cod, fee]);
    // Only a positive collectable is a COD: a Django DecimalField(default=0)
    // serializes non-COD orders as `cod_amount: "0.00"`, and a non-null Collect
    // there would seed the proof amount to 0 and make the order undeliverable.
    if (amount != '0.00') collect = Collect(amount: amount, cod: cod, fee: fee);
  }
  final refundRaw = field('refund_amount');
  final refund = refundRaw == null ? null : Refund(amount: money2(refundRaw));

  return Order(
    id: str(j['id']),
    recipientName: str(field('customer_name')),
    recipientPhone: field('customer_phone')?.toString(),
    address: str(field('customer_address')),
    city: str(field('customer_city')),
    zipCode: str(field('customer_zone')),
    location: null,
    deliveryWindow: TimeWindow(label: date?.toString()),
    pickupAddress: '',
    pickupCity: '',
    pickupZipCode: '',
    pickupLocation: null,
    pickupWindow: const TimeWindow(),
    status: mapTaskStatus(str(j['dl_task_status'])),
    items: const [],
    codAmount: jintOrNull(field('cod_amount')),
    collect: collect,
    refund: refund,
    note: field('office_note') as String? ?? field('notes') as String?,
    paymentMethod: field('payment_method') as String?,
    updatedAt: j['updated_at'] is String ? DateTime.tryParse(j['updated_at'] as String) : null,
  );
}
