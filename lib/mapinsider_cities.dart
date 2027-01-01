import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class CityAssetEntry {
  const CityAssetEntry({
    required this.name,
    required this.jsonAsset,
    this.geoJsonAsset,
    this.viewport,
  });

  final String name;
  final String jsonAsset;
  final String? geoJsonAsset;
  final CityViewportConfig? viewport;
}

class CityLoadedData {
  const CityLoadedData({
    required this.entry,
    required this.places,
    this.districtsGeoJson,
  });

  final CityAssetEntry entry;
  final List<CityPlace> places;
  final Map<String, dynamic>? districtsGeoJson;

  CityViewportConfig? get viewport => entry.viewport;
}

class CityViewportConfig {
  const CityViewportConfig({
    required this.lng,
    required this.lat,
    this.zoom = 10,
    this.bearing = 0,
    this.pitch = 0,
  });

  final double lng;
  final double lat;
  final double zoom;
  final double bearing;
  final double pitch;

  factory CityViewportConfig.fromJson(Map<String, dynamic> json) {
    final center = json['center'] as Map<String, dynamic>? ?? const {};
    return CityViewportConfig(
      lng: (center['lng'] as num?)?.toDouble() ?? 0,
      lat: (center['lat'] as num?)?.toDouble() ?? 0,
      zoom: (json['zoom'] as num?)?.toDouble() ?? 10,
      bearing: (json['bearing'] as num?)?.toDouble() ?? 0,
      pitch: (json['pitch'] as num?)?.toDouble() ?? 0,
    );
  }
}

Future<List<CityAssetEntry>> discoverCitiesFromAssets() async {
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  final allAssets = manifest.listAssets().toSet();

  const jsonPrefix = 'assets/cities/json/';
  const geoPrefix = 'assets/cities/geojson/';
  const jsonSuffix = '.json';

  final jsonAssets = allAssets
      .where((path) => path.startsWith(jsonPrefix) && path.endsWith(jsonSuffix))
      .toList()
    ..sort();

  final entries = <CityAssetEntry>[];

  for (final jsonPath in jsonAssets) {
    final fileStem = jsonPath.substring(
      jsonPrefix.length,
      jsonPath.length - jsonSuffix.length,
    );
    final geoPath = '$geoPrefix$fileStem.geojson';

    String cityName = fileStem;
    CityViewportConfig? viewport;
    try {
      final raw = await rootBundle.loadString(jsonPath);
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final fromJson = decoded['city'];
        if (fromJson is String && fromJson.trim().isNotEmpty) {
          cityName = fromJson.trim();
        }
        final rawViewport = decoded['viewport'];
        if (rawViewport is Map<String, dynamic>) {
          viewport = CityViewportConfig.fromJson(rawViewport);
        }
      }
    } catch (e) {
      debugPrint('Błąd odczytu metadanych miasta dla $jsonPath: $e');
    }

    entries.add(
      CityAssetEntry(
        name: cityName,
        jsonAsset: jsonPath,
        geoJsonAsset: allAssets.contains(geoPath) ? geoPath : null,
        viewport: viewport
      ),
    );
  }

  entries.sort((a, b) => a.name.compareTo(b.name));
  return entries;
}

class CityPlace {
  const CityPlace({
    required this.id,
    required this.name,
    required this.lat,
    required this.lng,
    required this.description,
    required this.tier,
  });

  final String id;
  final String name;
  final double lat;
  final double lng;
  final String description;
  final String tier;

  factory CityPlace.fromJson(Map<String, dynamic> json, {required String tier}) {
    return CityPlace(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      lat: (json['lat'] as num?)?.toDouble() ?? 0,
      lng: (json['lng'] as num?)?.toDouble() ?? 0,
      description: json['description'] as String? ?? '',
      tier: tier,
    );
  }
}

Future<List<CityPlace>> loadCityPlaces(String jsonAsset) async {
  final raw = await rootBundle.loadString(jsonAsset);
  final decoded = jsonDecode(raw) as Map<String, dynamic>;
  final categories = decoded['categories'] as Map<String, dynamic>? ?? const {};

  final places = <CityPlace>[];
  categories.forEach((tier, items) {
    if (items is List) {
      for (final item in items) {
        if (item is Map<String, dynamic>) {
          places.add(CityPlace.fromJson(item, tier: tier));
        }
      }
    }
  });
  return places;
}
