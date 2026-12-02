import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:mapinsider_flutter_app/district_lookup.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const geoJson = '''
{
  "type": "FeatureCollection",
  "features": [
    {
      "type": "Feature",
      "properties": {"name": "Warszawa"},
      "geometry": {
        "type": "Polygon",
        "coordinates": [[[-2, -2], [4, -2], [4, 4], [-2, 4], [-2, -2]]]
      }
    },
    {
      "type": "Feature",
      "properties": {"name": "Wola"},
      "geometry": {
        "type": "MultiPolygon",
        "coordinates": [
          [
            [[0, 0], [3, 0], [3, 3], [0, 3], [0, 0]],
            [[1, 1], [2, 1], [2, 2], [1, 2], [1, 1]]
          ],
          [
            [[5, 0], [7, 0], [7, 2], [5, 2], [5, 0]]
          ]
        ]
      }
    }
  ]
}
''';

  test('finds a district in a multipolygon and skips the city boundary feature', () {
    final lookup = DistrictLookup.fromGeoJson(geoJson);

    expect(lookup.nameAt(0.5, 0.5), 'Wola');
    expect(lookup.nameAt(6, 1), 'Wola');
  });

  test('does not report a district for a point in a polygon hole or outside it', () {
    final lookup = DistrictLookup.fromGeoJson(geoJson);

    expect(lookup.nameAt(1.5, 1.5), isNull);
    expect(lookup.nameAt(3.5, 3.5), isNull);
  });

  test('recognizes Wola from the actual Warsaw districts asset', () async {
    final actualGeoJson = await rootBundle.loadString(
      'assets/Warszawa/warszawa-dzielnice.geojson',
    );
    final lookup = DistrictLookup.fromGeoJson(actualGeoJson);

    expect(lookup.nameAt(20.9636, 52.2275), 'Wola');
  });
}
