import 'dart:convert';
// import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

/*
double calculateStraightLineDistanceKm(Point target, Point clickedPoint) {
  const earthRadiusKm = 6371.0088;
  final targetLatitude = target.coordinates.lat * math.pi / 180;
  final clickedLatitude = clickedPoint.coordinates.lat * math.pi / 180;
  final latitudeDelta = clickedLatitude - targetLatitude;
  final longitudeDelta = (clickedPoint.coordinates.lng - target.coordinates.lng) * math.pi / 180;

  final haversine =
      math.pow(math.sin(latitudeDelta / 2), 2) +
      math.cos(targetLatitude) * math.cos(clickedLatitude) * math.pow(math.sin(longitudeDelta / 2), 2);
  final normalizedHaversine = haversine.clamp(0.0, 1.0);

  return 2 * earthRadiusKm * math.asin(math.sqrt(normalizedHaversine));
}
*/

final class MapMarkers {
  static const _placesSourceId = 'city-places-source';
  static const _placesLayerId = 'city-places-layer';
  static const _tapMarkerSourceId = 'marker-source';
  static const _tapMarkerLayerId = 'tap-marker-layer';
  static const _markerColor = 0xFFF44336;
  static const _markerStrokeColor = 0xFFFFFFFF;
  static const _markerRadius = 8.0;
  static const _markerStrokeWidth = 2.0;

  CircleAnnotationManager? _tapMarkerManager;
  CircleAnnotationManager? _placeMarkerManager;
  List<Point> _places = [];
  bool _showPlaces = false;

  Future<void> onMapCreated(MapboxMap mapboxMap) async {
    if (!kIsWeb) {
      _tapMarkerManager = await mapboxMap.annotations.createCircleAnnotationManager();
      _placeMarkerManager = await mapboxMap.annotations.createCircleAnnotationManager();
    }
  }

  Future<void> addTapMarker(MapboxMap mapboxMap, Point point) async {
    if (kIsWeb) {
      final existingSource = await mapboxMap.getSource(_tapMarkerSourceId);
      if (existingSource is GeoJsonSource) {
        await existingSource.updateGeoJSON(
          jsonEncode({
            'type': 'Feature',
            'geometry': point.toJson(),
            'properties': {},
          }),
        );
      } else if (existingSource == null) {
        await mapboxMap.addSource(
          GeoJsonSource(
            id: _tapMarkerSourceId,
            data: jsonEncode({
              'type': 'Feature',
              'geometry': point.toJson(),
              'properties': {},
            }),
          ),
        );
        await _addWebCircleLayer(mapboxMap, _tapMarkerSourceId, _tapMarkerLayerId);
      } else {
        throw StateError('Źródło $_tapMarkerSourceId nie jest źródłem GeoJSON.');
      }
      return;
    }

    final annotationManager = _tapMarkerManager;
    if (annotationManager == null) {
      throw StateError('Menedżer markerów nie został zainicjalizowany.');
    }

    await annotationManager.create(_circleAnnotation(point));
  }

  Future<void> renderPlaces(MapboxMap mapboxMap, List<Point> places, {required bool showPlaces}) async {
    _places = List.of(places);
    _showPlaces = showPlaces;

    if (kIsWeb) {
      final geoJson = jsonEncode({
        'type': 'FeatureCollection',
        'features': places
            .map(
              (point) => {
                'type': 'Feature',
                'geometry': point.toJson(),
                'properties': <String, dynamic>{},
              },
            )
            .toList(),
      });

      final existingSource = await mapboxMap.getSource(_placesSourceId);
      if (existingSource is GeoJsonSource) {
        await existingSource.updateGeoJSON(geoJson);
      } else if (existingSource == null) {
        await mapboxMap.addSource(
          GeoJsonSource(id: _placesSourceId, data: geoJson),
        );
      } else {
        throw StateError('Źródło $_placesSourceId nie jest źródłem GeoJSON.');
      }

      if (!await mapboxMap.styleLayerExists(_placesLayerId)) {
        await _addWebCircleLayer(mapboxMap, _placesSourceId, _placesLayerId);
      }
      await mapboxMap.setStyleLayerProperty(
        _placesLayerId,
        'visibility',
        _showPlaces ? 'visible' : 'none',
      );
      return;
    }

    final annotationManager = _placeMarkerManager;
    if (annotationManager == null) {
      throw StateError('Menedżer markerów miejsc nie został zainicjalizowany.');
    }

    await _renderNativePlaces(annotationManager);
  }

  Future<void> setPlacesVisible(MapboxMap mapboxMap, bool visible) async {
    _showPlaces = visible;
    if (kIsWeb) {
      if (await mapboxMap.styleLayerExists(_placesLayerId)) {
        await mapboxMap.setStyleLayerProperty(
          _placesLayerId,
          'visibility',
          visible ? 'visible' : 'none',
        );
      }
      return;
    }

    final annotationManager = _placeMarkerManager;
    if (annotationManager == null) {
      throw StateError('Menedżer markerów miejsc nie został zainicjalizowany.');
    }
    await _renderNativePlaces(annotationManager);
  }

  Future<void> _renderNativePlaces(CircleAnnotationManager annotationManager) async {
    await annotationManager.deleteAll();
    if (!_showPlaces || _places.isEmpty) return;
    await annotationManager.createMulti(_places.map(_circleAnnotation).toList());
  }

  Future<void> _addWebCircleLayer(MapboxMap mapboxMap, String sourceId, String layerId) async {
    await mapboxMap.addLayer(
      CircleLayer(
        id: layerId,
        sourceId: sourceId,
        circleColor: _markerColor,
        circleRadius: _markerRadius,
        circleStrokeColor: _markerStrokeColor,
        circleStrokeWidth: _markerStrokeWidth,
      ),
    );
  }

  CircleAnnotationOptions _circleAnnotation(Point point) {
    return CircleAnnotationOptions(
      geometry: point,
      circleColor: _markerColor,
      circleRadius: _markerRadius,
      circleStrokeColor: _markerStrokeColor,
      circleStrokeWidth: _markerStrokeWidth,
    );
  }
}
