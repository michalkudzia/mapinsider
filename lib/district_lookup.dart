import 'dart:convert';

final class DistrictLookup {
  DistrictLookup.fromGeoJson(String geoJson, {this.cityName = 'Warszawa'}) : _districts = _parseGeoJson(geoJson);

  static const unknownAnswer = 'Nie wiem';

  final List<_District> _districts;
  final String cityName;

  List<String> get districtNames =>
      _districts.where((district) => district.name != cityName).map((district) => district.name).toList(growable: false);

  String? nameAt(double longitude, double latitude) {
    for (final district in _districts) {
      if (district.name == cityName) continue;
      if (district.polygons.any((polygon) => _contains(polygon, longitude, latitude))) {
        return district.name;
      }
    }
    return null;
  }

  static List<_District> _parseGeoJson(String geoJson) {
    final decoded = jsonDecode(geoJson);
    if (decoded is! Map<String, dynamic> || decoded['type'] != 'FeatureCollection') {
      throw const FormatException('Plik GeoJSON musi zawierać FeatureCollection.');
    }

    final features = decoded['features'];
    if (features is! List<dynamic>) {
      throw const FormatException('FeatureCollection musi zawierać tablicę features.');
    }

    return features.map((feature) {
      if (feature is! Map<String, dynamic>) {
        throw const FormatException('Każdy element features musi być obiektem Feature.');
      }
      final properties = feature['properties'];
      if (properties is! Map<String, dynamic> || properties['name'] is! String) {
        throw const FormatException('Każdy Feature musi zawierać nazwę w properties.name.');
      }

      final geometry = feature['geometry'];
      if (geometry is! Map<String, dynamic>) {
        throw const FormatException('Każdy Feature musi zawierać geometrię.');
      }

      final coordinates = geometry['coordinates'];
      final List<List<List<List<double>>>> polygons;
      switch (geometry['type']) {
        case 'Polygon':
          polygons = [_parsePolygon(coordinates)];
        case 'MultiPolygon':
          if (coordinates is! List<dynamic>) {
            throw const FormatException('Współrzędne MultiPolygon muszą być tablicą.');
          }
          polygons = coordinates.map(_parsePolygon).toList();
        default:
          throw const FormatException('Obsługiwane geometrie dzielnic to Polygon i MultiPolygon.');
      }

      return _District(name: properties['name'] as String, polygons: polygons);
    }).toList();
  }

  static List<List<List<double>>> _parsePolygon(Object? coordinates) {
    if (coordinates is! List<dynamic> || coordinates.isEmpty) {
      throw const FormatException('Współrzędne Polygon muszą zawierać pierścień zewnętrzny.');
    }

    return coordinates.map((ring) {
      if (ring is! List<dynamic> || ring.length < 3) {
        throw const FormatException('Pierścień Polygon musi zawierać co najmniej trzy punkty.');
      }
      return ring.map((point) {
        if (point is! List<dynamic> || point.length < 2 || point[0] is! num || point[1] is! num) {
          throw const FormatException('Punkt GeoJSON musi zawierać długość i szerokość geograficzną.');
        }
        return [(point[0] as num).toDouble(), (point[1] as num).toDouble()];
      }).toList();
    }).toList();
  }

  static bool _contains(List<List<List<double>>> polygon, double longitude, double latitude) {
    if (!_containsRing(polygon.first, longitude, latitude)) return false;
    return !polygon.skip(1).any((hole) => _containsRing(hole, longitude, latitude));
  }

  static bool _containsRing(List<List<double>> ring, double longitude, double latitude) {
    var inside = false;
    for (var index = 0, previous = ring.length - 1; index < ring.length; previous = index++) {
      final currentPoint = ring[index];
      final previousPoint = ring[previous];
      final currentLongitude = currentPoint[0];
      final currentLatitude = currentPoint[1];
      final previousLongitude = previousPoint[0];
      final previousLatitude = previousPoint[1];

      if (_isOnSegment(
        longitude,
        latitude,
        currentLongitude,
        currentLatitude,
        previousLongitude,
        previousLatitude,
      )) {
        return true;
      }

      final crossesLatitude = (currentLatitude > latitude) != (previousLatitude > latitude);
      if (crossesLatitude) {
        final intersectionLongitude =
            (previousLongitude - currentLongitude) * (latitude - currentLatitude) / (previousLatitude - currentLatitude) +
            currentLongitude;
        if (longitude < intersectionLongitude) inside = !inside;
      }
    }
    return inside;
  }

  static bool _isOnSegment(
    double longitude,
    double latitude,
    double startLongitude,
    double startLatitude,
    double endLongitude,
    double endLatitude,
  ) {
    const epsilon = 1e-10;
    final crossProduct =
        (latitude - startLatitude) * (endLongitude - startLongitude) -
        (longitude - startLongitude) * (endLatitude - startLatitude);
    if (crossProduct.abs() > epsilon) return false;

    return longitude >= (startLongitude < endLongitude ? startLongitude : endLongitude) - epsilon &&
        longitude <= (startLongitude > endLongitude ? startLongitude : endLongitude) + epsilon &&
        latitude >= (startLatitude < endLatitude ? startLatitude : endLatitude) - epsilon &&
        latitude <= (startLatitude > endLatitude ? startLatitude : endLatitude) + epsilon;
  }
}

final class _District {
  const _District({required this.name, required this.polygons});

  final String name;
  final List<List<List<List<double>>>> polygons;
}
