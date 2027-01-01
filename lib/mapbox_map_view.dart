import 'dart:io' show Platform;
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:material_ui/material_ui.dart'
    show
        BuildContext,
        Center,
        CircularProgressIndicator,
        Colors,
        Container,
        Scaffold,
        StatefulWidget,
        StatelessWidget,
        State,
        Text,
        TextAlign,
        Widget;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:logging/logging.dart' show Level;

import 'auth_session.dart';
import 'mapbox_bridge_page.dart';
import 'main.dart';

typedef MapViewBuilder = Widget Function(
  CameraViewportState viewport,
  void Function(MapboxMap) onMapCreated,
  void Function(StyleLoadedEventData) onStyleLoaded,
);

class MapConfigLoader extends StatefulWidget {
  const MapConfigLoader({
    this.mapViewBuilder = buildMapboxMapView,
    this.session,
    this.onLogin,
    this.onLogout,
    this.isAuthenticating = false,
    this.authError,
    super.key,
  });

  final MapViewBuilder mapViewBuilder;
  final AuthSession? session;
  final Future<void> Function({
    required String email,
    required String password,
    String? nickname,
  })?
  onLogin;
  final Future<void> Function()? onLogout;
  final bool isAuthenticating;
  final String? authError;

  @override
  State<MapConfigLoader> createState() => _MapConfigLoaderState();
}

class _MapConfigLoaderState extends State<MapConfigLoader> {
  String? _appliedNativeToken;

  void _syncNativeTokenIfNeeded(String token) {
    if (token.isEmpty) {
      developer.log('Token Mapbox jest pusty, nie ustawiono w natywnym SDK.', level: Level.WARNING.value);
      return;
    }
    if (_appliedNativeToken == token) {
      developer.log('Token Mapbox nie został zmieniony: $token', level: Level.INFO.value);
      return;
    }
    try {
      if (kIsWeb || (!Platform.isWindows && !Platform.isLinux && !Platform.isMacOS)) {
        MapboxOptions.setAccessToken(token);
        _appliedNativeToken = token;
        developer.log('Token Mapbox został ustawiony w natywnym SDK: $token', level: Level.INFO.value);
      }
    } catch (e) {
      developer.log('Nie udało się ustawić tokenu Mapbox w natywnym SDK: $e', level: Level.SEVERE.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = AppConfigScope.of(context);

    if (!config.isLoaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (config.error != null || config.mapboxAccessToken.isEmpty) {
      return Scaffold(body: Center(child: Text(config.error ?? 'Błąd wczytywania konfiguracji.')));
    }

    _syncNativeTokenIfNeeded(config.mapboxAccessToken);

    final MapViewBuilder effectiveBuilder = (!kIsWeb && (Platform.isWindows || Platform.isLinux))
        ? (viewport, onMapCreated, onStyleLoaded) => MapboxBridgePage(accessToken: config.mapboxAccessToken)
        : widget.mapViewBuilder;

    return MapScreen(
      cityViewports: config.cityViewports,
      mapViewBuilder: effectiveBuilder,
      session: widget.session,
      onLogin: widget.onLogin,
      onLogout: widget.onLogout,
      isAuthenticating: widget.isAuthenticating,
      authError: widget.authError,
    );
  }
}

Widget buildMapboxMapView(
  CameraViewportState viewport,
  void Function(MapboxMap) onMapCreated,
  void Function(StyleLoadedEventData) onStyleLoaded,
) {
  // Na platformach desktop bez wsparcia Mapbox, wyświetl placeholder
  try {
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux)) {
      return _UnsupportedMapPlaceholder();
    }
  } catch (e) {
    // Na web Platform nie jest dostępny - to normalne
    debugPrint('Platform check not available: $e');
  }

  return MapboxMapView(
    viewport: viewport,
    onMapCreated: onMapCreated,
    onStyleLoaded: onStyleLoaded,
  );
}

final class _UnsupportedMapPlaceholder extends StatelessWidget {
  const _UnsupportedMapPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey[300],
      child: Center(
        child: Text(
          'Mapbox jest wspierany tylko na platformach mobilnych i web.\nNa Windows/Linux użyj wersji web: flutter run -d chrome',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

final class MapboxMapView extends StatelessWidget {
  const MapboxMapView({
    required this.viewport,
    required this.onMapCreated,
    required this.onStyleLoaded,
    super.key,
  });

  final CameraViewportState viewport;
  final void Function(MapboxMap) onMapCreated;
  final void Function(StyleLoadedEventData) onStyleLoaded;

  @override
  Widget build(BuildContext context) {
    return MapWidget(
      viewport: viewport,
      onMapCreated: onMapCreated,
      onStyleLoadedListener: onStyleLoaded,
    );
  }
}
