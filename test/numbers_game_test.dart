import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:numbers_round/numbers_game.dart';

/// Checks that [s] only uses [numbers] (each at most once) and legal moves.
void expectValid(Solution s, List<int> numbers) {
  final pool = List.of(numbers);
  for (final m in s.moves) {
    expect(pool.remove(m.left), isTrue, reason: '$m uses a missing number');
    expect(pool.remove(m.right), isTrue, reason: '$m uses a missing number');
    expect(combine(m.left, m.op, m.right), m.result, reason: '$m is wrong');
    pool.add(m.result);
  }
  if (s.moves.isEmpty) {
    expect(numbers, contains(s.value));
  } else {
    expect(s.moves.last.result, s.value);
  }
}

void main() {
  test('combine enforces positive whole-number results', () {
    expect(combine(7, '+', 3), 10);
    expect(combine(7, '−', 3), 4);
    expect(combine(3, '−', 7), isNull);
    expect(combine(3, '−', 3), isNull);
    expect(combine(7, '×', 3), 21);
    expect(combine(9, '÷', 3), 3);
    expect(combine(7, '÷', 3), isNull);
  });

  test('drawNumbers respects the large/small pools', () {
    final rng = Random(1);
    for (var large = 0; large <= 4; large++) {
      final nums = drawNumbers(large, rng);
      expect(nums, hasLength(6));
      expect(nums.where(largeNumbers.contains), hasLength(large));
      for (final n in nums.where((n) => !largeNumbers.contains(n))) {
        expect(n, inInclusiveRange(1, 10));
        expect(nums.where((x) => x == n).length, lessThanOrEqualTo(2));
      }
    }
    expect(() => drawNumbers(5, rng), throwsRangeError);
  });

  test('drawTarget is always three digits', () {
    final rng = Random(2);
    for (var i = 0; i < 1000; i++) {
      expect(drawTarget(rng), inInclusiveRange(100, 999));
    }
  });

  test('scoreFor uses 10 / 7 / 5 / 0', () {
    expect(scoreFor(500, 500), 10);
    expect(scoreFor(500, 495), 7);
    expect(scoreFor(500, 510), 5);
    expect(scoreFor(500, 511), 0);
  });

  test('solves the famous 952', () {
    const nums = [100, 75, 50, 25, 6, 3];
    final s = solve(nums, 952);
    expect(s.isExact, isTrue);
    expectValid(s, nums);
  });

  test('finds the closest value when no exact answer exists', () {
    const nums = [1, 1, 2, 2, 3, 3];
    final s = solve(nums, 999);
    expect(s.isExact, isFalse);
    expectValid(s, nums);
    // The largest reachable value is (2+1) × (2+1) × 3 × 3 = 81.
    expect(s.value, 81);
  });

  test('random rounds always produce valid solutions', () {
    final rng = Random(3);
    for (var i = 0; i < 30; i++) {
      final nums = drawNumbers(rng.nextInt(5), rng);
      final s = solve(nums, drawTarget(rng));
      expectValid(s, nums);
    }
  });
}
