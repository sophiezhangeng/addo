import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:numbers_round/levels.dart';
import 'package:numbers_round/numbers_game.dart';
import 'package:numbers_round/progress.dart';

void main() {
  test('path shape: 7 units of 6 levels of 3 puzzles, tutorial first', () {
    expect(allUnits, hasLength(7));
    expect(allUnits.first.title, 'Meet the Giants');
    expect(allUnits.first.levels.first.isTutorial, isTrue);
    for (final unit in allUnits) {
      expect(unit.levels, hasLength(6), reason: unit.title);
      expect(unit.levels.last.boss, isTrue);
      for (final level in unit.levels) {
        expect(level.puzzles, hasLength(3));
        if (level != allUnits.first.levels.first) {
          expect(level.isTutorial, isFalse);
        }
      }
    }
  });

  test('win margin tightens: 10, then 5, then exact', () {
    expect([for (final u in allUnits) u.winMargin], [10, 10, 5, 5, 0, 0, 0]);
  });

  test('par is the fewest moves to the best possible answer', () {
    for (final unit in allUnits) {
      for (final level in unit.levels) {
        for (final p in level.puzzles) {
          final s = solve(p.numbers, p.target);
          // Only the tutorial has a puzzle with no exact answer.
          if (!level.isTutorial) {
            expect(s.isExact, isTrue, reason: '${p.numbers} → ${p.target}');
          }
          expect(s.moves, hasLength(p.par),
              reason: '${p.numbers} → ${p.target}');
        }
      }
    }
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('stars: one per exact answer', () {
    const exact = PuzzleResult(exact: true);
    const close = PuzzleResult(exact: false);
    expect(starsFor([close, close, close]), 0);
    expect(starsFor([exact, close, exact]), 2);
    expect(starsFor([exact, exact, exact]), 3);
  });

  test('a level passed with 0 stars still unlocks the next', () async {
    final p = Progress.memory();
    await p.recordLevel(0, 0, 0);
    expect(p.isPassed(0, 0), isTrue);
    expect(p.isUnlocked(0, 1), isTrue);
  });

  test('mid-level progress is remembered, then cleared on finish', () async {
    final p = Progress.memory();
    await p.savePartial(0, 1, [true]);
    expect(p.partialFor(0, 1), [true]);
    await p.savePartial(0, 1, [true, false]);
    expect(p.partialFor(0, 1), [true, false]);
    await p.recordLevel(0, 1, 1);
    expect(p.partialFor(0, 1), isEmpty);
  });

  test('progress unlocks levels in order and via placement', () async {
    final p = Progress.memory();
    expect(p.isUnlocked(0, 0), isTrue);
    expect(p.isUnlocked(0, 1), isFalse);
    expect(p.currentLevel, (0, 0));

    await p.recordLevel(0, 0, 1);
    expect(p.isUnlocked(0, 1), isTrue);
    expect(p.isUnlocked(1, 0), isFalse);

    await p.placeInto(3);
    expect(p.isUnlocked(2, 5), isTrue);
    expect(p.isUnlocked(3, 0), isTrue);
    expect(p.isUnlocked(3, 1), isFalse);
    expect(p.furthestUnit, 3);

    // Stars only ever go up.
    await p.recordLevel(3, 0, 3);
    await p.recordLevel(3, 0, 1);
    expect(p.starsFor(3, 0), 3);
  });

  test('saved progress resets when the levels change; purchases stay',
      () async {
    SharedPreferences.setMockInitialValues({
      'levels_fingerprint': 'an-older-layout',
      'level_stars': ['0-0:3', '1-1:2'],
      'answers_unlocked': true,
    });
    final p = await Progress.load();
    expect(p.starsFor(0, 0), 0);
    expect(p.isUnlocked(1, 2), isFalse);
    expect(p.answersUnlocked, isTrue);

    // Same layout next launch: progress is kept.
    await p.recordLevel(0, 0, 2);
    final again = await Progress.load();
    expect(again.starsFor(0, 0), 2);
  });
}
