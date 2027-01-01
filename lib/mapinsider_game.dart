import 'dart:developer' as developer;
import 'dart:math';

enum GuessTimerScope { round, place }

final class PlaceGuessResult {
  const PlaceGuessResult({
    required this.distanceMeters,
    required this.hitPoints,
    required this.districtPoints,
    required this.points,
    required this.totalScore,
  });

  final double distanceMeters;
  final int hitPoints;
  final int districtPoints;
  final int points;
  final int totalScore;
}

final class GroupGameSession {
  GroupGameSession(Iterable<String> playerNames) : players = _validatePlayerNames(playerNames);

  final List<String> players;
  final Map<String, int> _scores = {};
  int _currentPlayerIndex = 0;

  int get currentPlayerIndex => _currentPlayerIndex;
  String get currentPlayer => players[_currentPlayerIndex];
  bool get isLastPlayer => _currentPlayerIndex == players.length - 1;
  bool get hasCompletedCurrentPlayer => _scores.containsKey(currentPlayer);
  Map<String, int> get scores => Map.unmodifiable(_scores);

  void recordCurrentPlayerScore(int score) {
    if (hasCompletedCurrentPlayer) {
      throw StateError('The current group player already has a score.');
    }
    _scores[currentPlayer] = score;
  }

  void advanceToNextPlayer() {
    if (!hasCompletedCurrentPlayer) {
      throw StateError('The current group player has not completed their game.');
    }
    if (isLastPlayer) {
      throw StateError('There is no next group player.');
    }
    _currentPlayerIndex++;
  }

  static List<String> _validatePlayerNames(Iterable<String> playerNames) {
    final players = playerNames.map((name) => name.trim()).toList();
    if (players.length < 2) {
      throw ArgumentError.value(players, 'playerNames', 'At least two players are required.');
    }
    if (players.any((name) => name.isEmpty)) {
      throw ArgumentError.value(players, 'playerNames', 'Player names cannot be empty.');
    }

    final normalizedNames = <String>{};
    for (final player in players) {
      if (!normalizedNames.add(player.toLowerCase())) {
        throw ArgumentError.value(players, 'playerNames', 'Player names must be unique.');
      }
    }
    return List.unmodifiable(players);
  }
}

class TopoGuessGame {
  final double targetLat;
  final double targetLon;
  final String targetName;
  final Random _random;

  static const int initialTargetCount = 5;
  static const int districtGuessBonus = 50;
  static const int defaultTimeLimitSeconds = 60;
  static const int defaultMaxDistanceMeters = 5000;

  static List<String> _buildInitialLog() => [
    "Rozpoczęto grę topograficzną z Mapbox!",
    "initialTargetCount: $initialTargetCount",
    "districtGuessBonus: $districtGuessBonus",
    "defaultTimeLimitSeconds: $defaultTimeLimitSeconds",
    "defaultMaxDistanceMeters: $defaultMaxDistanceMeters",
  ];

  static int districtGuessPoints({
    required String? selectedDistrict,
    required String? targetDistrict,
  }) {
    if (selectedDistrict == null || targetDistrict == null) return 0;
    return selectedDistrict == targetDistrict ? districtGuessBonus : -districtGuessBonus;
  }

  static int _distanceDeviationPoints(double distanceMeters) {
    return max(0, (((defaultMaxDistanceMeters - distanceMeters) / defaultMaxDistanceMeters) * 100).round());
  }

  int score = 0;
  int attempts = 0;
  bool gameOver = false;
  List<String> log = [];
  GroupGameSession? groupSession;

  TopoGuessGame({
    this.targetLat = 52.2297, // np. Pałac Kultury i Nauki w Warszawie
    this.targetLon = 21.0122,
    this.targetName = "Pałac Kultury i Nauki",
    Random? random,
  }) : _random = random ?? Random() {
    log = _buildInitialLog();
    developer.log(log.toString(), name: 'TopoGuessGame');
  }

/*
  List<T> chooseRandomTargets<T>({
    required String category,
    required int count,
    required Map<String, String> categoryDataKeys,
    required Map<String, List<T>> placesByCategory,
  }) {
    final dataKey = categoryDataKeys[category];
    if (dataKey == null) {
      throw StateError('Nieznana kategoria miejsc "$category".');
    }

    final places = placesByCategory[dataKey];
    if (places == null || places.isEmpty) {
      throw StateError('Brak miejsc do odgadnięcia dla kategorii "$category".');
    }
    if (count < 1 || count > places.length) {
      throw RangeError.range(count, 1, places.length, 'count');
    }

    final shuffledPlaces = List<T>.of(places)..shuffle(_random);
    return shuffledPlaces.take(count).toList();
  }
  */

  List<T> startNewRound<T>({
    required Iterable<String> categories,
    required int targetCount,
    required Map<String, String> categoryDataKeys,
    required Map<String, List<T>>? placesByCategory,
  }) {
    final places = <T>[];
    for (final category in categories) {
      final dataKey = categoryDataKeys[category];
      if (dataKey == null) {
        throw StateError('Nieznana kategoria miejsc "$category".');
      }

      places.addAll(placesByCategory?[dataKey] ?? []);
    }

    if (places.isEmpty) {
      reset();
      return [];
    }

    final count = targetCount.clamp(1, places.length).toInt();
    final shuffledPlaces = List<T>.of(places)..shuffle(_random);
    reset();
    return shuffledPlaces.take(count).toList();
  }

  List<T> prepareNewRound<T>({
    required Iterable<String> categories,
    required int targetCount,
    required Map<String, String> categoryDataKeys,
    required Map<String, List<T>>? placesByCategory,
  }) {
    return startNewRound(
      categories: categories,
      targetCount: targetCount,
      categoryDataKeys: categoryDataKeys,
      placesByCategory: placesByCategory,
    );
  }

  GroupGameSession startGroup(Iterable<String> playerNames) {
    return groupSession = GroupGameSession(playerNames);
  }

  void advanceGroupPlayer() {
    final session = groupSession;
    if (session == null) {
      throw StateError('Nie rozpoczęto gry grupowej.');
    }
    session.advanceToNextPlayer();
  }

  void finishGroup() {
    groupSession = null;
  }

  void reset() {
    score = 0;
    attempts = 0;
    gameOver = false;
    log = _buildInitialLog();
    developer.log(log.toString(), name: 'TopoGuessGame');
  }

  PlaceGuessResult submitPlaceGuess({
    required double targetLat,
    required double targetLon,
    required double userLat,
    required double userLon,
    required Duration elapsed,
    required bool isFinalGuess,
    Duration timeLimit = const Duration(seconds: defaultTimeLimitSeconds),
    bool hitModeEnabled = true,
    int districtPoints = 0,
  }) {
    if (timeLimit <= Duration.zero) {
      throw ArgumentError.value(timeLimit, 'timeLimit', 'Must be greater than zero.');
    }

    attempts++;
    final distanceMeters = _calculateDistance(targetLat, targetLon, userLat, userLon);
    final distancePoints = hitModeEnabled ? _distanceDeviationPoints(distanceMeters) : 0;
    // (0, (100 - (distanceMeters / 10)).round()) : 0;
    final timeMultiplier = (1 - elapsed.inMilliseconds / timeLimit.inMilliseconds).clamp(0.0, 1.0);
    final hitPoints = (distancePoints * timeMultiplier).round();
    final points = hitPoints + districtPoints;
    score = max(0, score + points);
    gameOver = isFinalGuess;

    final resultMsg = "Próba $attempts: Dystans to ${distanceMeters.toStringAsFixed(0)}m. Zdobyto: $points pkt.";
    log.add(resultMsg);

    return PlaceGuessResult(
      distanceMeters: distanceMeters,
      hitPoints: hitPoints,
      districtPoints: districtPoints,
      points: points,
      totalScore: score,
    );
  }

/*
  Map<String, dynamic> submitGuess(double userLat, double userLon) {
    attempts++;
    double distanceMeters = _calculateDistance(targetLat, targetLon, userLat, userLon);

    // Punktacja: im bliżej celu, tym więcej punktów
    int points = _distanceDeviationPoints(distanceMeters); // (0, (defaultMaxDistanceMeters - distanceMeters).round());
    score += points;

    String resultMsg = "Próba $attempts: Dystans to ${distanceMeters.toStringAsFixed(0)}m. Zdobyto: $points pkt.";
    log.add(resultMsg);

    if (distanceMeters < 50) {
      gameOver = true;
      log.add("Gratulacje! Cel został poprawnie zlokalizowany.");
    }

    return {
      "distance": distanceMeters,
      "points": points,
      "game_over": gameOver,
    };
  }
  */

  double _calculateDistance(double lat1, double lon1, double lat2, double lon2) {
    const double r = 6371000; // promień Ziemi w metrach
    double phi1 = lat1 * pi / 180;
    double phi2 = lat2 * pi / 180;
    double deltaPhi = (lat2 - lat1) * pi / 180;
    double deltaLambda = (lon2 - lon1) * pi / 180;

    double a = sin(deltaPhi / 2) * sin(deltaPhi / 2) + cos(phi1) * cos(phi2) * sin(deltaLambda / 2) * sin(deltaLambda / 2);
    double c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return r * c;
  }

/*
  Map<String, dynamic> getState() {
    return {
      "target_name": targetName,
      "score": score,
      "attempts": attempts,
      "game_over": gameOver,
      "log": log,
    };
  }
  */
}
