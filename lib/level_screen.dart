import 'package:material_ui/material_ui.dart';

import 'ads.dart';
import 'app_config.dart';
import 'board.dart';
import 'levels.dart';
import 'numbers_game.dart';
import 'progress.dart';
import 'seasons.dart';
import 'share.dart';
import 'store.dart';

/// Plays one level: its puzzles in a row, Duolingo-style.
///
/// In placement-test mode ([testForUnit] set), a miss ends the test, and
/// winning every puzzle unlocks [testForUnit].
class LevelScreen extends StatefulWidget {
  const LevelScreen({
    super.key,
    required this.progress,
    required this.unit,
    required this.level,
    this.testForUnit,
  });

  final Progress progress;

  /// The unit and level whose puzzles are played.
  final int unit;
  final int level;

  final int? testForUnit;

  @override
  State<LevelScreen> createState() => _LevelScreenState();
}

enum _Stage { playing, won, missed, complete, testFailed }

class _LevelScreenState extends State<LevelScreen> {
  late final UnitData _unit = allUnits[widget.unit];
  late final LevelData _level = _unit.levels[widget.level];
  bool get _isTest => widget.testForUnit != null;

  int _index = 0;
  int _attempt = 0;
  _Stage _stage = _Stage.playing;

  /// Whether the best answer is showing on the current result.
  bool _showBest = false;
  final List<PuzzleResult> _results = [];
  final Map<int, Solution> _solutions = {};

  BoardResult? _last;
  int _stars = 0;

  /// While replaying a puzzle the player already won, its earlier result
  /// is kept here so a worse replay never costs them anything.
  PuzzleResult? _kept;

  PuzzleData get _puzzle => _level.puzzles[_index];

  @override
  void initState() {
    super.initState();
    // Resume an unfinished level where the player left off.
    if (!_isTest) {
      final solved = widget.progress.partialFor(widget.unit, widget.level);
      if (solved.length < _level.puzzles.length) {
        _results.addAll([for (final e in solved) PuzzleResult(exact: e)]);
        _index = solved.length;
      }
    }
  }

  String get _where => _level.isTutorial
      ? 'Addo · How to play'
      : 'Unit ${_unit.number} · ${_level.boss ? 'Boss' : 'Level ${widget.level + 1}'}'
          ' · Puzzle ${_index + 1}';

  Future<void> _sharePuzzle(BuildContext anchor) async {
    await sharePuzzle(
      anchor,
      numbers: _puzzle.numbers,
      target: _puzzle.target,
      where: _where,
    );
  }

  /// Sharing the puzzle with a friend unlocks its answer.
  Future<void> _shareReveal(BuildContext anchor) async {
    final shared = await sharePuzzle(
      anchor,
      numbers: _puzzle.numbers,
      target: _puzzle.target,
      where: _where,
    );
    if (!mounted) return;
    if (shared) {
      _reveal();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Share it with a friend to see the answer.')));
    }
  }

  /// One purchase unlocks every answer, starting with this one.
  Future<void> _payReveal() async {
    if (await buyUnlockAll(context, widget.progress) && mounted) _reveal();
  }

  /// Watching an ad to the end unlocks the answer.
  Future<void> _adReveal() async {
    final watched = await rewardedAds.show(context);
    if (!mounted) return;
    if (watched) {
      _reveal();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Watch the ad to the end to see the answer.')));
    }
  }

  Solution _solutionFor(int index) => _solutions.putIfAbsent(index, () {
        final p = _level.puzzles[index];
        return solve(p.numbers, p.target);
      });

  void _onSubmit(BoardResult result) {
    final best = _solutionFor(_index);
    final extra = (result.value - _puzzle.target).abs() - best.distance;
    final won = extra <= _unit.winMargin;
    setState(() {
      _last = result;
      _showBest = false;
      if (won) {
        // Exact earns the star, even after a reveal: retrying and
        // getting it right still counts.
        _results.add(
            PuzzleResult(exact: extra <= 0 || (_kept?.exact ?? false)));
        _kept = null;
        _stage = _Stage.won;
      } else {
        _stage = _isTest ? _Stage.testFailed : _Stage.missed;
      }
    });
    // Remember solved puzzles, so leaving mid-level doesn't lose them.
    if (won && !_isTest) {
      widget.progress.savePartial(
          widget.unit, widget.level, [for (final r in _results) r.exact]);
    }
  }

  Future<void> _next() async {
    if (_index + 1 < _level.puzzles.length) {
      setState(() {
        _index++;
        _attempt = 0;
        _kept = null;
        _stage = _Stage.playing;
      });
      return;
    }
    // Level finished.
    if (_isTest) {
      await widget.progress.placeInto(widget.testForUnit!);
    } else {
      _stars = starsFor(_results);
      await widget.progress.recordLevel(widget.unit, widget.level, _stars);
    }
    if (mounted) setState(() => _stage = _Stage.complete);
  }

  /// Plays the same puzzle again, after a miss or a win.
  void _retry() => setState(() {
        if (_stage == _Stage.won) _kept = _results.removeLast();
        _attempt++;
        _stage = _Stage.playing;
      });

  /// Gives up on a replay and keeps the earlier win.
  void _continueWithKept() {
    _results.add(_kept!);
    _kept = null;
    _next();
  }

  /// Starts a finished level again from its first puzzle.
  void _playAgain() => setState(() {
        _index = 0;
        _attempt++;
        _results.clear();
        _kept = null;
        _stars = 0;
        _stage = _Stage.playing;
      });

  void _reveal() => setState(() => _showBest = true);

  @override
  Widget build(BuildContext context) {
    final title = _isTest
        ? 'Jump to Unit ${allUnits[widget.testForUnit!].number}'
        : _level.isTutorial
            ? 'Unit ${_unit.number} · How to play'
            : 'Unit ${_unit.number} · ${_level.boss ? 'Boss' : 'Level ${widget.level + 1}'}';
    final done = _index + (_stage == _Stage.playing ? 0 : 1);
    return SeasonBackground(
      season: seasonForUnit(widget.unit),
      scenery: true,
      child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: Text(title),
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Leave level',
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          if (_stage != _Stage.complete)
            Builder(
              builder: (anchor) => IconButton(
                key: const ValueKey('share'),
                icon: const Icon(Icons.ios_share),
                tooltip: 'Share this puzzle',
                onPressed: () => _sharePuzzle(anchor),
              ),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(10),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: LinearProgressIndicator(
              key: const ValueKey('level-progress'),
              value: done / _level.puzzles.length,
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
      ),
      // After finishing a puzzle, a banner sits at the very bottom.
      bottomNavigationBar:
          AppConfig.showAdBanner &&
                  _stage != _Stage.playing &&
                  !widget.progress.answersUnlocked
              ? const AdBanner()
              : null,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: switch (_stage) {
                _Stage.playing => PuzzleBoard(
                    key: ValueKey('board-$_index-$_attempt'),
                    numbers: _puzzle.numbers,
                    target: _puzzle.target,
                    hint: _puzzle.hint,
                    onSubmit: _onSubmit,
                  ),
                _Stage.complete => _buildComplete(context),
                _ => _buildFeedback(context),
              },
            ),
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildFeedback(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final best = _solutionFor(_index);
    final value = _last!.value;
    final off = (value - _puzzle.target).abs();
    final extra = off - best.distance;
    final gated =
        _stage == _Stage.missed &&
        !widget.progress.answersUnlocked &&
        AppConfig.anyUnlockOption;

    final String headline;
    final String detail;
    switch (_stage) {
      case _Stage.won when extra <= 0:
        headline = best.isExact ? 'Exact! 🎯' : 'Best possible! 🎯';
        detail = best.isExact
            ? 'You made $value.'
            : '$value is as close as anyone can get to ${_puzzle.target}.';
      case _Stage.won:
        headline = 'Close enough! 👍';
        detail = '$value is $off away. ${_unit.marginLabel} here; '
            'only exact answers earn a star.';
      case _Stage.testFailed:
        headline = 'Not quite';
        detail = '$value is $off away. The test needs every puzzle within '
            '${_unit.winMargin == 0 ? 'exact' : _unit.winMargin}. '
            'Keep going on the path; you\'ll get there.';
      default:
        headline = off <= 10 ? 'So close!' : 'Not this time';
        detail = '$value is $off away. ${_unit.marginLabel} in this unit.';
    }


    return Column(
      key: const ValueKey('feedback'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TargetCard(target: _puzzle.target),
        const SizedBox(height: 20),
        Text(headline,
            textAlign: TextAlign.center,
            style: text.headlineMedium?.copyWith(
              color: _stage == _Stage.won ? scheme.primary : null,
              fontWeight: FontWeight.bold,
            )),
        const SizedBox(height: 8),
        Text(detail, textAlign: TextAlign.center, style: text.bodyLarge),
        const SizedBox(height: 16),
        ResultComparison(
          target: _puzzle.target,
          result: _last!,
          best: best,
          revealed: _showBest,
          onReveal: _reveal,
          // Before winning, the answer is unlocked by sharing the puzzle
          // or watching an ad.
          // Players who bought "Unlock all answers" just tap to reveal.
          onShareReveal:
              gated && AppConfig.showShareToUnlock ? _shareReveal : null,
          onAdReveal: gated && AppConfig.showWatchAdToUnlock ? _adReveal : null,
          onPayReveal:
              gated && AppConfig.showRemoveAdsPurchase ? _payReveal : null,
          payLabel: 'No ads + free reveals · ${purchases.unlockAllPrice}',
        ),
        const SizedBox(height: 16),
        if (_stage == _Stage.won)
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('retry-won'),
                onPressed: _retry,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
              FilledButton(
                key: const ValueKey('continue'),
                onPressed: _next,
                child: const Text('Continue'),
              ),
            ],
          ),
        if (_stage == _Stage.missed && _kept != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Center(
              child: OutlinedButton(
                key: const ValueKey('continue-kept'),
                onPressed: _continueWithKept,
                child: const Text('Keep my earlier answer'),
              ),
            ),
          ),
        if (_stage == _Stage.missed)
          Center(
            child: _showBest
                ? FilledButton(
                    key: const ValueKey('retry'),
                    onPressed: _retry,
                    child: const Text('Try it yourself'),
                  )
                : TextButton.icon(
                    key: const ValueKey('retry'),
                    onPressed: _retry,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Try again'),
                  ),
          ),
        if (_stage == _Stage.testFailed)
          Center(
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Back to the path'),
            ),
          ),
      ],
    );
  }

  Widget _buildComplete(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final String headline;
    final String detail;
    if (_isTest) {
      headline = 'Unit ${allUnits[widget.testForUnit!].number} unlocked!';
      detail = 'You skipped ahead. Earlier levels stay open for stars.';
    } else if (_level.isTutorial) {
      headline = 'You know how to play!';
      detail = 'Next up: real Unit ${_unit.number} puzzles.';
    } else {
      headline = _level.boss ? 'Boss beaten! 👑' : 'Level complete!';
      detail = _stars == _level.puzzles.length
          ? 'Perfect: every answer exact.'
          : 'Each exact answer earns a star. Replay to collect them all.';
    }
    return Column(
      key: const ValueKey('complete'),
      children: [
        const SizedBox(height: 24),
        if (!_isTest)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < _level.puzzles.length; i++)
                Icon(
                  i < _stars ? Icons.star_rounded : Icons.star_outline_rounded,
                  size: 56,
                  color: i < _stars ? Colors.amber : scheme.outline,
                ),
            ],
          ),
        const SizedBox(height: 16),
        Text(headline,
            textAlign: TextAlign.center,
            style: text.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Text(detail, textAlign: TextAlign.center, style: text.bodyLarge),
        const SizedBox(height: 28),
        FilledButton(
          key: const ValueKey('finish'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Continue'),
        ),
        if (!_isTest) ...[
          const SizedBox(height: 8),
          Center(
            child: TextButton.icon(
              key: const ValueKey('play-again'),
              onPressed: _playAgain,
              icon: const Icon(Icons.replay),
              label: const Text('Play this level again'),
            ),
          ),
        ],
      ],
    );
  }
}
