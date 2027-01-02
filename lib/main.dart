import 'dart:async';
import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import 'mapinsider_game.dart';
import 'mapinsider_cities.dart';
import 'guess_line_layer.dart';
import 'map_markers.dart';
import 'mapbox_map_view.dart';
import 'mapinsider_ui.dart';
import 'auth_gate.dart';
import 'auth_session.dart';
import 'dzielnice_boundary_layer.dart';

Map<String, CameraViewportState> _decodeCityViewports(String json) {
  final decoded = jsonDecode(json);
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('Plik cityviewports.json musi zawierać obiekt JSON.');
  }

  final viewports = <String, CameraViewportState>{};
  for (final entry in decoded.entries) {
    final cityConfig = entry.value;
    if (cityConfig is! Map<String, dynamic>) {
      throw FormatException('Konfiguracja miasta "${entry.key}" musi być obiektem JSON.');
    }

    final center = cityConfig['center'];
    final zoom = cityConfig['zoom'];
    final bearing = cityConfig['bearing'];
    final pitch = cityConfig['pitch'];
    if (center is! Map<String, dynamic> ||
        center['lng'] is! num ||
        center['lat'] is! num ||
        zoom is! num ||
        bearing is! num ||
        pitch is! num) {
      throw FormatException('Konfiguracja miasta "${entry.key}" zawiera nieprawidłowe wartości.');
    }

    viewports[entry.key] = CameraViewportState(
      center: Point(
        coordinates: Position(
          (center['lng'] as num).toDouble(),
          (center['lat'] as num).toDouble(),
        ),
      ),
      zoom: zoom.toDouble(),
      bearing: bearing.toDouble(),
      pitch: pitch.toDouble(),
    );
  }

  if (!viewports.containsKey('Warszawa')) {
    throw const FormatException('Plik cityviewports.json musi zawierać konfigurację miasta Warszawa.');
  }

  return viewports;
}

class MapScreen extends StatefulWidget {
  const MapScreen({
    required this.cityViewports,
    this.mapViewBuilder = buildMapboxMapView,
    this.session,
    this.onLogin,
    this.onLogout,
    this.isAuthenticating = false,
    this.authError,
    super.key,
  });

  final Map<String, CameraViewportState> cityViewports;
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
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  List<CityAssetEntry> _cityEntries = const [];
  Future<void>? _cityInitFuture;

  static const _categoryDataKeys = {
    'beginner': 'poczatkujacy',
    'advanced': 'zaawansowany',
    'expert': 'ekspert',
  };
  static const _mapboxlayerKeys = [
    'settlement-subdivision-label',
    'road-label',
  ];

  @override
  void initState() {
    super.initState();
    _cityInitFuture = _initCities();
  }

  Future<void> _initCities() async {
    final entries = await discoverCitiesFromAssets();
    if (!mounted) return;
    setState(() {
      _cityEntries = entries;
    });
    if (entries.isNotEmpty) {
      final initialCity = entries.firstWhere(
        (e) => e.name == 'Warszawa',
        orElse: () => entries.first,
      );
      await _selectCity(initialCity.name);
    }
  }

  MapboxMap? _mapboxMap;
  final _game = TopoGuessGame();
  final _mapMarkers = MapMarkers();
  final _guessLineLayer = GuessLineLayer();
  final _dzielniceBoundaryLayer = DzielniceBoundaryLayer();
  bool _showDistricts = false;
  bool _showPoints = false;
  Set<String> _selectedMapboxlayerKeys = Set<String>.of(_mapboxlayerKeys);
  bool _districtModeEnabled = true;
  bool _hitModeEnabled = true;
  GuessTimerScope _guessTimerScope = GuessTimerScope.place;
  int _timeLimitSeconds = 30;
  int? _completedGroupPlayerScore;
  bool _showGroupSummary = false;
  Map<String, List<MapPlace>>? _placesByCategory;
  bool _isStyleLoaded = false;
  String _selectedCity = 'Warszawa';
  Set<String> _selectedCategories = {'beginner'};
  List<MapPlace> _remainingTargets = [];
  MapPlace? _selectedTarget;
  String _selectedDistrict = DzielniceBoundaryLayer.unknownAnswer;
  int _targetCount = TopoGuessGame.initialTargetCount;
  final _guessTimer = Stopwatch();
  final _roundTimer = Stopwatch();
  bool _isSubmittingGuess = false;
  int _citySelectionVersion = 0;

  Future<void> _selectCity(String city) async {
    var entry = _entryForCity(city);
    if (entry == null && _cityInitFuture != null) {
      await _cityInitFuture;
      if (!mounted) return;
      entry = _entryForCity(city);
    }

    final viewportConfig = entry?.viewport;
    final fallbackViewport = widget.cityViewports[city];
    if (viewportConfig == null && fallbackViewport == null) {
      throw StateError('Brak konfiguracji viewportu dla miasta "$city".');
    }

    final requestVersion = ++_citySelectionVersion;
    final placesByCategory = await _loadCityPlaces(city);
    if (!mounted || requestVersion != _citySelectionVersion) return;

    final places = _placesForSelectedCategories(placesByCategory, city: city);
    if (_selectedCategories.isNotEmpty && places.isEmpty) {
      throw StateError(
        'Brak miejsc do odgadnięcia dla wybranych kategorii "${_selectedCategories.join(', ')}" w mieście "$city".',
      );
    }

    setState(() {
      _selectedCity = city;
      _placesByCategory = placesByCategory;
    });
    await _prepareNewRound();

    final mapboxMap = _mapboxMap;
    if (mapboxMap == null) return;

    if (_isStyleLoaded) {
      await _dzielniceBoundaryLayer.loadCity(
        mapboxMap,
        cityName: city,
        geoJsonAsset: entry?.geoJsonAsset,
      );
      await _dzielniceBoundaryLayer.setVisible(mapboxMap, _showDistricts);
      await _renderSelectedPlaces();
    }

    final cameraOptions = viewportConfig != null
        ? CameraOptions(
            center: Point(
              coordinates: Position(viewportConfig.lng, viewportConfig.lat),
            ),
            zoom: viewportConfig.zoom,
            bearing: viewportConfig.bearing,
            pitch: viewportConfig.pitch,
          )
        : CameraOptions(
            center: fallbackViewport!.center,
            zoom: fallbackViewport.zoom,
            bearing: fallbackViewport.bearing,
            pitch: fallbackViewport.pitch,
          );

    await mapboxMap.flyTo(
      cameraOptions,
      MapAnimationOptions(duration: 1000),
    );
  }

  Future<void> _onMapCreated(MapboxMap mapboxMap) async {
    _mapboxMap = mapboxMap;
    await _mapMarkers.onMapCreated(mapboxMap);
    mapboxMap.addInteraction(
      TapInteraction.onMap((context) {
        unawaited(_handleMapTap(mapboxMap, context.point));
      }),
    );

    if (_selectedCity != 'Warszawa') {
      await _selectCity(_selectedCity);
    }
  }

  Future<void> _onStyleLoaded(StyleLoadedEventData _) async {
    final mapboxMap = _mapboxMap;
    if (mapboxMap == null) return;
    _isStyleLoaded = false;

    await _guessLineLayer.onStyleLoaded(mapboxMap);

    final cityInitFuture = _cityInitFuture;
    if (cityInitFuture != null) await cityInitFuture;
    if (!mounted || !identical(_mapboxMap, mapboxMap)) return;

    final city = _selectedCity;
    final requestVersion = ++_citySelectionVersion;
    final entry = _entryForCity(city);
    await _dzielniceBoundaryLayer.loadCity(
      mapboxMap,
      cityName: city,
      geoJsonAsset: entry?.geoJsonAsset,
    );
    await _dzielniceBoundaryLayer.setVisible(mapboxMap, _showDistricts);
    if (!mounted || !identical(_mapboxMap, mapboxMap) || requestVersion != _citySelectionVersion) return;

    _isStyleLoaded = true;
    await _setLayerVisibility(
      _mapboxlayerKeys.where(_selectedMapboxlayerKeys.contains).toList(),
      true,
    );
    await _setLayerVisibility(
      _mapboxlayerKeys.where((layerId) => !_selectedMapboxlayerKeys.contains(layerId)).toList(),
      false,
    );
    final placesByCategory = await _loadCityPlaces(city);
    if (!mounted || requestVersion != _citySelectionVersion) return;
    _placesByCategory = placesByCategory;
    await _prepareNewRound();
    await _renderSelectedPlaces();
  }

  Future<void> _toggleCategory(String category, bool selected) async {
    if (!_categoryDataKeys.containsKey(category)) {
      throw StateError('Nieznana kategoria miejsc "$category".');
    }

    final categories = Set<String>.of(_selectedCategories);
    if (selected) {
      categories.add(category);
    } else {
      categories.remove(category);
    }
    setState(() => _selectedCategories = categories);
    await _prepareNewRound();
    await _renderSelectedPlaces();
  }

  Future<void> _toggleDistricts(bool showDistricts) async {
    setState(() => _showDistricts = showDistricts);

    final mapboxMap = _mapboxMap;
    if (mapboxMap == null || !_isStyleLoaded) return;
    await _dzielniceBoundaryLayer.setVisible(mapboxMap, showDistricts);
  }

  Future<void> _togglePoints(bool showPoints) async {
    setState(() => _showPoints = showPoints);

    final mapboxMap = _mapboxMap;
    if (mapboxMap == null || !_isStyleLoaded) return;
    await _mapMarkers.setPlacesVisible(mapboxMap, showPoints);
  }

  Future<void> _toggleMapboxlayer(String layerId, bool visible) async {
    if (!_mapboxlayerKeys.contains(layerId)) {
      throw StateError('Nieznana warstwa Mapbox "$layerId".');
    }

    final selectedLayers = Set<String>.of(_selectedMapboxlayerKeys);
    if (visible) {
      selectedLayers.add(layerId);
    } else {
      selectedLayers.remove(layerId);
    }
    setState(() => _selectedMapboxlayerKeys = selectedLayers);

    if (_isStyleLoaded) {
      await _setLayerVisibility([layerId], visible);
    }
  }

  Future<void> _setLayerVisibility(List<String> layerIds, bool visible) async {
    final mapboxMap = _mapboxMap;
    if (mapboxMap == null) return;

    final visibility = visible ? 'visible' : 'none';
    for (final id in layerIds) {
      try {
        await mapboxMap.setStyleLayerProperty(id, 'visibility', visibility);
      } catch (_) {
        // Ignore layers that aren't part of the current style.
      }
    }
  }

  Future<void> _toggleDistrictMode(bool enabled) async {
    setState(() {
      _districtModeEnabled = enabled;
      _selectedDistrict = DzielniceBoundaryLayer.unknownAnswer;
    });
  }

  Future<void> _toggleHitMode(bool enabled) async {
    setState(() => _hitModeEnabled = enabled);
  }

  void _selectDistrict(String? district) {
    setState(() => _selectedDistrict = district ?? DzielniceBoundaryLayer.unknownAnswer);
  }

  List<MapPlace> _placesForSelectedCategories(
    Map<String, List<MapPlace>>? placesByCategory, {
    required String city,
  }) {
    if (placesByCategory == null) return [];

    final places = <MapPlace>[];
    for (final category in _selectedCategories) {
      final dataKey = _categoryDataKeys[category];
      if (dataKey == null) {
        throw StateError('Nieznana kategoria miejsc "$category".');
      }

      final categoryPlaces = placesByCategory[dataKey];
      if (categoryPlaces == null) {
        throw StateError('Plik dla miasta "$city" nie zawiera kategorii "$dataKey".');
      }
      places.addAll(categoryPlaces);
    }
    return places;
  }

  Future<void> _prepareNewRound({int? targetCount}) async {
    final targets = _game.prepareNewRound(
      categories: _selectedCategories,
      targetCount: targetCount ?? _targetCount,
      categoryDataKeys: _categoryDataKeys,
      placesByCategory: _placesByCategory,
    );

    _guessTimer
      ..stop()
      ..reset();
    _roundTimer
      ..stop()
      ..reset();
    if (targets.isNotEmpty) {
      _guessTimer.start();
      _roundTimer.start();
    }

    setState(() {
      _targetCount = targets.isEmpty ? 1 : targets.length;
      _remainingTargets = targets;
      _selectedTarget = targets.isEmpty ? null : targets.first;
      _selectedDistrict = DzielniceBoundaryLayer.unknownAnswer;
    });
    await _guessLineLayer.clear(_mapboxMap);
  }

  Future<void> _selectTarget(MapPlace target) async {
    setState(() {
      _selectedTarget = target;
      _selectedDistrict = DzielniceBoundaryLayer.unknownAnswer;
    });
    _guessTimer
      ..stop()
      ..reset()
      ..start();
    await _guessLineLayer.clear(_mapboxMap);
  }

  Future<void> _startGroup(List<String> playerNames) async {
    if (_placesByCategory == null || _placesForSelectedCategories(_placesByCategory, city: _selectedCity).isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Brak miejsc do rozpoczęcia gry grupowej.')));
      return;
    }

    _game.startGroup(playerNames);
    setState(() {
      _completedGroupPlayerScore = null;
      _showGroupSummary = false;
    });
    await _prepareNewRound();
  }

  Future<void> _advanceGroupPlayer() async {
    setState(() {
      _game.advanceGroupPlayer();
      _completedGroupPlayerScore = null;
    });
    await _prepareNewRound();
  }

  void _showGroupSummaryBoard() {
    setState(() => _showGroupSummary = true);
  }

  Future<void> _finishGroup() async {
    setState(() {
      _game.finishGroup();
      _completedGroupPlayerScore = null;
      _showGroupSummary = false;
    });
    await _prepareNewRound();
  }

  Future<void> _handleMapTap(MapboxMap mapboxMap, Point clickedPoint) async {
    if (_isSubmittingGuess || _completedGroupPlayerScore != null || _showGroupSummary) return;
    if (_selectedCategories.isEmpty) {
      final district = _dzielniceBoundaryLayer.districtAt(clickedPoint);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(district ?? 'Nie znaleziono dzielnicy.')),
        );
      return;
    }

    final target = _selectedTarget;
    if (target == null) return;

    setState(() => _isSubmittingGuess = true);
    try {
      final elapsed = _guessTimerScope == GuessTimerScope.round ? _roundTimer.elapsed : _guessTimer.elapsed;
      await _mapMarkers.addTapMarker(mapboxMap, clickedPoint);
      _guessLineLayer.setClickedPoint(clickedPoint);
      await _guessLineLayer.update(mapboxMap, targetPoint: target.point);

      final isFinalGuess = _remainingTargets.length == 1;
      final targetDistrict = _districtModeEnabled && _entryForCity(_selectedCity)?.geoJsonAsset != null
          ? _dzielniceBoundaryLayer.districtAt(target.point)
          : null;
      final selectedDistrict = _selectedDistrict;
      final districtPoints = _districtModeEnabled
          ? TopoGuessGame.districtGuessPoints(
              selectedDistrict: selectedDistrict,
              targetDistrict: targetDistrict,
            )
          : 0;
      final result = _game.submitPlaceGuess(
        targetLat: target.point.coordinates.lat.toDouble(),
        targetLon: target.point.coordinates.lng.toDouble(),
        userLat: clickedPoint.coordinates.lat.toDouble(),
        userLon: clickedPoint.coordinates.lng.toDouble(),
        elapsed: elapsed,
        isFinalGuess: isFinalGuess,
        timeLimit: Duration(seconds: _timeLimitSeconds),
        hitModeEnabled: _hitModeEnabled,
        districtPoints: districtPoints,
      );
      final distanceKm = result.distanceMeters / 1000;
      final remainingTargets = _remainingTargets.where((place) => place != target).toList();
      final isGroupGameComplete = remainingTargets.isEmpty && _game.groupSession != null;

      if (!mounted) return;
      setState(() {
        _remainingTargets = remainingTargets;
        _selectedTarget = remainingTargets.isEmpty ? null : remainingTargets.first;
        _selectedDistrict = DzielniceBoundaryLayer.unknownAnswer;
        if (isGroupGameComplete) {
          _game.groupSession!.recordCurrentPlayerScore(result.totalScore);
          _completedGroupPlayerScore = result.totalScore;
        }
      });
      final groupSession = _game.groupSession;
      if (groupSession != null) {
        debugPrint(
          '[group-score] ${groupSession.currentPlayer}, próba ${_game.attempts}: '
          '+${result.points} pkt, suma ${result.totalScore} pkt',
        );
        if (isGroupGameComplete && groupSession.isLastPlayer) {
          debugPrint('[group-score] Wyniki końcowe:');
          for (final player in groupSession.players) {
            debugPrint('[group-score] $player: ${groupSession.scores[player] ?? 0} pkt');
          }
        }
      }
      _guessTimer
        ..stop()
        ..reset();
      if (remainingTargets.isNotEmpty) {
        _guessTimer.start();
      } else {
        _roundTimer.stop();
      }

      final districtResult = !_districtModeEnabled
          ? ''
          : targetDistrict == null
          ? ' • Nie znaleziono dzielnicy celu.'
          : selectedDistrict == DzielniceBoundaryLayer.unknownAnswer
          ? ' • Nie wiem (cel: $targetDistrict).'
          : districtPoints > 0
          ? ' • Dzielnica poprawna.'
          : ' • Błędna dzielnica (cel: $targetDistrict).';
      final scoreSummary = _districtModeEnabled && _hitModeEnabled
          ? 'Trafienie: ${result.hitPoints} pkt • Dzielnica: ${result.districtPoints} pkt • Suma: ${result.points} pkt.'
          : _hitModeEnabled
          ? 'Trafienie: ${result.hitPoints} pkt.'
          : _districtModeEnabled
          ? 'Dzielnica: ${result.districtPoints} pkt.'
          : 'Punktacja wyłączona: 0 pkt.';
      final message = remainingTargets.isEmpty
          ? 'Odległość: ${distanceKm.toStringAsFixed(2)} km • $scoreSummary$districtResult Wynik końcowy: ${result.totalScore} pkt.'
          : 'Odległość: ${distanceKm.toStringAsFixed(2)} km • $scoreSummary$districtResult';
      if (isGroupGameComplete) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
      } else {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmittingGuess = false);
      } else {
        _isSubmittingGuess = false;
      }
    }
  }

  Future<void> _renderSelectedPlaces() async {
    final mapboxMap = _mapboxMap;
    if (mapboxMap == null) return;
    final places = _placesForSelectedCategories(_placesByCategory, city: _selectedCity);

    await _mapMarkers.renderPlaces(
      mapboxMap,
      places.map((place) => place.point).toList(),
      showPlaces: _showPoints,
    );
  }

  CityAssetEntry? _entryForCity(String city) {
    for (final entry in _cityEntries) {
      if (entry.name == city) return entry;
    }
    return null;
  }

  Future<Map<String, List<MapPlace>>> _loadCityPlaces(String city) async {
    final entry = _entryForCity(city);
    final assetPath = entry?.jsonAsset;
    if (assetPath == null) {
      throw StateError('Brak zestawu miejsc dla miasta "$city".');
    }
    final decoded = jsonDecode(await rootBundle.loadString(assetPath));
    if (decoded is! Map<String, dynamic>) {
      throw FormatException('Plik $assetPath musi zawierać obiekt JSON.');
    }
    final categories = decoded['categories'];
    if (categories is! Map<String, dynamic>) {
      throw FormatException('Plik $assetPath musi zawierać obiekt "categories".');
    }
    final placesByCategory = <String, List<MapPlace>>{};
    for (final categoryEntry in categories.entries) {
      final places = categoryEntry.value;
      if (places is! List) {
        throw FormatException('Kategoria "${categoryEntry.key}" musi być listą miejsc.');
      }
      final categoryPlaces = <MapPlace>[];
      for (var index = 0; index < places.length; index++) {
        final place = places[index];
        if (place is! Map<String, dynamic>) {
          throw FormatException('Miejsce $index w kategorii "${categoryEntry.key}" jest nieprawidłowe.');
        }
        final name = place['name'];
        final latitude = place['lat'];
        final longitude = place['lng'];
        if (name is! String || latitude is! num || longitude is! num) {
          throw FormatException('Miejsce $index w kategorii "${categoryEntry.key}" ma nieprawidłową nazwę lub współrzędne.');
        }
        categoryPlaces.add(
          MapPlace(
            name: name,
            point: Point(
              coordinates: Position(longitude.toDouble(), latitude.toDouble()),
            ),
          ),
        );
      }
      placesByCategory[categoryEntry.key] = categoryPlaces;
    }
    return placesByCategory;
  }

  @override
  Widget build(BuildContext context) {
    final availablePlaceCount = _placesForSelectedCategories(_placesByCategory, city: _selectedCity).length;
    return MapInsiderUi(
      cityViewports: widget.cityViewports,
      mapViewBuilder: widget.mapViewBuilder,
      mapboxlayerKeys: _mapboxlayerKeys,
      selectedMapboxlayerKeys: _selectedMapboxlayerKeys,
      difficultyKeys: _categoryDataKeys.keys,
      selectedDifficulties: _selectedCategories,
      availablePlaceCount: availablePlaceCount,
      targetCount: _targetCount,
      remainingTargets: _remainingTargets,
      selectedTarget: _selectedTarget,
      isSubmittingGuess: _isSubmittingGuess,
      selectedCity: _selectedCity,
      showDistricts: _showDistricts,
      showPoints: _showPoints,
      districtModeEnabled: _districtModeEnabled,
      hitModeEnabled: _hitModeEnabled,
      districtNames: _districtModeEnabled && _entryForCity(_selectedCity)?.geoJsonAsset != null
          ? _dzielniceBoundaryLayer.districtNames
          : const [],
      selectedDistrict: _selectedDistrict,
      guessTimerScope: _guessTimerScope,
      timeLimitSeconds: _timeLimitSeconds,
      groupPlayers: _game.groupSession?.players ?? const [],
      groupCurrentPlayerIndex: _game.groupSession?.currentPlayerIndex ?? 0,
      groupScores: _game.groupSession?.scores ?? const {},
      completedGroupPlayerScore: _completedGroupPlayerScore,
      showGroupSummary: _showGroupSummary,
      onToggleCategory: _toggleCategory,
      onToggleMapboxlayer: _toggleMapboxlayer,
      onToggleDistricts: _toggleDistricts,
      onTogglePoints: _togglePoints,
      onToggleDistrictMode: _toggleDistrictMode,
      onToggleHitMode: _toggleHitMode,
      onSelectDistrict: _selectDistrict,
      onGuessTimerScopeChanged: (scope) => setState(() => _guessTimerScope = scope),
      onTimeLimitChanged: (seconds) => setState(() => _timeLimitSeconds = seconds),
      onStartGroup: _startGroup,
      onNextGroupPlayer: _advanceGroupPlayer,
      onShowGroupSummary: _showGroupSummaryBoard,
      onFinishGroup: _finishGroup,
      onPrepareNewRound: _prepareNewRound,
      onSelectTarget: _selectTarget,
      onSelectCity: _selectCity,
      onMapCreated: _onMapCreated,
      onStyleLoaded: _onStyleLoaded,
      session: widget.session,
      onLogin: widget.onLogin,
      onLogout: widget.onLogout,
      isAuthenticating: widget.isAuthenticating,
      authError: widget.authError,
    );
  }
}

class MyApp extends StatelessWidget {
  const MyApp({
    required this.configController,
    this.mapViewBuilder = buildMapboxMapView,
    super.key,
  });

  final AppConfigController configController;
  final MapViewBuilder mapViewBuilder;

  @override
  Widget build(BuildContext context) {
    return AppConfigScope(
      controller: configController,
      child: MaterialApp(
        title: 'MapInsider',
        theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue), useMaterial3: true),
        home: AuthGate(
          gameBuilder:
              ({
                required AuthSession? session,
                required Future<void> Function({
                  required String email,
                  required String password,
                  String? nickname,
                })
                onLogin,
                required Future<void> Function() onLogout,
                required bool isAuthenticating,
                required String? authError,
                required Key gameKey,
              }) => MapConfigLoader(
                key: gameKey,
                mapViewBuilder: mapViewBuilder,
                session: session,
                onLogin: onLogin,
                onLogout: session == null ? null : onLogout,
                isAuthenticating: isAuthenticating,
                authError: authError,
              ),
        ),
      ),
    );
  }
}

class AppConfig {
  const AppConfig({
    this.mapboxAccessToken = '',
    this.cityViewports = const {},
    this.isLoaded = false,
    this.error,
  });

  final String mapboxAccessToken;
  final Map<String, CameraViewportState> cityViewports;
  final bool isLoaded;
  final String? error;
}

class AppConfigController extends ChangeNotifier {
  AppConfig _config = const AppConfig();
  AppConfig get config => _config;

  bool _isLoading = false;

  Future<void> load() async {
    if (_isLoading) return;
    _isLoading = true;
    _config = AppConfig(
      isLoaded: false,
      mapboxAccessToken: _config.mapboxAccessToken,
      cityViewports: _config.cityViewports,
      error: null,
    );

    try {
      final files = await Future.wait([
        rootBundle.loadString('assets/config.json'),
        rootBundle.loadString('assets/cityviewports.json'),
      ]);
      final decodedConfig = jsonDecode(files[0]);
      if (decodedConfig is! Map<String, dynamic>) {
        throw const FormatException('Plik config.json musi zawierać obiekt JSON.');
      }
      final rawToken = decodedConfig['mapbox_access_token'];
      if (rawToken != null && rawToken is! String) {
        throw const FormatException('Token Mapbox w config.json musi być tekstem.');
      }
      final token = (rawToken as String? ?? '').trim();
      _config = AppConfig(
        mapboxAccessToken: token,
        cityViewports: _decodeCityViewports(files[1]),
        isLoaded: true,
      );
    } catch (e) {
      _config = AppConfig(
        mapboxAccessToken: _config.mapboxAccessToken,
        cityViewports: _config.cityViewports,
        isLoaded: true,
        error: e.toString(),
      );
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}

class AppConfigScope extends InheritedNotifier<AppConfigController> {
  const AppConfigScope({
    required AppConfigController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  static AppConfig of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppConfigScope>();
    assert(scope != null, 'Brak AppConfigScope w drzewie widgetów');
    return scope!.notifier!.config;
  }
}

void main() async {
  // Inicjalizacje platformowe Fluttera (wymagane przed operacjami asynchronicznymi w main)
  WidgetsFlutterBinding.ensureInitialized();

  // 1. Błędy z drzewa widgetów Fluttera
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('FLUTTER ERROR: ${details.exceptionAsString()}');
  };

  // 2. Niejawne błędy asynchroniczne (np. z Future, Timer, Mapbox)
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    debugPrint('ASYNC ERROR: $error\n$stack');
    return true; // zapobiega twardemu zatrzymaniu
  };

  final configController = AppConfigController()..load();
  runApp(MyApp(configController: configController));
}
