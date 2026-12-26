import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'ads.dart';
import 'app_config.dart';
import 'board.dart';
import 'level_screen.dart';
import 'levels.dart';
import 'numbers_game.dart';
import 'progress.dart';
import 'reminders.dart';
import 'remote_config.dart';
import 'seasons.dart';
import 'share.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final progress = await Progress.load();
  await RemoteConfig.start(); // Cached flags now; fresh ones in background.
  runApp(MyApp(progress: progress));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, required this.progress, this.random});

  final Progress progress;

  /// Optional source of randomness for Practice, so tests can fix a seed.
  final Random? random;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Addo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
      ),
      home: PathScreen(progress: progress, random: random),
    );
  }
}

// ---------------------------------------------------------------------------
// The level path
// ---------------------------------------------------------------------------

class PathScreen extends StatefulWidget {
  const PathScreen({super.key, required this.progress, this.random});

  final Progress progress;
  final Random? random;

  @override
  State<PathScreen> createState() => _PathScreenState();
}

class _PathScreenState extends State<PathScreen> {
  /// One key per level node, so the path can scroll to any of them.
  final Map<(int, int), GlobalKey> _nodeKeys = {};

  GlobalKey _keyFor(int unit, int level) =>
      _nodeKeys.putIfAbsent((unit, level), () => GlobalKey());

  Progress get _progress => widget.progress;

  ReminderSettings _reminder = const ReminderSettings();

  /// "Unit 2 · Level 3" for the level that's up next, for the reminder.
  String? get _nextUpLabel {
    final c = _progress.currentLevel;
    if (c == null) return null;
    final (u, l) = c;
    final unit = allUnits[u];
    final level = unit.levels[l];
    return level.isTutorial
        ? 'Unit ${unit.number} · How to play'
        : 'Unit ${unit.number} · ${level.boss ? 'Boss' : 'Level ${l + 1}'}';
  }

  Future<void> _loadReminder() async {
    final r = await reminders.load();
    if (mounted) setState(() => _reminder = r);
    // Keep the scheduled text pointing at the right level.
    await reminders.refresh(nextUp: _nextUpLabel);
  }

  Future<void> _editReminder() async {
    final saved = await showReminderDialog(context,
        current: _reminder, nextUp: _nextUpLabel);
    if (saved != null && mounted) setState(() => _reminder = saved);
  }

  @override
  void initState() {
    super.initState();
    _progress.addListener(_changed);
    _loadReminder();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final current = _progress.currentLevel;
      if (current != null) _scrollTo(current, animate: false);
    });
  }

  @override
  void dispose() {
    _progress.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  /// Centres the path on a level node.
  void _scrollTo((int, int) node, {bool animate = true}) {
    final ctx = _nodeKeys[node]?.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.45,
      duration: animate ? const Duration(milliseconds: 350) : Duration.zero,
      curve: Curves.easeInOut,
    );
  }

  /// The level after [unit]/[level] on the path, if there is one.
  (int, int)? _nextAfter(int unit, int level) {
    if (level + 1 < allUnits[unit].levels.length) return (unit, level + 1);
    if (unit + 1 < allUnits.length) return (unit + 1, 0);
    return null;
  }

  Future<void> _openLevel(int unit, int level, {int? testForUnit}) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => LevelScreen(
        progress: _progress,
        unit: unit,
        level: level,
        testForUnit: testForUnit,
      ),
    ));
    if (!mounted) return;
    reminders.refresh(nextUp: _nextUpLabel);
    // Centre on what comes next: the following level if this one is now
    // finished, otherwise the level the player just left.
    final target = testForUnit != null
        ? (testForUnit, 0)
        : _progress.isPassed(unit, level)
            ? (_nextAfter(unit, level) ?? (unit, level))
            : (unit, level);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollTo(target));
  }


  /// Jumping to [unit]: beat the previous unit's Boss level.
  void _jumpTo(int unit) {
    final prev = allUnits[unit - 1];
    _openLevel(unit - 1, prev.levels.length - 1, testForUnit: unit);
  }

  void _openPractice() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) =>
          PracticeScreen(progress: _progress, random: widget.random),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final current = _progress.currentLevel;
    final lastSky = seasonStyles[seasonForUnit(allUnits.length - 1)]!.skyBottom;
    return Scaffold(
      backgroundColor: lastSky,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.white.withValues(alpha: 0.6),
        scrolledUnderElevation: 0,
        title: const Text('Addo'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Chip(
              key: const ValueKey('total-stars'),
              avatar: const Icon(Icons.star_rounded, color: Colors.amber),
              label: Text('${_progress.totalStars}'),
            ),
          ),
          IconButton(
            key: const ValueKey('practice'),
            tooltip: 'Practice',
            icon: const Icon(Icons.fitness_center),
            onPressed: _openPractice,
          ),
          PopupMenuButton<String>(
            key: const ValueKey('menu'),
            onSelected: (choice) {
              if (choice == 'buy') buyUnlockAll(context, _progress);
              if (choice == 'restore') restorePurchases(context, _progress);
              if (choice == 'reminder') _editReminder();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                key: const ValueKey('menu-reminder'),
                value: 'reminder',
                child: Text('Weekly reminder: ${_reminder.label(context)}'),
              ),
              if (AppConfig.showRemoveAdsPurchase) ...[
                PopupMenuItem(
                  value: 'buy',
                  enabled: !_progress.answersUnlocked,
                  child: Text(_progress.answersUnlocked
                      ? 'Ads removed, reveals free ✓'
                      : 'Remove ads + free reveals (${purchases.unlockAllPrice})'),
                ),
                const PopupMenuItem(
                    value: 'restore', child: Text('Restore purchase')),
              ],
            ],
          ),
        ],
      ),
      // Each unit is its own band of sky: Unit 1 calm blue, then the
      // seasons as you scroll down, with scenery beside the path.
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          for (var u = 0; u < allUnits.length; u++)
            SeasonBackground(
              key: ValueKey('section-$u'),
              season: seasonForUnit(u),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                        16,
                        u == 0
                            ? MediaQuery.paddingOf(context).top +
                                kToolbarHeight +
                                16
                            : 24,
                        16,
                        24),
                    child: Column(
                      children: [
                        _UnitHeader(
                          unit: allUnits[u],
                          season: seasonStyles[seasonForUnit(u)]!,
                          locked: !_progress.isUnlocked(u, 0),
                          complete: _progress.isUnitComplete(u),
                          onJump: u == 0 ? null : () => _jumpTo(u),
                        ),
                        const SizedBox(height: 8),
                        for (var l = 0; l < allUnits[u].levels.length; l++)
                          _LevelNode(
                            key: _keyFor(u, l),
                            label: '${l + 1}',
                            boss: allUnits[u].levels[l].boss,
                            tutorial: allUnits[u].levels[l].isTutorial,
                            accent: seasonStyles[seasonForUnit(u)]!.accent,
                            offset: _zigzag(l),
                            scenery: _sceneryFor(u, l),
                            stars: _progress.starsFor(u, l),
                            solved: _progress.partialFor(u, l).length,
                            puzzles: allUnits[u].levels[l].puzzles.length,
                            passed: _progress.isPassed(u, l),
                            unlocked: _progress.isUnlocked(u, l),
                            current: current == (u, l),
                            onTap: () => _openLevel(u, l),
                            testKey: 'level-$u-$l',
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (current == null)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('You\'ve finished the whole path. Champion! 👑',
                  textAlign: TextAlign.center),
            ),
          const SizedBox(height: 48),
        ],
      ),
    );
  }

  /// A tree (or clouds) in the empty space beside some nodes: on the left
  /// when the path swings right, on the right when it swings left.
  static _Scenery? _sceneryFor(int unit, int level) {
    final season = seasonForUnit(unit);
    return switch (level) {
      1 => _Scenery(season, onLeft: true, size: 92),
      2 => _Scenery(season, onLeft: true, size: 120),
      4 => _Scenery(season, onLeft: false, size: 104),
      5 => _Scenery(season, onLeft: false, size: 120),
      _ => null,
    };
  }

  /// Horizontal offset for a node, so the path winds like Duolingo's.
  static const List<double> _zig = [0, 56, 84, 56, 0, -56, -84];
  static double _zigzag(int i) => _zig[i % _zig.length];
}

class _UnitHeader extends StatelessWidget {
  const _UnitHeader({
    required this.unit,
    required this.season,
    required this.locked,
    required this.complete,
    required this.onJump,
  });

  final UnitData unit;
  final SeasonStyle season;
  final bool locked;
  final bool complete;
  final VoidCallback? onJump;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final bg = locked
        ? scheme.surfaceContainerHigh.withValues(alpha: 0.9)
        : season.accent;
    final fg = locked ? scheme.onSurfaceVariant : Colors.white;
    return Container(
      key: ValueKey('unit-${unit.number}'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  season.name.isEmpty
                      ? 'UNIT ${unit.number}'
                      : 'UNIT ${unit.number} · ${season.emoji} ${season.name.toUpperCase()}',
                  style: text.labelMedium
                      ?.copyWith(color: fg, letterSpacing: 1.5),
                ),
                Text(unit.title,
                    style: text.titleLarge
                        ?.copyWith(color: fg, fontWeight: FontWeight.bold)),
                Text(unit.skill, style: text.bodyMedium?.copyWith(color: fg)),
                const SizedBox(height: 4),
                Text(unit.marginLabel,
                    style: text.bodySmall?.copyWith(color: fg)),
              ],
            ),
          ),
          if (complete) Icon(Icons.workspace_premium, color: fg, size: 32),
          if (locked && onJump != null)
            OutlinedButton(
              key: ValueKey('jump-${unit.number}'),
              onPressed: onJump,
              child: const Text('Jump here'),
            ),
        ],
      ),
    );
  }
}

class _LevelNode extends StatelessWidget {
  const _LevelNode({
    super.key,
    required this.label,
    required this.boss,
    required this.tutorial,
    required this.accent,
    required this.offset,
    this.scenery,
    required this.stars,
    required this.solved,
    required this.puzzles,
    required this.passed,
    required this.unlocked,
    required this.current,
    required this.onTap,
    required this.testKey,
  });

  final String label;
  final bool boss;
  final bool tutorial;
  final Color accent;
  final double offset;
  final _Scenery? scenery;
  final int stars;

  /// Puzzles solved so far in an unfinished level, out of [puzzles].
  final int solved;
  final int puzzles;
  final bool passed;
  final bool unlocked;
  final bool current;
  final VoidCallback onTap;
  final String testKey;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final size = boss ? 84.0 : 72.0;
    final Color bg;
    final Color fg;
    if (!unlocked) {
      bg = scheme.surfaceContainerHighest;
      fg = scheme.outline;
    } else if (passed) {
      bg = boss ? Colors.amber.shade600 : accent;
      fg = Colors.white;
    } else {
      bg = scheme.tertiary;
      fg = scheme.onTertiary;
    }
    final Widget face = !unlocked
        ? Icon(Icons.lock, color: fg)
        : boss
            ? Icon(Icons.emoji_events, color: fg, size: 36)
            : tutorial
                ? Icon(Icons.school, color: fg, size: 32)
                : Text(label,
                style: TextStyle(
                    color: fg, fontSize: 22, fontWeight: FontWeight.bold));

    final tree = scenery;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // Full width, so scenery can sit at the edges.
          const SizedBox(width: double.infinity),
          if (tree != null)
            Positioned(
              left: tree.onLeft ? 4 : null,
              right: tree.onLeft ? null : 4,
              bottom: -6,
              child: IgnorePointer(
                child: SeasonScenery(
                  season: tree.season,
                  size: tree.size,
                  mirrored: !tree.onLeft,
                ),
              ),
            ),
          Transform.translate(
        offset: Offset(offset, 0),
        child: Column(
          children: [
            if (current)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: scheme.tertiaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('START',
                    style: TextStyle(
                        color: scheme.onTertiaryContainer,
                        fontWeight: FontWeight.bold)),
              ),
            Material(
              key: ValueKey(testKey),
              color: bg,
              shape: const CircleBorder(),
              elevation: unlocked ? 3 : 0,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: unlocked ? onTap : null,
                child: SizedBox(
                  width: size,
                  height: size,
                  child: Center(child: face),
                ),
              ),
            ),
            if (!passed && solved > 0)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('$solved/$puzzles',
                    style: TextStyle(
                        color: scheme.onSurface, fontWeight: FontWeight.w600)),
              ),
            if (passed)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < puzzles; i++)
                    Icon(
                      i < stars
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      size: 18,
                      color: i < stars ? Colors.amber : scheme.outline,
                    ),
                ],
              ),
          ],
        ),
          ),
        ],
      ),
    );
  }
}

/// Where a piece of scenery goes beside a level node.
class _Scenery {
  const _Scenery(this.season, {required this.onLeft, required this.size});

  final Season season;
  final bool onLeft;
  final double size;
}

// ---------------------------------------------------------------------------
// Practice: endless random rounds, always solvable
// ---------------------------------------------------------------------------

/// Deals a random round whose target has an exact answer.
(List<int>, int) dealSolvableRound(Random rng) {
  for (var attempt = 0; attempt < 50; attempt++) {
    final numbers = drawNumbers(rng.nextInt(largeNumbers.length + 1), rng);
    final target = drawTarget(rng);
    if (solve(numbers, target).isExact) return (numbers, target);
  }
  // Practically never reached; fall back to a known-solvable round.
  return ([100, 75, 50, 25, 6, 3], 952);
}

class PracticeScreen extends StatefulWidget {
  const PracticeScreen({super.key, required this.progress, this.random});

  final Progress progress;
  final Random? random;

  @override
  State<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends State<PracticeScreen> {
  late final Random _rng = widget.random ?? Random();
  late (List<int>, int) _round = dealSolvableRound(_rng);
  int _roundNumber = 0;
  bool _timed = false;
  BoardResult? _result;
  Solution? _solution;
  bool _showBest = false;
  int _score = 0;

  int get _margin => winMarginForUnit(widget.progress.furthestUnit);

  void _onSubmit(BoardResult r) {
    final (numbers, target) = _round;
    final best = solve(numbers, target);
    setState(() {
      _result = r;
      _solution = best;
      _showBest = false;
      _score += scoreFor(target, r.value);
    });
  }

  void _nextRound() => setState(() {
        _round = dealSolvableRound(_rng);
        _roundNumber++;
        _result = null;
        _solution = null;
      });

  @override
  Widget build(BuildContext context) {
    final (numbers, target) = _round;
    return SeasonBackground(
      season: seasonForUnit(widget.progress.furthestUnit),
      scenery: true,
      child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: Text('Practice · $_score pts'),
        actions: [
          Builder(
            builder: (anchor) => IconButton(
              icon: const Icon(Icons.ios_share),
              tooltip: 'Share this puzzle',
              onPressed: () => sharePuzzle(
                anchor,
                numbers: numbers,
                target: target,
                where: 'Practice',
              ),
            ),
          ),
          Row(
            children: [
              const Text('1 min'),
              Switch(
                key: const ValueKey('timer-switch'),
                value: _timed,
                onChanged: (v) => setState(() {
                  _timed = v;
                  _result = null;
                  _roundNumber++;
                }),
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar:
          AppConfig.showAdBanner &&
                  _result != null &&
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
              child: _result == null
                  ? PuzzleBoard(
                      key: ValueKey('practice-$_roundNumber'),
                      numbers: numbers,
                      target: target,
                      timed: _timed,
                      onSubmit: _onSubmit,
                    )
                  : _buildResult(context, target),
            ),
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildResult(BuildContext context, int target) {
    final text = Theme.of(context).textTheme;
    final value = _result!.value;
    final off = (value - target).abs();
    final best = _solution!;
    final won = off - best.distance <= _margin;
    return Column(
      key: const ValueKey('practice-result'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TargetCard(target: target),
        const SizedBox(height: 20),
        Text(
          off == 0
              ? 'Exact! 🎯'
              : won
                  ? 'Close enough! 👍'
                  : 'So close!',
          textAlign: TextAlign.center,
          style: text.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        Text(
          off == 0
              ? '+${scoreFor(target, value)} points'
              : '$value is $off away · +${scoreFor(target, value)} points',
          textAlign: TextAlign.center,
          style: text.bodyLarge,
        ),
        const SizedBox(height: 16),
        ResultComparison(
          target: target,
          result: _result!,
          best: best,
          revealed: _showBest,
          onReveal: () => setState(() => _showBest = true),
        ),
        const SizedBox(height: 24),
        Center(
          child: FilledButton(
            key: const ValueKey('next-round'),
            onPressed: _nextRound,
            child: const Text('Next round'),
          ),
        ),
      ],
    );
  }
}
