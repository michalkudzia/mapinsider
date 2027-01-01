import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:mapinsider/district_lookup.dart';
import 'package:mapinsider/mapinsider_cities.dart';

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
    final lookup = DistrictLookup.fromGeoJson(geoJson, cityName: 'Warszawa');

    expect(lookup.nameAt(0.5, 0.5), 'Wola');
    expect(lookup.nameAt(6, 1), 'Wola');
  });

  test('does not report a district for a point in a polygon hole or outside it', () {
    final lookup = DistrictLookup.fromGeoJson(geoJson, cityName: 'Warszawa');

    expect(lookup.nameAt(1.5, 1.5), isNull);
    expect(lookup.nameAt(3.5, 3.5), isNull);
  });

  test('recognizes Wola from the actual Warsaw districts asset', () async {
    final actualGeoJson = await rootBundle.loadString(
      'assets/cities/geojson/warszawa.geojson',
    );
    final lookup = DistrictLookup.fromGeoJson(actualGeoJson, cityName: 'Warszawa');

    expect(lookup.nameAt(20.9636, 52.2275), 'Wola');
  });

  test('discovers city GeoJSON from the shared geojson directory', () async {
    final cities = await discoverCitiesFromAssets();

    expect(
      cities.where((city) => city.geoJsonAsset != null).map((city) => city.geoJsonAsset),
      ['assets/cities/geojson/warszawa.geojson'],
    );
  });

  test('excludes the current city boundary from district names', () {
    final lookup = DistrictLookup.fromGeoJson(geoJson, cityName: 'Warszawa');

    expect(lookup.districtNames, ['Wola']);
  });

  test('uses the selected city name when skipping its boundary feature', () {
    final chicagoGeoJson = geoJson.replaceFirst('"name": "Warszawa"', '"name": "Chicago"');
    final lookup = DistrictLookup.fromGeoJson(chicagoGeoJson, cityName: 'Chicago');

    expect(lookup.districtNames, ['Wola']);
    expect(lookup.nameAt(3.5, 3.5), isNull);
  });
}
