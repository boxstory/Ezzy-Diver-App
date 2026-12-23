import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/order.dart';

Map<String, dynamic> _base() => {
      'id': 'o1',
      'recipient': {'name': 'Ali', 'phone': '+97455000000'},
      'dropoff': {
        'address': 'Zone 74',
        'city': 'Doha',
        'zip': '',
        'window': {'label': 'ASAP'},
      },
      'pickup': {
        'address': 'Store',
        'city': 'Doha',
        'zip': '',
        'window': {'label': 'ASAP'},
      },
      'status': 'pending',
      'items': [
        {'name': 'Box', 'quantity': 1}
      ],
    };

Map<String, dynamic> _withPlace() {
  final j = _base();
  (j['dropoff'] as Map)['place'] = {
    'zone': 74, // number on the wire
    'street': '12',
    'building': 5, // number on the wire
    'unit': 'A3',
    'area': 'Al Sadd',
    'precision': 'by_staff',
    'isCustomer': true,
  };
  (j['pickup'] as Map)['place'] = {
    'zone': '30',
    'street': null,
    'building': null,
    'unit': null,
    'area': null,
    'precision': null,
    'isCustomer': false,
  };
  (j['pickup'] as Map)['store'] = {
    'name': 'Cafe X',
    'officePhone': '+97450092863',
  };
  return j;
}

void main() {
  test('a pin at 0,0 counts as no pin', () {
    expect(GeoPoint.fromJson({'lat': 0.0, 'lng': 0.0}), isNull);
    expect(GeoPoint.fromJson({'lat': 25.26, 'lng': 51.5})!.lat, 25.26);
  });

  test('parses place and store, tolerating numeric zone/building', () {
    final o = Order.fromJson(_withPlace());
    expect(o.dropoffPlace!.zone, '74');
    expect(o.dropoffPlace!.building, '5');
    expect(o.dropoffPlace!.precision, 'by_staff');
    expect(o.dropoffPlace!.isCustomer, true);
    expect(o.pickupPlace!.zone, '30');
    expect(o.pickupPlace!.isCustomer, false);
    expect(o.pickupStore!.name, 'Cafe X');
    expect(o.pickupStore!.officePhone, '+97450092863');
  });

  test('toJson/fromJson round-trip preserves place and store', () {
    final o = Order.fromJson(_withPlace());
    final r = Order.fromJson(o.toJson());
    expect(r.dropoffPlace!.zone, '74');
    expect(r.dropoffPlace!.precision, 'by_staff');
    expect(r.dropoffPlace!.area, 'Al Sadd');
    expect(r.pickupPlace!.zone, '30');
    expect(r.pickupStore!.officePhone, '+97450092863');
  });

  test('copyWith keeps place and store', () {
    final o = Order.fromJson(_withPlace()).copyWith(status: OrderStatus.delivered);
    expect(o.dropoffPlace!.zone, '74');
    expect(o.pickupStore!.name, 'Cafe X');
  });

  test('missing blocks yield null without throwing', () {
    final o = Order.fromJson(_base());
    expect(o.dropoffPlace, null);
    expect(o.pickupPlace, null);
    expect(o.pickupStore, null);
    final r = Order.fromJson(o.toJson());
    expect(r.dropoffPlace, null);
    expect(r.pickupStore, null);
  });

  test('non-map blocks are ignored', () {
    final j = _base();
    (j['dropoff'] as Map)['place'] = 'oops';
    (j['pickup'] as Map)['store'] = 5;
    final o = Order.fromJson(j);
    expect(o.dropoffPlace, null);
    expect(o.pickupStore, null);
  });
}
