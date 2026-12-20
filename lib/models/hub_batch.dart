import 'json_utils.dart';

/// A hub/warehouse batch from `GET driver/hub-batches/` (list) and
/// `GET driver/hub-batches/<id>/` (detail with [orders]).
/// Money fields are display strings.
class HubBatch {
  final int id;
  final String batchNumber;
  final String status;
  final int orderCount;
  final String driverEarnings;
  final String? pickupLocationTitle;
  final String? hubWarehouseName;
  final String? hubWarehouseAddress;
  final String? notes;
  final List<HubBatchOrder> orders;

  const HubBatch({
    required this.id,
    this.batchNumber = '',
    this.status = '',
    this.orderCount = 0,
    this.driverEarnings = '0',
    this.pickupLocationTitle,
    this.hubWarehouseName,
    this.hubWarehouseAddress,
    this.notes,
    this.orders = const [],
  });

  factory HubBatch.fromJson(Map<String, dynamic> j) => HubBatch(
        id: jint(j['id']),
        batchNumber: jstr(j['batch_number']),
        status: jstr(j['status']),
        orderCount: jint(j['order_count']),
        driverEarnings: jmoney(j['driver_earnings']),
        pickupLocationTitle: jstrOrNull(j['pickup_location_title']),
        hubWarehouseName: jstrOrNull(j['hub_warehouse_name']),
        hubWarehouseAddress: jstrOrNull(j['hub_warehouse_address']),
        notes: jstrOrNull(j['notes']),
        orders: jlist(j['orders'])
            .whereType<Map>()
            .map((e) => HubBatchOrder.fromJson(e.cast<String, dynamic>()))
            .toList(),
      );
}

/// An order inside a hub batch detail.
class HubBatchOrder {
  final String orderNumber;
  final String customerName;
  final String? customerAddress;
  final String? codAmount;

  const HubBatchOrder({
    this.orderNumber = '',
    this.customerName = '',
    this.customerAddress,
    this.codAmount,
  });

  factory HubBatchOrder.fromJson(Map<String, dynamic> j) => HubBatchOrder(
        orderNumber: jstr(j['order_number']),
        customerName: jstr(j['customer_name']),
        customerAddress: jstrOrNull(j['customer_address']),
        codAmount: jstrOrNull(j['cod_amount']),
      );
}
