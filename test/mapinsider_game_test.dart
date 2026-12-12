import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mapinsider/mapinsider_game.dart';

void main() {
  test('GroupGameSession validates players and records scores in turn order', () {
    final group = GroupGameSession([' Ada ', 'Bartek']);

    expect(group.players, ['Ada', 'Bartek']);
    expect(group.currentPlayer, 'Ada');
    expect(group.isLastPlayer, isFalse);
    expect(() => GroupGameSession(['Ada', 'ada']), throwsArgumentError);
    expect(() => group.advanceToNextPlayer(), throwsStateError);

    group.recordCurrentPlayerScore(120);
    group.advanceToNextPlayer();
    expect(group.currentPlayer, 'Bartek');
    expect(group.isLastPlayer, isTrue);
    group.recordCurrentPlayerScore(90);

    expect(group.scores, {'Ada': 120, 'Bartek': 90});
    expect(() => group.advanceToNextPlayer(), throwsStateError);
  });

  test('group scoring ranks Adam, Ewa, and Julia by their guess accuracy', () {
    final group = GroupGameSession(['Adam', 'Ewa', 'Julia']);

    void playRound(List<double> guessDistancesMeters) {
      final game = TopoGuessGame(random: Random(1));
      for (final distanceMeters in guessDistancesMeters) {
        game.submitPlaceGuess(
          targetLat: 0,
          targetLon: 0,
          userLat: distanceMeters / 6371000 * 180 / pi,
          userLon: 0,
          elapsed: Duration.zero,
          isFinalGuess: false,
        );
      }

      group.recordCurrentPlayerScore(game.score);
      if (!group.isLastPlayer) group.advanceToNextPlayer();
    }

    playRound([500]);
    playRound([200]);
    playRound([1, 600, 1000]);

    expect(group.scores, {'Adam': 50, 'Ewa': 80, 'Julia': 140});
    final rankedScores = group.scores.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    expect(rankedScores.map((entry) => entry.key), ['Julia', 'Ewa', 'Adam']);
    expect(rankedScores.map((entry) => entry.value), [140, 80, 50]);
  });

  test('group scoring sums five guesses for each player', () {
    final group = GroupGameSession(['Adam', 'Ewa', 'Marcin']);
    final guessesByPlayer = {
      'Adam': [13, 30, 1, 0, 22],
      'Ewa': [32, 21, 0, 3, 0],
      'Marcin': [0, 17, 11, 5, 1],
    };

    for (final entry in guessesByPlayer.entries) {
      final game = TopoGuessGame(random: Random(1));
      for (var index = 0; index < entry.value.length; index++) {
        final expectedPoints = entry.value[index];
        final distanceMeters = (100 - expectedPoints) * 10.0;
        final result = game.submitPlaceGuess(
          targetLat: 0,
          targetLon: 0,
          userLat: distanceMeters / 6371000 * 180 / pi,
          userLon: 0,
          elapsed: Duration.zero,
          isFinalGuess: index == entry.value.length - 1,
        );

        expect(result.points, expectedPoints);
      }

      expect(group.currentPlayer, entry.key);
      group.recordCurrentPlayerScore(game.score);
      if (!group.isLastPlayer) group.advanceToNextPlayer();
    }

    expect(group.scores, {'Adam': 66, 'Ewa': 56, 'Marcin': 34});
  });

  test('chooseRandomTargets returns the requested number without duplicates', () {
    final game = TopoGuessGame(random: Random(1));

    final targets = game.chooseRandomTargets(
      category: 'beginner',
      count: 3,
      categoryDataKeys: {'beginner': 'basic'},
      placesByCategory: {
        'basic': ['one', 'two', 'three', 'four'],
      },
    );

    expect(targets, hasLength(3));
    expect(targets.toSet(), hasLength(3));
    expect(
      () => game.chooseRandomTargets(
        category: 'beginner',
        count: 5,
        categoryDataKeys: {'beginner': 'basic'},
        placesByCategory: {
          'basic': ['one', 'two', 'three', 'four'],
        },
      ),
      throwsRangeError,
    );
  });

  test('startNewRound resets game state and clamps count to available places', () {
    final game = TopoGuessGame(random: Random(1));
    game.submitGuess(0, 0);

    final targets = game.startNewRound(
      categories: ['beginner'],
      targetCount: 3,
      categoryDataKeys: {'beginner': 'basic'},
      placesByCategory: {
        'basic': ['one', 'two'],
      },
    );

    expect(targets, hasLength(2));
    expect(game.score, 0);
    expect(game.attempts, 0);
    expect(game.gameOver, isFalse);
    expect(game.log, hasLength(1));
  });

  test('startNewRound combines places from selected categories', () {
    final game = TopoGuessGame(random: Random(1));
    const placesByCategory = {
      'basic': ['one', 'two'],
      'advanced': ['three', 'four'],
    };

    final targets = game.startNewRound(
      categories: ['beginner', 'advanced'],
      targetCount: 4,
      categoryDataKeys: {'beginner': 'basic', 'advanced': 'advanced'},
      placesByCategory: placesByCategory,
    );

    expect(targets, hasLength(4));
    expect(targets.toSet(), placesByCategory.values.expand((places) => places).toSet());
  });

  test('startNewRound returns no targets when no categories are selected', () {
    final game = TopoGuessGame(random: Random(1));

    final targets = game.startNewRound(
      categories: [],
      targetCount: 1,
      categoryDataKeys: {'beginner': 'basic'},
      placesByCategory: {
        'basic': ['one'],
      },
    );

    expect(targets, isEmpty);
  });

  test('startNewRound resets game state when no places are available', () {
    final game = TopoGuessGame(random: Random(1));
    game.submitGuess(0, 0);

    final targets = game.startNewRound(
      categories: ['beginner'],
      targetCount: 1,
      categoryDataKeys: {'beginner': 'basic'},
      placesByCategory: null,
    );

    expect(targets, isEmpty);
    expect(game.score, 0);
    expect(game.attempts, 0);
    expect(game.gameOver, isFalse);
    expect(game.log, hasLength(1));
  });

  test('submitPlaceGuess reduces points to zero after 30 seconds', () {
    final game = TopoGuessGame(random: Random(1));

    final onTime = game.submitPlaceGuess(
      targetLat: 0,
      targetLon: 0,
      userLat: 0,
      userLon: 0,
      elapsed: Duration.zero,
      isFinalGuess: false,
    );
    final halfway = game.submitPlaceGuess(
      targetLat: 0,
      targetLon: 0,
      userLat: 0,
      userLon: 0,
      elapsed: const Duration(seconds: 15),
      isFinalGuess: false,
    );
    final late = game.submitPlaceGuess(
      targetLat: 0,
      targetLon: 0,
      userLat: 0,
      userLon: 0,
      elapsed: const Duration(seconds: 30),
      isFinalGuess: true,
    );

    expect(onTime.points, 100);
    expect(halfway.points, 50);
    expect(late.points, 0);
    expect(late.totalScore, 150);
    expect(game.gameOver, isTrue);
  });

  test('submitPlaceGuess uses the configured time limit', () {
    final game = TopoGuessGame(random: Random(1));

    final halfway = game.submitPlaceGuess(
      targetLat: 0,
      targetLon: 0,
      userLat: 0,
      userLon: 0,
      elapsed: const Duration(seconds: 30),
      isFinalGuess: false,
      timeLimit: const Duration(seconds: 60),
    );

    expect(halfway.hitPoints, 50);
  });

  test('submitPlaceGuess adds district points and keeps the total score nonnegative', () {
    final game = TopoGuessGame(random: Random(1));

    final correctDistrict = game.submitPlaceGuess(
      targetLat: 0,
      targetLon: 0,
      userLat: 0,
      userLon: 0,
      elapsed: Duration.zero,
      isFinalGuess: false,
      districtPoints: 50,
    );
    final incorrectDistrict = game.submitPlaceGuess(
      targetLat: 0,
      targetLon: 0,
      userLat: 0,
      userLon: 0,
      elapsed: Duration.zero,
      isFinalGuess: false,
      districtPoints: -50,
    );
    final unknownDistrict = TopoGuessGame(random: Random(1)).submitPlaceGuess(
      targetLat: 0,
      targetLon: 0,
      userLat: 0,
      userLon: 0,
      elapsed: const Duration(seconds: 30),
      isFinalGuess: false,
      districtPoints: -50,
    );

    expect(correctDistrict.points, 150);
    expect(correctDistrict.hitPoints, 100);
    expect(correctDistrict.districtPoints, 50);
    expect(correctDistrict.totalScore, 150);
    expect(incorrectDistrict.points, 50);
    expect(incorrectDistrict.hitPoints, 100);
    expect(incorrectDistrict.districtPoints, -50);
    expect(incorrectDistrict.totalScore, 200);
    expect(unknownDistrict.points, -50);
    expect(unknownDistrict.totalScore, 0);
  });

  test('submitPlaceGuess scores only the enabled game mode', () {
    final game = TopoGuessGame(random: Random(1));

    final districtOnly = game.submitPlaceGuess(
      targetLat: 0,
      targetLon: 0,
      userLat: 0,
      userLon: 0,
      elapsed: Duration.zero,
      isFinalGuess: false,
      hitModeEnabled: false,
      districtPoints: 50,
    );

    expect(districtOnly.hitPoints, 0);
    expect(districtOnly.districtPoints, 50);
    expect(districtOnly.points, 50);
    expect(districtOnly.totalScore, 50);
  });

  test('districtGuessPoints rewards correct answers and penalizes wrong or unknown answers', () {
    expect(
      TopoGuessGame.districtGuessPoints(selectedDistrict: 'Wola', targetDistrict: 'Wola'),
      TopoGuessGame.districtGuessBonus,
    );
    expect(
      TopoGuessGame.districtGuessPoints(selectedDistrict: 'Ochota', targetDistrict: 'Wola'),
      -TopoGuessGame.districtGuessBonus,
    );
    expect(
      TopoGuessGame.districtGuessPoints(selectedDistrict: 'Nie wiem', targetDistrict: 'Wola'),
      -TopoGuessGame.districtGuessBonus,
    );
    expect(
      TopoGuessGame.districtGuessPoints(selectedDistrict: null, targetDistrict: 'Wola'),
      0,
    );
    expect(
      TopoGuessGame.districtGuessPoints(selectedDistrict: 'Wola', targetDistrict: null),
      0,
    );
  });
}
