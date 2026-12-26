/// Rules, number drawing, scoring and a solver for a Countdown-style
/// numbers round (the puzzle at the heart of Addo).
library;

import 'dart:math';

/// The four large numbers, one of each.
const List<int> largeNumbers = [25, 50, 75, 100];

/// The arithmetic operators, in the order they are shown.
const List<String> operators = ['+', '−', '×', '÷'];

/// How many numbers are drawn each round.
const int numbersPerRound = 6;

/// One arithmetic step: `left op right = result`.
class Move {
  const Move(this.left, this.op, this.right, this.result);

  final int left;
  final String op;
  final int right;
  final int result;

  @override
  String toString() => '$left $op $right = $result';
}

/// The best answer found for a round.
class Solution {
  const Solution(this.value, this.moves, this.target);

  final int value;
  final List<Move> moves;
  final int target;

  int get distance => (value - target).abs();
  bool get isExact => distance == 0;
}

/// Applies [op] to [a] and [b]. Returns null when the move is not allowed:
/// every intermediate result must be a positive whole number.
int? combine(int a, String op, int b) {
  switch (op) {
    case '+':
      return a + b;
    case '−':
      return a > b ? a - b : null;
    case '×':
      return a * b;
    case '÷':
      return (b != 0 && a % b == 0) ? a ~/ b : null;
  }
  return null;
}

/// Draws [largeCount] large numbers (0–4) and fills the rest of the six
/// with small numbers. The small pool holds two of each number from 1 to 10.
List<int> drawNumbers(int largeCount, Random rng) {
  if (largeCount < 0 || largeCount > largeNumbers.length) {
    throw RangeError.range(largeCount, 0, largeNumbers.length, 'largeCount');
  }
  final large = List.of(largeNumbers)..shuffle(rng);
  final small = [
    for (var n = 1; n <= 10; n++) ...[n, n],
  ]..shuffle(rng);
  return [
    ...large.take(largeCount),
    ...small.take(numbersPerRound - largeCount),
  ];
}

/// A random target from 100 to 999.
int drawTarget(Random rng) => 100 + rng.nextInt(900);

/// Points for finishing [value] away from [target]: 10 for exact,
/// 7 within 5, 5 within 10, otherwise 0.
int scoreFor(int target, int value) {
  final d = (target - value).abs();
  if (d == 0) return 10;
  if (d <= 5) return 7;
  if (d <= 10) return 5;
  return 0;
}

/// Finds the shortest exact solution if one exists, otherwise the closest
/// reachable value.
Solution solve(List<int> numbers, int target) {
  if (numbers.isEmpty) return Solution(0, const [], target);
  if (numbers.contains(target)) return Solution(target, const [], target);
  // Iterative deepening: the first exact answer found is a shortest one.
  for (var depth = 1; depth < numbers.length; depth++) {
    final moves = _exactWithin(numbers, target, depth);
    if (moves != null) return Solution(target, moves, target);
  }
  return _closest(numbers, target);
}

/// An exact answer using at most [maxMoves] moves, or null.
List<Move>? _exactWithin(List<int> numbers, int target, int maxMoves) {
  final seen = <String>{};
  final moves = <Move>[];

  bool search(List<int> nums, int left) {
    if (left == 0) return false;
    final key = '${(List.of(nums)..sort()).join(',')}|$left';
    if (!seen.add(key)) return false;
    for (var i = 0; i < nums.length; i++) {
      for (var j = i + 1; j < nums.length; j++) {
        final a = nums[i] >= nums[j] ? nums[i] : nums[j];
        final b = nums[i] >= nums[j] ? nums[j] : nums[i];
        for (final op in operators) {
          if ((op == '×' || op == '÷') && b == 1) continue;
          final r = combine(a, op, b);
          if (r == null) continue;
          if ((op == '−' || op == '÷') && r == b) continue;
          moves.add(Move(a, op, b, r));
          if (r == target) return true;
          final next = <int>[
            for (var k = 0; k < nums.length; k++)
              if (k != i && k != j) nums[k],
            r,
          ];
          if (next.length > 1 && search(next, left - 1)) return true;
          moves.removeLast();
        }
      }
    }
    return false;
  }

  return search(List.of(numbers), maxMoves) ? List.of(moves) : null;
}

/// No exact answer exists: the closest reachable value, preferring fewer
/// moves among equally close answers found.
Solution _closest(List<int> numbers, int target) {

  var bestValue = numbers.first;
  for (final n in numbers) {
    if ((n - target).abs() < (bestValue - target).abs()) bestValue = n;
  }
  var bestMoves = <Move>[];
  if (bestValue == target) return Solution(bestValue, bestMoves, target);

  final seen = <String>{};
  final moves = <Move>[];

  bool search(List<int> nums) {
    for (var i = 0; i < nums.length; i++) {
      for (var j = i + 1; j < nums.length; j++) {
        final a = nums[i] >= nums[j] ? nums[i] : nums[j];
        final b = nums[i] >= nums[j] ? nums[j] : nums[i];
        for (final op in operators) {
          // Multiplying or dividing by 1 never helps.
          if ((op == '×' || op == '÷') && b == 1) continue;
          final r = combine(a, op, b);
          if (r == null) continue;
          // A result equal to b is the same as just discarding a.
          if ((op == '−' || op == '÷') && r == b) continue;

          moves.add(Move(a, op, b, r));
          final d = (r - target).abs();
          final bd = (bestValue - target).abs();
          if (d < bd || (d == bd && moves.length < bestMoves.length)) {
            bestValue = r;
            bestMoves = List.of(moves);
          }
          if (d == 0) return true;

          final next = <int>[
            for (var k = 0; k < nums.length; k++)
              if (k != i && k != j) nums[k],
            r,
          ];
          if (next.length > 1) {
            final key = (List.of(next)..sort()).join(',');
            if (seen.add(key) && search(next)) return true;
          }
          moves.removeLast();
        }
      }
    }
    return false;
  }

  search(List.of(numbers));
  return Solution(bestValue, bestMoves, target);
}
