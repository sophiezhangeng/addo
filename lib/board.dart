import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'numbers_game.dart';

/// Every legal result of combining [a] and [b], one per distinct value.
/// Order doesn't matter: subtraction and division always take the larger
/// number first, so the player never has to think about it.
List<Move> movesFor(int a, int b) {
  final hi = max(a, b), lo = min(a, b);
  final seen = <int>{};
  return [
    for (final op in operators)
      if (combine(hi, op, lo) case final r? when seen.add(r))
        Move(hi, op, lo, r),
  ];
}

/// What the player submitted from a board.
class BoardResult {
  const BoardResult({
    required this.value,
    required this.moves,
    this.steps = const [],
  });

  /// The value they're declaring (the closest they made).
  final int value;

  /// Moves used to make [value].
  final int moves;

  /// The player's workings, up to the move that made [value].
  final List<Move> steps;
}

/// One puzzle being played: target, tiles, result bubbles, workings.
class PuzzleBoard extends StatefulWidget {
  const PuzzleBoard({
    super.key,
    required this.numbers,
    required this.target,
    required this.onSubmit,
    this.hint,
    this.timed = false,
  });

  final List<int> numbers;
  final int target;
  final ValueChanged<BoardResult> onSubmit;
  final String? hint;

  /// Adds a one-minute clock; the board submits itself when it runs out.
  final bool timed;

  @override
  State<PuzzleBoard> createState() => _PuzzleBoardState();
}

class _PuzzleBoardState extends State<PuzzleBoard> {
  static const int _totalTicks = 600; // 100 ms ticks = 1 minute
  static const Duration _tick = Duration(milliseconds: 100);
  static const double _trayHeight = 156;

  late List<int> _tiles = List.of(widget.numbers);
  final List<List<int>> _history = [];
  final List<Move> _workings = [];
  int? _selected;
  int? _pairFrom;
  int? _pairTo;
  bool _submitted = false;

  Timer? _timer;
  int _ticksLeft = _totalTicks;

  @override
  void initState() {
    super.initState();
    if (widget.timed) {
      _timer = Timer.periodic(_tick, (_) {
        if (!mounted) return;
        if (_ticksLeft <= 1) {
          _submit();
        } else {
          setState(() => _ticksLeft--);
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// The value nearest the target among the starting numbers and every
  /// result in the workings.
  int get _closest {
    final values = [...widget.numbers, for (final m in _workings) m.result];
    var best = values.first;
    for (final v in values) {
      if ((v - widget.target).abs() < (best - widget.target).abs()) best = v;
    }
    return best;
  }

  /// Moves used to make [value]: up to the last move that produced it.
  int _movesFor(int value) {
    for (var i = _workings.length - 1; i >= 0; i--) {
      if (_workings[i].result == value) return i + 1;
    }
    return 0;
  }

  void _submit() {
    if (_submitted) return;
    _submitted = true;
    _timer?.cancel();
    final value = _closest;
    final used = _movesFor(value);
    widget.onSubmit(BoardResult(
      value: value,
      moves: used,
      steps: List.of(_workings.take(used)),
    ));
  }

  void _clearSelection() {
    _selected = null;
    _pairFrom = null;
    _pairTo = null;
  }

  bool get _choosing => _pairFrom != null && _pairTo != null;

  void _tapTile(int index) {
    final sel = _selected;
    setState(() {
      if (_choosing) {
        _clearSelection();
        _selected = index;
      } else if (sel == null) {
        _selected = index;
      } else if (sel == index) {
        _selected = null;
      } else {
        _pairFrom = sel;
        _pairTo = index;
      }
    });
  }

  void _dropTile(int from, int to) {
    if (from == to) return;
    setState(() {
      _selected = from;
      _pairFrom = from;
      _pairTo = to;
    });
  }

  void _pickMove(Move move) {
    final from = _pairFrom, to = _pairTo;
    if (from == null || to == null) return;
    final r = move.result;
    setState(() {
      _history.add(List.of(_tiles));
      _workings.add(move);
      _tiles = [
        for (var k = 0; k < _tiles.length; k++)
          if (k == to) r else if (k != from) _tiles[k],
      ];
      _clearSelection();
      _selected = from < to ? to - 1 : to;
    });
    if (r == widget.target) _submit();
  }

  void _undo() {
    if (_history.isEmpty) return;
    setState(() {
      _tiles = _history.removeLast();
      _workings.removeLast();
      _clearSelection();
    });
  }

  void _reset() {
    setState(() {
      _tiles = List.of(widget.numbers);
      _history.clear();
      _workings.clear();
      _clearSelection();
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final closest = _closest;
    final hint = _selected == null
        ? 'Drag a number onto another, or tap two numbers'
        : 'Now tap or drag onto another number';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.hint != null) ...[
          _HintCard(text: widget.hint!),
          const SizedBox(height: 12),
        ],
        TargetCard(target: widget.target),
        const SizedBox(height: 12),
        if (widget.timed) _buildClock(context),
        if (widget.timed) const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            for (var i = 0; i < _tiles.length; i++) _buildTile(i),
          ],
        ),
        const SizedBox(height: 12),
        // A fixed-height tray: the hint and the result bubbles swap in
        // place, so nothing else on screen moves when bubbles appear.
        SizedBox(
          height: _trayHeight,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 150),
            child: _choosing
                ? _buildChoices(context)
                : Center(
                    key: const ValueKey('tray-hint'),
                    child: Text(hint,
                        textAlign: TextAlign.center, style: text.bodyMedium),
                  ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          closest == widget.target
              ? 'Closest: $closest, exact!'
              : 'Closest: $closest (${(closest - widget.target).abs()} away)',
          textAlign: TextAlign.center,
          style: text.titleMedium,
        ),
        if (_workings.isNotEmpty) ...[
          const SizedBox(height: 8),
          MovesList(moves: _workings),
        ],
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _history.isEmpty ? null : _undo,
              icon: const Icon(Icons.undo),
              label: const Text('Undo'),
            ),
            OutlinedButton.icon(
              onPressed: _history.isEmpty ? null : _reset,
              icon: const Icon(Icons.restart_alt),
              label: const Text('Reset'),
            ),
            FilledButton.icon(
              key: const ValueKey('submit'),
              onPressed: _submit,
              icon: const Icon(Icons.check),
              label: const Text('Submit'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildClock(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final seconds = (_ticksLeft / 10).ceil();
    return Row(
      children: [
        Expanded(
          child: LinearProgressIndicator(
            value: _ticksLeft / _totalTicks,
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
            color: seconds <= 5 ? scheme.error : null,
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 40,
          child: Text('${seconds}s',
              key: const ValueKey('clock'),
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.titleMedium),
        ),
      ],
    );
  }

  Widget _buildTile(int i) {
    final value = _tiles[i];
    final highlighted = _selected == i || _pairTo == i;
    return DragTarget<int>(
      key: ValueKey('tile-$i'),
      onWillAcceptWithDetails: (d) => d.data != i,
      onAcceptWithDetails: (d) => _dropTile(d.data, i),
      builder: (context, candidates, _) {
        final tile = _NumberTile(
          value: value,
          selected: highlighted,
          hovered: candidates.isNotEmpty,
          onTap: () => _tapTile(i),
        );
        return Draggable<int>(
          data: i,
          feedback: Material(
            color: Colors.transparent,
            child: _NumberTile(
                value: value, selected: true, hovered: false, onTap: null),
          ),
          childWhenDragging: Opacity(opacity: 0.3, child: tile),
          child: tile,
        );
      },
    );
  }

  Widget _buildChoices(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final a = _tiles[_pairFrom!], b = _tiles[_pairTo!];
    final moves = movesFor(a, b);
    return Card(
      key: ValueKey('choices-$a-$b'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
        child: Column(
          key: const ValueKey('choices'),
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('Combine $a and $b into…', style: text.titleSmall),
            const SizedBox(height: 8),
            // One row that shrinks to fit, so the tray never grows.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var k = 0; k < moves.length; k++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: _ResultBubble(
                        key: ValueKey('choice-$k'),
                        move: moves[k],
                        target: widget.target,
                        onTap: () => _pickMove(moves[k]),
                      ),
                    ),
                ],
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact),
              onPressed: () => setState(_clearSelection),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}

class TargetCard extends StatelessWidget {
  const TargetCard({super.key, required this.target});

  final int target;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text('TARGET',
              style: TextStyle(
                  letterSpacing: 3, color: scheme.onPrimaryContainer)),
          Text(
            '$target',
            key: const ValueKey('target'),
            style: Theme.of(context).textTheme.displayMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: scheme.onPrimaryContainer,
                ),
          ),
        ],
      ),
    );
  }
}

class _HintCard extends StatelessWidget {
  const _HintCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('hint'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lightbulb_outline, color: scheme.onTertiaryContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: TextStyle(color: scheme.onTertiaryContainer)),
          ),
        ],
      ),
    );
  }
}

class _NumberTile extends StatelessWidget {
  const _NumberTile({
    required this.value,
    required this.selected,
    required this.hovered,
    required this.onTap,
  });

  final int value;
  final bool selected;
  final bool hovered;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = selected
        ? scheme.primary
        : hovered
            ? scheme.tertiaryContainer
            : scheme.surfaceContainerHighest;
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(
          width: 76,
          height: 60,
          child: Center(
            child: FittedBox(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  '$value',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: selected ? scheme.onPrimary : scheme.onSurface,
                      ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultBubble extends StatelessWidget {
  const _ResultBubble({
    super.key,
    required this.move,
    required this.target,
    required this.onTap,
  });

  final Move move;
  final int target;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final hit = move.result == target;
    final fg = hit ? scheme.onPrimary : scheme.onSecondaryContainer;
    return Material(
      color: hit ? scheme.primary : scheme.secondaryContainer,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${move.result}',
                  style: text.titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold, color: fg)),
              Text('${move.left} ${move.op} ${move.right}',
                  style: text.bodySmall?.copyWith(color: fg)),
            ],
          ),
        ),
      ),
    );
  }
}

class MovesList extends StatelessWidget {
  const MovesList({super.key, required this.moves});

  final List<Move> moves;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final m in moves)
          Text(m.toString(), style: Theme.of(context).textTheme.titleMedium),
      ],
    );
  }
}

/// Compares the player's answer with the best possible one. The best
/// answer stays hidden until the player taps "Reveal best answer".
class ResultComparison extends StatelessWidget {
  const ResultComparison({
    super.key,
    required this.target,
    required this.result,
    required this.best,
    required this.revealed,
    required this.onReveal,
    this.onShareReveal,
    this.onAdReveal,
    this.onPayReveal,
    this.payLabel = 'Unlock all answers',
  });

  final int target;
  final BoardResult result;
  final Solution best;
  final bool revealed;
  /// A plain, free reveal (used once the puzzle is won, or in Practice).
  final VoidCallback onReveal;

  /// When both are set, the answer is unlocked by sharing the puzzle with a
  /// friend or by watching an ad, instead of the plain reveal. The share
  /// callback gets the button's context to anchor the share sheet.
  final void Function(BuildContext anchor)? onShareReveal;
  final VoidCallback? onAdReveal;

  /// The one-time purchase that unlocks every answer.
  final VoidCallback? onPayReveal;
  final String payLabel;

  bool get _gated =>
      onShareReveal != null || onAdReveal != null || onPayReveal != null;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final yourOff = (result.value - target).abs();
    final closer = yourOff - best.distance; // how much closer the best gets
    final fewer = result.moves - best.moves.length; // moves the best saves
    final matched = closer <= 0 && fewer <= 0;

    final String gap;
    if (closer > 0) {
      gap = 'The best answer gets $closer closer to $target than yours.';
    } else if (fewer > 0) {
      gap = 'You hit the best value! The best answer uses $fewer fewer '
          '${fewer == 1 ? 'move' : 'moves'}.';
    } else {
      gap = 'You matched the best answer!';
    }

    final yours = _AnswerCard(
      title: 'Your answer',
      value: result.value,
      off: yourOff,
      moves: result.steps,
      moveCount: result.moves,
      offHighlight: closer > 0 ? scheme.error : null,
      movesHighlight: closer <= 0 && fewer > 0 ? scheme.error : null,
    );

    // The best answer sits beside yours from the start, locked until it's
    // revealed, so revealing only fills the card in and nothing moves.
    final Widget bestCard = revealed
        ? _AnswerCard(
            title: 'Best answer',
            value: best.value,
            off: best.distance,
            moves: best.moves,
            moveCount: best.moves.length,
            emphasized: true,
            offHighlight: closer > 0 ? scheme.primary : null,
            movesHighlight: closer <= 0 && fewer > 0 ? scheme.primary : null,
          )
        : _LockedCard(
            moveCount: best.moves.length,
            // Without a share or ad gate, tapping the card reveals it.
            onTap: _gated ? null : onReveal,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const ValueKey('gap'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: matched ? scheme.primaryContainer : scheme.tertiaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            gap,
            textAlign: TextAlign.center,
            style: text.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: matched
                  ? scheme.onPrimaryContainer
                  : scheme.onTertiaryContainer,
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (matched)
          yours
        else ...[
          IntrinsicHeight(
            key: const ValueKey('side-by-side'),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: yours),
                const SizedBox(width: 12),
                Expanded(child: bestCard),
              ],
            ),
          ),
          if (!revealed) ...[
            const SizedBox(height: 14),
            if (_gated) ...[
              // Sharing brings in new players, so it's the main button.
              if (onShareReveal != null) ...[
                Builder(
                  builder: (anchor) => FilledButton.icon(
                    key: const ValueKey('share-reveal'),
                    onPressed: () => onShareReveal!(anchor),
                    icon: const Icon(Icons.ios_share),
                    label: const Text('Share to unlock'),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              if (onAdReveal != null)
                OutlinedButton.icon(
                  key: const ValueKey('ad-reveal'),
                  onPressed: onAdReveal,
                  icon: const Icon(Icons.play_circle_outline),
                  label: const Text('Watch ad to unlock'),
                ),
              if (onPayReveal != null)
                TextButton.icon(
                  key: const ValueKey('pay-reveal'),
                  onPressed: onPayReveal,
                  icon: const Icon(Icons.lock_open, size: 18),
                  label: Text(payLabel),
                ),
            ] else
              Center(
                child: FilledButton.tonalIcon(
                  key: const ValueKey('reveal'),
                  onPressed: onReveal,
                  icon: const Icon(Icons.lock_open),
                  label: const Text('Reveal best answer'),
                ),
              ),
          ],
        ],
      ],
    );
  }
}

/// The best answer before it's revealed: it shows that a better answer
/// exists, and how many moves it takes, but not what it is.
class _LockedCard extends StatelessWidget {
  const _LockedCard({required this.moveCount, this.onTap});

  final int moveCount;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Material(
      key: const ValueKey('best-locked'),
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.85),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Best answer', style: text.labelLarge),
                  Text('? ? ?',
                      style: text.headlineMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          letterSpacing: 3,
                          color: scheme.outline)),
                  Text('$moveCount ${moveCount == 1 ? 'move' : 'moves'}',
                      style: text.bodyMedium),
                  const SizedBox(height: 8),
                  Icon(Icons.lock_outline, color: scheme.onSurfaceVariant),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnswerCard extends StatelessWidget {
  const _AnswerCard({
    required this.title,
    required this.value,
    required this.off,
    required this.moves,
    required this.moveCount,
    this.emphasized = false,
    this.offHighlight,
    this.movesHighlight,
  });

  final String title;
  final int value;
  final int off;
  final List<Move> moves;
  final int moveCount;
  final bool emphasized;

  /// Colour for the distance / move count when they're the difference.
  final Color? offHighlight;
  final Color? movesHighlight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    TextStyle? mark(TextStyle? base, Color? c) => c == null
        ? base
        : base?.copyWith(color: c, fontWeight: FontWeight.bold);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(
          color: emphasized ? scheme.primary : scheme.outlineVariant,
          width: emphasized ? 2 : 1,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(title, style: text.labelLarge),
          Text('$value',
              style: mark(
                  text.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
                  offHighlight)),
          Text(off == 0 ? 'exact' : '$off away',
              style: mark(text.bodyMedium, offHighlight)),
          Text('$moveCount ${moveCount == 1 ? 'move' : 'moves'}',
              style: mark(text.bodyMedium, movesHighlight)),
          const Divider(height: 16),
          if (moves.isEmpty)
            Text('Just $value', style: text.bodyMedium)
          else
            for (final m in moves)
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(m.toString(), style: text.bodyMedium),
              ),
        ],
      ),
    );
  }
}
