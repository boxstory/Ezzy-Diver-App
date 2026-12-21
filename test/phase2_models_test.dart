import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/driver_profile.dart';
import 'package:ezzy_delivery/models/transaction.dart';
import 'package:ezzy_delivery/models/settlement.dart';
import 'package:ezzy_delivery/models/driver_stats.dart';
import 'package:ezzy_delivery/models/app_notification.dart';

void main() {
  test('DriverProfile reads nested profile, rating, and list counts', () {
    final p = DriverProfile.fromJson({
      'driver_id': 5,
      'driver_code': 'DRV5',
      'driver_phone': '+97455',
      'driver_rating': 4.6,
      'driver_rating_count': 12,
      'driver_status': 'active',
      'driver_availability': 'available',
      'created_at': '2026-01-10T08:00:00Z',
      'profile': {'first_name': 'Alex', 'last_name': 'Ray', 'email': 'a@x.com'},
      'driver_vehicle': [{'id': 1}, {'id': 2}],
      'driver_document': [{'id': 1}],
    });
    expect(p.id, '5');
    expect(p.code, 'DRV5');
    expect(p.name, 'Alex Ray');
    expect(p.email, 'a@x.com');
    expect(p.rating, 4.6);
    expect(p.ratingCount, 12);
    expect(p.availability, 'available');
    expect(p.vehicleCount, 2);
    expect(p.documentCount, 1);
    expect(p.memberSince?.year, 2026);
  });

  test('DriverProfile degrades safely on a minimal payload', () {
    final p = DriverProfile.fromJson({'driver_id': 9});
    expect(p.id, '9');
    expect(p.name, 'Driver'); // fallback when no profile names
    expect(p.rating, 0.0);
    expect(p.vehicleCount, 0);
  });

  test('Transaction keeps money as a string and parses ids/dates', () {
    final t = Transaction.fromJson({
      'transaction_code': 'TXN1',
      'transaction_type': 'earning',
      'transaction_type_display': 'Earning',
      'amount': '12.50',
      'description': 'Delivery fee',
      'payment_method': 'cash',
      'reference_number': 'R1',
      'task_id': 7,
      'task_number': 'T7',
      'settlement_code': null,
      'cod_in_hand_after': '0.00',
      'wallet_balance_after': '100.00',
      'pending_earnings_after': '12.50',
      'created_at': '2026-12-19T10:00:00Z',
    });
    expect(t.code, 'TXN1');
    expect(t.amount, '12.50'); // string, no float
    expect(t.taskId, 7);
    expect(t.settlementCode, isNull);
    expect(t.createdAt?.month, 12);
  });

  test('Settlement parses dates and string money', () {
    final s = Settlement.fromJson({
      'settlement_code': 'STL1',
      'status': 'paid',
      'status_display': 'Paid',
      'period_start': '2026-12-01',
      'period_end': '2026-12-07',
      'total_deliveries': 20,
      'gross_earnings': '500.00',
      'deductions': '10.00',
      'bonuses': '25.00',
      'net_amount': '515.00',
      'payment_method': 'bank',
      'payment_reference': 'PR1',
      'created_at': '2026-12-08T09:00:00Z',
      'approved_at': null,
      'paid_at': '2026-12-09T09:00:00Z',
    });
    expect(s.code, 'STL1');
    expect(s.netAmount, '515.00');
    expect(s.totalDeliveries, 20);
    expect(s.periodStart?.day, 1);
    expect(s.approvedAt, isNull);
    expect(s.paidAt?.day, 9);
  });

  test('DriverStats merges dashboard then performance', () {
    final dash = DriverStats.fromDashboard({
      'driver': {'driver_name': 'Alex'},
      'wallet': {
        'cod_in_hand': '120.00',
        'available_credit': '880.00',
        'pending_earnings': '45.00',
        'wallet_usage_pct': 12.0,
        'is_wallet_warning': false,
        'is_wallet_blocked': false,
      },
      'today_stats': {'total': 8, 'completed': 5, 'in_progress': 1, 'pending': 2},
      'pending_cod_count': 3,
      'unread_notifications': 4,
    });
    expect(dash.driverName, 'Alex');
    expect(dash.codInHand, '120.00');
    expect(dash.todayTotal, 8);
    expect(dash.pendingCodCount, 3);
    expect(dash.unreadNotifications, 4);
    // performance defaults before merge
    expect(dash.successRate, 0.0);

    final merged = dash.withPerformance({
      'period': 'week',
      'total_deliveries': 30,
      'completed_deliveries': 28,
      'failed_deliveries': 2,
      'success_rate': 93.3,
      'customer_rating': 4.7,
      'rating_count': 15,
      'earnings_this_period': '300.00',
      'pending_settlement_amount': '50.00',
      'total_lifetime_earnings': '9000.00',
    });
    // dashboard fields preserved
    expect(merged.codInHand, '120.00');
    expect(merged.todayTotal, 8);
    // performance fields set
    expect(merged.period, 'week');
    expect(merged.totalDeliveries, 30);
    expect(merged.successRate, 93.3);
    expect(merged.totalLifetimeEarnings, '9000.00');
  });

  test('AppNotification + NotificationsPage parse the feed', () {
    final page = NotificationsPage.fromJson({
      'unread_count': 2,
      'notifications': [
        {
          'id': 1,
          'title': 'New task',
          'message': 'Task assigned',
          'notification_type': 'delivery_assigned',
          'related_task_id': 7,
          'is_read': false,
          'created_at': '2026-12-19T10:00:00Z',
          'read_at': null,
        },
        {'id': 2, 'title': 'COD', 'message': 'ok', 'notification_type': 'system', 'is_read': true},
      ],
    });
    expect(page.unreadCount, 2);
    expect(page.items.length, 2);
    expect(page.items.first.title, 'New task');
    expect(page.items.first.relatedTaskId, 7);
    expect(page.items.first.isRead, isFalse);
    expect(page.items[1].isRead, isTrue);
    expect(page.items[1].relatedTaskId, isNull);
  });
}
