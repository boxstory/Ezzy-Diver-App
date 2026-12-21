import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/parsed_address.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';

void main() {
  test('mock parseOrderAddress extracts zone and building', () async {
    final p = await MockApiService().parseOrderAddress('x', 'zone 74 building 43');
    expect(p.zone, '74');
    expect(p.building, '43');
    expect(p.confidence, isNotNull);
  });

  test('ParsedAddress.fromJson maps all fields', () {
    final p = ParsedAddress.fromJson(
        {'zone': '74', 'building': '43', 'area': 'West Bay', 'confidence': 0.82});
    expect(p.zone, '74');
    expect(p.building, '43');
    expect(p.area, 'West Bay');
    expect(p.confidence, 0.82);
    expect(p.street, isNull);
  });

  test('ParsedAddress.fromJson tolerates numeric parts and empty map', () {
    expect(ParsedAddress.fromJson({'zone': 74}).zone, '74');
    final e = ParsedAddress.fromJson({});
    expect(e.zone, isNull);
    expect(e.street, isNull);
    expect(e.building, isNull);
    expect(e.unit, isNull);
    expect(e.area, isNull);
    expect(e.confidence, isNull);
  });
}
