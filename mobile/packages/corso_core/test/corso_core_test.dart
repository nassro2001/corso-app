import 'package:corso_core/corso_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('vehicle categories round-trip through their API value', () {
    for (final category in VehicleCategory.values) {
      expect(VehicleCategory.fromApi(category.apiValue), category);
    }
  });

  test('course statuses round-trip through their API value', () {
    for (final status in CourseStatus.values) {
      expect(CourseStatus.fromApi(status.apiValue), status);
    }
  });

  test('isHealthy is true only when the database is up', () async {
    final up = CorsoApiClient(
      baseUrl: 'http://api',
      httpClient: MockClient(
        (_) async => http.Response('{"status":"ok","database":"up"}', 200),
      ),
    );
    final down = CorsoApiClient(
      baseUrl: 'http://api',
      httpClient: MockClient(
        (_) async => http.Response('{"status":"ok","database":"down"}', 200),
      ),
    );
    expect(await up.isHealthy(), isTrue);
    expect(await down.isHealthy(), isFalse);
  });
}
