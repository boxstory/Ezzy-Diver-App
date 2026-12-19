import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/config.dart';

void main() {
  test('override wins over env', () {
    expect(resolveBaseUrl('prod', 'http://x/api/v1/'), 'http://x/api/v1/');
  });

  test('dev env resolves to local backend', () {
    expect(resolveBaseUrl('dev', ''), 'http://localhost:8000/api/v1/');
  });

  test('mock env resolves to empty (mock mode)', () {
    expect(resolveBaseUrl('mock', ''), '');
  });

  test('unknown env falls back to empty (mock)', () {
    expect(resolveBaseUrl('whatever', ''), '');
  });
}
