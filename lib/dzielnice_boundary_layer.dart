import 'dart:developer' as developer;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show rootBundle;
import 'package:logging/logging.dart' show Level;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import 'district_lookup.dart';

final class DzielniceBoundaryLayer {
  static const unknownAnswer = DistrictLookup.unknownAnswer;

  static const _sourceId = 'warszawa-dzielnice-source';
  static const _fillLayerId = 'warszawa-dzielnice-fill';
  static const _lineLayerId = 'warszawa-dzielnice-line';

  DistrictLookup? _districtLookup;

  List<String> get districtNames => _districtLookup?.districtNames ?? const [];

  Future<void> onStyleLoaded(MapboxMap mapboxMap) async {
    final geoJson = await rootBundle.loadString(
      'assets/Warszawa/warszawa-dzielnice.geojson',
    );
    _districtLookup = DistrictLookup.fromGeoJson(geoJson);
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
        visible ? 'visible' : 'none',
      );
    }
  }

  String? districtAt(Point point) {
    final districtLookup = _districtLookup;
    if (districtLookup == null) {
      throw StateError('Granice dzielnic nie zostały jeszcze załadowane.');
    }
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

    debugPrint('[warszawa-dzielnice] boundaries loaded');
    developer.log(
      'Warszawa districts GeoJSON loaded.',
      name: 'warszawa-dzielnice',
      level: Level.INFO.value,
    );
  }
}
