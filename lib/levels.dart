/// The level path: units of levels of puzzles, plus scoring rules.
library;

import 'levels_data.dart';

export 'levels_data.dart' show allUnits, levelsFingerprint;

/// One puzzle: the numbers, the target, and the fewest moves an exact
/// answer needs (or, if none exists, the closest possible answer needs).
class PuzzleData {
  const PuzzleData(this.numbers, this.target, {required this.par, this.hint});

  final List<int> numbers;
  final int target;
  final int par;

  /// Coaching text shown above the board (used by the intro level).
  final String? hint;
}

class LevelData {
  const LevelData({required this.puzzles, this.boss = false});

  final List<PuzzleData> puzzles;
  final bool boss;

  /// The guided lesson (Unit 1, lesson 1): its puzzles carry tips.
  bool get isTutorial => puzzles.any((p) => p.hint != null);
}

class UnitData {
  const UnitData({
    required this.number,
    required this.title,
    required this.skill,
    required this.winMargin,
    required this.levels,
  });

  final int number;
  final String title;
  final String skill;
  final List<LevelData> levels;

  /// How far from the best possible answer still counts as a win.
  /// Lenient for beginners, exact-only for the later units.
  final int winMargin;

  String get marginLabel => winMargin == 0
      ? 'Exact answers only'
      : 'Within $winMargin counts as a win';
}

/// The win margin for the unit at [index] in [allUnits]
/// (Practice uses the furthest unit's).
int winMarginForUnit(int index) => allUnits[index].winMargin;

/// How one puzzle in a level went (its winning attempt).
class PuzzleResult {
  const PuzzleResult({required this.exact});

  /// Hit the best possible answer (a reveal first doesn't matter).
  final bool exact;
}

/// One star per puzzle answered exactly (best possible counts as exact).
int starsFor(List<PuzzleResult> results) =>
    results.where((r) => r.exact).length;
