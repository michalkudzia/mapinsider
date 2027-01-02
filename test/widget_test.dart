// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.
//

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' show CameraViewportState, Point, Position;
import 'package:mapinsider/main.dart';
import 'package:mapinsider/mapinsider_game.dart';
import 'package:mapinsider/mapinsider_ui.dart';

void main() {
  testWidgets('Map screen builds with an injected map view', (WidgetTester tester) async {
    final viewport = CameraViewportState(
      center: Point(coordinates: Position(0, 0)),
      zoom: 1,
      bearing: 0,
      pitch: 0,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MapScreen(
          cityViewports: {'Warszawa': viewport},
          mapViewBuilder: (viewport, onMapCreated, onStyleLoaded) {
            return const SizedBox(key: ValueKey('fake-map'));
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.byKey(const ValueKey('fake-map')), findsOneWidget);
    expect(find.byTooltip('Ustawienia'), findsOneWidget);
    expect(find.text('Miejsca do zgadywania'), findsOneWidget);
    await tester.tap(find.byTooltip('Ustawienia'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-backdrop')), findsOneWidget);
    expect(find.text('Ustawienia'), findsOneWidget);
    expect(find.text('Zakres czasu'), findsOneWidget);
    expect(find.text('Runda'), findsOneWidget);
    expect(find.text('Miejsce'), findsOneWidget);
    expect(find.text('Czas'), findsOneWidget);
    expect(tester.widget<DropdownButton<int>>(find.byKey(const ValueKey('round-time-limit'))).value, 30);
    expect(find.text('Liczba miejsc'), findsNothing);
    expect(find.text('Zaloguj'), findsOneWidget);
    await tester.tap(find.text('Runda'));
    await tester.pumpAndSettle();
    expect(find.byType(RadioListTile<GuessTimerScope>), findsNWidgets(2));
    expect(
      tester.widget<RadioGroup<GuessTimerScope>>(find.byType(RadioGroup<GuessTimerScope>)).groupValue,
      GuessTimerScope.round,
    );
    final timeLimitDropdown = find.byKey(const ValueKey('round-time-limit'));
    await tester.tap(timeLimitDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('60 s').last);
    await tester.pumpAndSettle();
    expect(tester.widget<DropdownButton<int>>(timeLimitDropdown).value, 60);
    expect(find.text('Pokaż punkty'), findsOneWidget);
    expect(find.text('Pokaż dzielnice'), findsOneWidget);
    final pointsCheckbox = find.ancestor(
      of: find.text('Pokaż punkty'),
      matching: find.byType(CheckboxListTile),
    );
    expect(tester.widget<CheckboxListTile>(pointsCheckbox).value, isFalse);
    await tester.ensureVisible(find.text('Pokaż punkty'));
    await tester.tap(find.text('Pokaż punkty'));
    await tester.pumpAndSettle();
    expect(tester.widget<CheckboxListTile>(pointsCheckbox).value, isTrue);

    final districtsCheckbox = find.ancestor(
      of: find.text('Pokaż dzielnice'),
      matching: find.byType(CheckboxListTile),
    );
    expect(tester.widget<CheckboxListTile>(districtsCheckbox).value, isFalse);

    await tester.ensureVisible(find.text('Pokaż dzielnice'));
    await tester.tap(find.text('Pokaż dzielnice'));
    await tester.pumpAndSettle();
    expect(tester.widget<CheckboxListTile>(districtsCheckbox).value, isTrue);

    final districtModeCheckbox = find.ancestor(
      of: find.text('Dzielnica'),
      matching: find.byType(CheckboxListTile),
    );
    final hitModeCheckbox = find.ancestor(
      of: find.text('Trafienie'),
      matching: find.byType(CheckboxListTile),
    );
    expect(tester.widget<CheckboxListTile>(districtModeCheckbox).value, isTrue);
    expect(tester.widget<CheckboxListTile>(hitModeCheckbox).value, isTrue);

    await tester.drag(find.text('Pokaż dzielnice'), const Offset(0, -500));
    await tester.pumpAndSettle();
    final settlementLabelCheckbox = find.byKey(const ValueKey('mapbox-layer-settlement-subdivision-label'));
    final roadLabelCheckbox = find.byKey(const ValueKey('mapbox-layer-road-label'));
    expect(tester.widget<CheckboxListTile>(settlementLabelCheckbox).value, isTrue);
    expect(tester.widget<CheckboxListTile>(roadLabelCheckbox).value, isTrue);
    await tester.ensureVisible(roadLabelCheckbox);
    await tester.tap(roadLabelCheckbox);
    await tester.pumpAndSettle();
    expect(tester.widget<CheckboxListTile>(roadLabelCheckbox).value, isFalse);

    final backdropRect = tester.getRect(find.byKey(const ValueKey('settings-backdrop')));
    await tester.tapAt(Offset(backdropRect.left + 10, backdropRect.center.dy));
    await tester.pumpAndSettle();
  });

  testWidgets('target list stays visible and both selections can be changed', (WidgetTester tester) async {
    final viewport = CameraViewportState(
      center: Point(coordinates: Position(0, 0)),
      zoom: 1,
      bearing: 0,
      pitch: 0,
    );
    final target = MapPlace(
      name: 'Cel',
      point: Point(coordinates: Position(0, 0)),
    );
    String? selectedDistrict = 'Nie wiem';
    MapPlace? selectedTarget;
    List<String>? startedGroup;
    final otherTarget = MapPlace(
      name: 'Drugi cel',
      point: Point(coordinates: Position(1, 1)),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MapInsiderUi(
          cityViewports: {'Warszawa': viewport},
          mapViewBuilder: (viewport, onMapCreated, onStyleLoaded) => const SizedBox(),
          mapboxlayerKeys: const [],
          selectedMapboxlayerKeys: const {},
          difficultyKeys: const <String>[],
          selectedDifficulties: const <String>{},
          availablePlaceCount: 1,
          targetCount: 1,
          remainingTargets: [target, otherTarget],
          selectedTarget: target,
          isSubmittingGuess: false,
          selectedCity: 'Warszawa',
          showDistricts: false,
          showPoints: false,
          districtModeEnabled: true,
          hitModeEnabled: true,
          districtNames: const ['Wola', 'Ochota'],
          selectedDistrict: selectedDistrict,
          guessTimerScope: GuessTimerScope.place,
          timeLimitSeconds: 30,
          onToggleCategory: (category, selected) async {},
          onToggleMapboxlayer: (layer, selected) async {},
          onToggleDistricts: (showDistricts) async {},
          onTogglePoints: (showPoints) async {},
          onToggleDistrictMode: (enabled) async {},
          onToggleHitMode: (enabled) async {},
          onSelectDistrict: (district) => selectedDistrict = district,
          onGuessTimerScopeChanged: (scope) {},
          onTimeLimitChanged: (seconds) {},
          onStartGroup: (playerNames) async => startedGroup = playerNames,
          onPrepareNewRound: ({targetCount}) async {},
          onSelectTarget: (place) async {
            selectedTarget = place;
          },
          onSelectCity: (city) async {},
          onMapCreated: (map) async {},
          onStyleLoaded: (data) async {},
        ),
      ),
    );

    await tester.ensureVisible(find.text('Grupa'));
    await tester.tap(find.text('Grupa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dodaj gracza'));
    await tester.pumpAndSettle();
    final newPlayerEditable = find.descendant(
      of: find.byKey(const ValueKey('group-player-2')),
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(newPlayerEditable).focusNode.hasFocus, isTrue);
    await tester.tap(find.byTooltip('Usuń gracza 3'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('group-player-0')), ' Ada ');
    await tester.enterText(find.byKey(const ValueKey('group-player-1')), 'ada');
    await tester.tap(find.text('Rozpocznij'));
    await tester.pumpAndSettle();
    expect(find.text('Pseudonimy muszą być unikatowe.'), findsNWidgets(2));
    expect(startedGroup, isNull);
    await tester.enterText(find.byKey(const ValueKey('group-player-1')), 'Ola');
    await tester.tap(find.text('Rozpocznij'));
    await tester.pumpAndSettle();
    expect(startedGroup, ['Ada', 'Ola']);

    expect(find.text('Cel'), findsOneWidget);
    expect(find.text('Drugi cel'), findsOneWidget);
    expect(find.textContaining('Dzielnica celu'), findsOneWidget);
    expect(find.byType(RadioListTile<String>), findsNWidgets(2));
    await tester.ensureVisible(find.text('Drugi cel'));
    await tester.tap(find.text('Drugi cel'));
    await tester.pumpAndSettle();
    expect(selectedTarget, otherTarget);

    final districtDropdown = find.byType(DropdownButton<String>);
    final dropdown = tester.widget<DropdownButton<String>>(districtDropdown);
    expect(dropdown.value, 'Nie wiem');
    expect(dropdown.items!.first.value, 'Nie wiem');
    await tester.ensureVisible(districtDropdown);
    await tester.tap(districtDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wola').last);
    await tester.pumpAndSettle();
    expect(selectedDistrict, 'Wola');
  });

  testWidgets('group results advance to a ranked summary', (WidgetTester tester) async {
    var groupFinished = false;

    await tester.pumpWidget(
      MaterialApp(
        home: _GroupFlowHarness(onFinished: () => groupFinished = true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Wynik: Ada'), findsOneWidget);
    expect(find.text('Dalej'), findsOneWidget);
    await tester.tap(find.text('Dalej'));
    await tester.pumpAndSettle();
    expect(find.text('Wynik: Jan'), findsOneWidget);
    expect(find.text('Podsumowanie'), findsOneWidget);
    await tester.tap(find.text('Podsumowanie'));
    await tester.pumpAndSettle();
    expect(find.text('Podsumowanie grupy'), findsOneWidget);
    expect(find.text('50 pkt'), findsOneWidget);
    expect(find.text('25 pkt'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('group-score-Ada'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('group-score-Jan'))).dy),
    );
    await tester.tap(find.text('Zakończ'));
    await tester.pumpAndSettle();
    expect(groupFinished, isTrue);
  });
}

class _GroupFlowHarness extends StatefulWidget {
  const _GroupFlowHarness({required this.onFinished});

  final VoidCallback onFinished;

  @override
  State<_GroupFlowHarness> createState() => _GroupFlowHarnessState();
}

class _GroupFlowHarnessState extends State<_GroupFlowHarness> {
  final _players = ['Ada', 'Jan'];
  final _scores = {'Ada': 50};
  int _currentPlayerIndex = 0;
  int? _completedScore = 50;
  bool _showSummary = false;
  bool _groupActive = true;

  void _advancePlayer() {
    setState(() {
      _currentPlayerIndex++;
      _completedScore = 25;
      _scores['Jan'] = 25;
    });
  }

  void _openSummary() {
    setState(() => _showSummary = true);
  }

  void _finishGroup() {
    setState(() {
      _groupActive = false;
      _completedScore = null;
      _showSummary = false;
    });
    widget.onFinished();
  }

  @override
  Widget build(BuildContext context) {
    return _groupOverlayUi(
      groupPlayers: _groupActive ? _players : const [],
      groupCurrentPlayerIndex: _currentPlayerIndex,
      groupScores: _scores,
      completedGroupPlayerScore: _completedScore,
      showGroupSummary: _showSummary,
      onNextGroupPlayer: () async => _advancePlayer(),
      onShowGroupSummary: _openSummary,
      onFinishGroup: () async => _finishGroup(),
    );
  }
}

MapInsiderUi _groupOverlayUi({
  required List<String> groupPlayers,
  int groupCurrentPlayerIndex = 0,
  Map<String, int> groupScores = const {},
  int? completedGroupPlayerScore,
  bool showGroupSummary = false,
  Future<void> Function()? onNextGroupPlayer,
  VoidCallback? onShowGroupSummary,
  Future<void> Function()? onFinishGroup,
}) {
  final viewport = CameraViewportState(
    center: Point(coordinates: Position(0, 0)),
    zoom: 1,
    bearing: 0,
    pitch: 0,
  );
  return MapInsiderUi(
    cityViewports: {'Warszawa': viewport},
    mapViewBuilder: (viewport, onMapCreated, onStyleLoaded) => const SizedBox(),
    mapboxlayerKeys: const [],
    selectedMapboxlayerKeys: const {},
    difficultyKeys: const <String>[],
    selectedDifficulties: const <String>{},
    availablePlaceCount: 0,
    targetCount: 1,
    remainingTargets: const [],
    selectedTarget: null,
    isSubmittingGuess: false,
    selectedCity: 'Warszawa',
    showDistricts: false,
    showPoints: false,
    districtModeEnabled: true,
    hitModeEnabled: true,
    districtNames: const [],
    selectedDistrict: null,
    guessTimerScope: GuessTimerScope.place,
    timeLimitSeconds: 30,
    groupPlayers: groupPlayers,
    groupCurrentPlayerIndex: groupCurrentPlayerIndex,
    groupScores: groupScores,
    completedGroupPlayerScore: completedGroupPlayerScore,
    showGroupSummary: showGroupSummary,
    onToggleCategory: (category, selected) async {},
    onToggleMapboxlayer: (layer, selected) async {},
    onToggleDistricts: (showDistricts) async {},
    onTogglePoints: (showPoints) async {},
    onToggleDistrictMode: (enabled) async {},
    onToggleHitMode: (enabled) async {},
    onSelectDistrict: (district) {},
    onGuessTimerScopeChanged: (scope) {},
    onTimeLimitChanged: (seconds) {},
    onNextGroupPlayer: onNextGroupPlayer,
    onShowGroupSummary: onShowGroupSummary,
    onFinishGroup: onFinishGroup,
    onPrepareNewRound: ({targetCount}) async {},
    onSelectTarget: (place) async {},
    onSelectCity: (city) async {},
    onMapCreated: (map) async {},
    onStyleLoaded: (data) async {},
  );
}
