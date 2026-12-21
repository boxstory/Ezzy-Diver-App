import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/cod_pending.dart';
import 'package:ezzy_delivery/models/cod_submit_result.dart';
import 'package:ezzy_delivery/models/hub_batch.dart';
import 'package:ezzy_delivery/models/driver_vehicle.dart';
import 'package:ezzy_delivery/models/driver_document.dart';
import 'package:ezzy_delivery/models/transaction.dart';
import 'package:ezzy_delivery/models/settlement.dart';
import 'package:ezzy_delivery/models/driver_profile.dart';

void main() {
  test('CodPending parses tasks + totals, money verbatim', () {
    final p = CodPending.fromJson({
      'count': 2,
      'total_pending_cod': '320.50',
      'tasks': [
        {
          'task_id': 7, 'task_number': 'T7', 'order_number': 'ORD-7',
          'customer_name': 'Sara', 'cod_collected_amount': '120.50',
          'cod_collected_at': '2026-12-20T08:00:00Z',
        },
        {'task_id': 8, 'task_number': 'T8', 'cod_collected_amount': '200'},
      ],
    });
    expect(p.count, 2);
    expect(p.totalPendingCod, '320.50');
    expect(p.tasks.length, 2);
    expect(p.tasks.first.taskId, 7);
    expect(p.tasks.first.customerName, 'Sara');
    expect(p.tasks.first.codCollectedAmount, '120.50');
    expect(p.tasks.first.codCollectedAt, isNotNull);
    // Missing optionals degrade safely.
    expect(p.tasks[1].orderNumber, isNull);
    expect(p.tasks[1].codCollectedAt, isNull);
  });

  test('CodSubmitResult.single and .bulk map their shapes', () {
    final single = CodSubmitResult.single({
      'transaction_code': 'TXN-9', 'task_id': 7, 'task_number': 'T7',
      'cod_amount': '120.50', 'cod_in_hand': '200.00', 'submitted_at': '2026-12-20T09:00:00Z',
    });
    expect(single.transactionCode, 'TXN-9');
    expect(single.codAmount, '120.50');
    expect(single.codInHand, '200.00');
    expect(single.tasksSettled, 1);

    final bulk = CodSubmitResult.bulk({
      'transaction_code': 'TXN-10', 'submitted_amount': '320.50',
      'payment_method': 'cash', 'cod_in_hand_before': '320.50',
      'cod_in_hand_after': '0.00', 'tasks_settled': 2, 'submitted_at': '2026-12-20T09:05:00Z',
    });
    expect(bulk.transactionCode, 'TXN-10');
    expect(bulk.codAmount, '320.50');
    expect(bulk.codInHand, '0.00');
    expect(bulk.tasksSettled, 2);
  });

  test('HubBatch parses list item and detail orders', () {
    final b = HubBatch.fromJson({
      'id': 3, 'batch_number': 'B-3', 'status': 'assigned', 'order_count': 2,
      'driver_earnings': '45.00', 'pickup_location_title': 'Souq',
      'hub_warehouse_name': 'WH / Hub A', 'hub_warehouse_address': 'Doha',
      'notes': 'handle with care',
      'orders': [
        {'order_number': 'ORD-1', 'customer_name': 'Ali', 'customer_address': 'St 1', 'cod_amount': 120},
        {'order_number': 'ORD-2', 'customer_name': 'Mai'},
      ],
    });
    expect(b.id, 3);
    expect(b.batchNumber, 'B-3');
    expect(b.status, 'assigned');
    expect(b.orderCount, 2);
    expect(b.driverEarnings, '45.00');
    expect(b.hubWarehouseName, 'WH / Hub A');
    expect(b.notes, 'handle with care');
    expect(b.orders.length, 2);
    expect(b.orders.first.customerAddress, 'St 1');
    expect(b.orders.first.codAmount, '120');
    expect(b.orders[1].customerAddress, isNull);
  });

  test('DriverVehicle and DriverDocument parse __all__ shape', () {
    final v = DriverVehicle.fromJson({
      'id': 1, 'vehicle_type': 'bike', 'vehicle_no': 'QA-123',
      'vehicle_model': 'Honda', 'vehicle_color': 'red', 'vehicle_status': 'active',
      'vehicle_photo': '/media/v.jpg', 'vehicle_date': '2026-01-01',
    });
    expect(v.id, 1);
    expect(v.vehicleType, 'bike');
    expect(v.vehicleNo, 'QA-123');
    expect(v.vehicleStatus, 'active');

    final d = DriverDocument.fromJson({
      'id': 2, 'document_type': 'QID', 'document_no': '123',
      'document_issued_from': 'Qatar', 'document_expiry_date': '2027-05-01',
      'document_file': '/media/qid.jpg', 'document_file_back': '/media/qid_b.jpg',
    });
    expect(d.id, 2);
    expect(d.documentType, 'QID');
    expect(d.documentNo, '123');
    expect(d.expiryDate, isNotNull);
    expect(d.fileUrl, '/media/qid.jpg');
  });

  test('Transaction carries detail-only notes', () {
    final t = Transaction.fromJson({
      'transaction_code': 'TXN-1', 'transaction_type': 'earning', 'amount': '25',
      'notes': 'adjusted', 'cod_in_hand_after': '0',
    });
    expect(t.notes, 'adjusted');
  });

  test('Settlement detail carries charges, notes and nested transactions', () {
    final s = Settlement.fromJson({
      'settlement_code': 'STL-1', 'status': 'paid', 'status_display': 'Paid',
      'net_amount': '500', 'total_delivery_charges': '540', 'notes': 'weekly',
      'transactions': [
        {'transaction_code': 'TXN-1', 'transaction_type': 'earning', 'amount': '25'},
      ],
    });
    expect(s.totalDeliveryCharges, '540');
    expect(s.notes, 'weekly');
    expect(s.transactions.length, 1);
    expect(s.transactions.first.code, 'TXN-1');
    // A list item without the detail-only keys has empty extras.
    final listItem = Settlement.fromJson({
      'settlement_code': 'STL-2', 'status': 'pending', 'net_amount': '100',
    });
    expect(listItem.transactions, isEmpty);
    expect(listItem.notes, isNull);
  });

  test('DriverProfile parses nested vehicles and documents', () {
    final p = DriverProfile.fromJson({
      'driver_id': 1, 'driver_code': 'DRV1',
      'profile': {'first_name': 'Alex', 'last_name': 'Ray'},
      'driver_vehicle': [
        {'id': 1, 'vehicle_type': 'bike', 'vehicle_status': 'active'},
      ],
      'driver_document': [
        {'id': 1, 'document_type': 'QID', 'document_no': '1'},
        {'id': 2, 'document_type': 'Passport', 'document_no': '2'},
      ],
    });
    expect(p.vehicles.length, 1);
    expect(p.vehicles.first.vehicleType, 'bike');
    expect(p.documents.length, 2);
    expect(p.vehicleCount, 1);
    expect(p.documentCount, 2);
  });
}
