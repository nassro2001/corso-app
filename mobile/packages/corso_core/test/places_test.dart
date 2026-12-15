import 'package:corso_core/corso_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final places = FakePlaceSearch();

  test('search ignores accents and case', () async {
    final found = await places.search('ADJAME');
    expect(found.map((p) => p.name), ["Marché d'Adjamé"]);
  });

  test('search also matches the area', () async {
    final found = await places.search('port-bouet');
    expect(found, hasLength(4));
  });

  test('empty search returns nothing', () async {
    expect(await places.search('  '), isEmpty);
  });

  test('labels in French format', () {
    final port = places.byId('port')!;
    // Zone 4 → Port de Vridi : distance estimée depuis les coordonnées.
    expect(port.kmLabel, '~6 km');
    expect(port.minutesLabel, '~18 min');
  });

  test('distance follows the real pickup, like the offers', () {
    final port = places.byId('port')!;
    const elsewhere = LatLng(5.36, -4.0);
    final moved = port.from(elsewhere);
    expect(
      moved.km,
      (estimateRoadKm(elsewhere, port.position!) * 10).round() / 10,
    );
    expect(moved.km, isNot(port.km));
  });

  test('saved places carry the customer label', () {
    expect(places.saved.first.label, 'Entrepôt Yopougon');
  });
}
