import 'dart:developer' as developer;

import 'package:flutter/services.dart' show rootBundle;
import 'package:logging/logging.dart' show Level;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import 'district_lookup.dart';

final class DzielniceBoundaryLayer {
  static const unknownAnswer = DistrictLookup.unknownAnswer;

  static const _sourceId = 'city-districts-source';
  static const _fillLayerId = 'city-districts-fill';
  static const _lineLayerId = 'city-districts-line';
  static const _emptyGeoJson = '{"type":"FeatureCollection","features":[]}';

  DistrictLookup? _districtLookup;
  var _loadVersion = 0;
  var _isLoaded = false;

  List<String> get districtNames => _districtLookup?.districtNames ?? const [];

  Future<void> loadCity(
    MapboxMap mapboxMap, {
    required String cityName,
    required String? geoJsonAsset,
  }) async {
    final loadVersion = ++_loadVersion;
    final geoJson = geoJsonAsset == null ? _emptyGeoJson : await rootBundle.loadString(geoJsonAsset);
    if (loadVersion != _loadVersion) return;

    _districtLookup = geoJsonAsset == null ? null : DistrictLookup.fromGeoJson(geoJson, cityName: cityName);
    _isLoaded = true;
    await _ensureLayers(mapboxMap, geoJson);
  }

  Future<void> setVisible(MapboxMap mapboxMap, bool visible) async {
    for (final layerId in [_fillLayerId, _lineLayerId]) {
      if (!await mapboxMap.styleLayerExists(layerId)) {
        throw StateError('Warstwa $layerId nie została jeszcze utworzona.');
      }
      await mapboxMap.setStyleLayerProperty(
        layerId,
        'visibility',
        visible && _districtLookup != null ? 'visible' : 'none',
      );
    }
  }

  String? districtAt(Point point) {
    if (!_isLoaded) {
      throw StateError('Granice dzielnic nie zostały jeszcze załadowane.');
    }
    final districtLookup = _districtLookup;
    if (districtLookup == null) return null;
    return districtLookup.nameAt(
      point.coordinates.lng.toDouble(),
      point.coordinates.lat.toDouble(),
    );
  }

  Future<void> _ensureLayers(MapboxMap mapboxMap, String geoJson) async {
    final existingSource = await mapboxMap.getSource(_sourceId);
    if (existingSource == null) {
      await mapboxMap.addSource(
        GeoJsonSource(id: _sourceId, data: geoJson),
      );
    } else if (existingSource is GeoJsonSource) {
      await existingSource.updateGeoJSON(geoJson);
    } else {
      throw StateError('Źródło $_sourceId nie jest źródłem GeoJSON.');
    }

    if (!await mapboxMap.styleLayerExists(_fillLayerId)) {
      await mapboxMap.addLayer(
        FillLayer(
          id: _fillLayerId,
          sourceId: _sourceId,
          fillColor: 0x14D72631,
          fillOutlineColor: 0xFFD72631,
          fillOpacity: 0.08,
        ),
      );
    }

    if (!await mapboxMap.styleLayerExists(_lineLayerId)) {
      await mapboxMap.addLayer(
        LineLayer(
          id: _lineLayerId,
          sourceId: _sourceId,
          lineCap: LineCap.ROUND,
          lineColor: 0xFFD72631,
          lineJoin: LineJoin.ROUND,
          lineWidth: 1.5,
          lineOpacity: 0.9,
        ),
      );
    }

    developer.log(
      'City districts GeoJSON loaded.',
      name: 'city-districts',
      level: Level.INFO.value,
    );
  }
}
