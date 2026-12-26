import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

/// The headline shown at the top of the share sheet and in link previews.
String puzzleShareTitle(int target) => 'Can you make $target? · Addo puzzle';

/// The message sent when a puzzle is shared. It never includes the answer.
/// Kept short because the picture card already shows the puzzle; the
/// numbers are spelled out only if the picture couldn't be made.
String puzzleShareText({
  required List<int> numbers,
  required int target,
  String? where,
  bool withPicture = true,
}) =>
    withPicture
        ? 'Can you make $target? Try it on Addo, a calm number game.'
        : 'Can you make $target from ${numbers.join(', ')}? Try it on Addo, a calm number game.';

/// Opens the share sheet anchored at [context]'s widget, sharing a picture
/// card of the puzzle together with the text. Returns true when the player
/// actually shared (or the platform can't tell us either way).
Future<bool> sharePuzzle(
  BuildContext context, {
  required List<int> numbers,
  required int target,
  String? where,
}) async {
  final box = context.findRenderObject() as RenderBox?;
  final origin =
      box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  final title = puzzleShareTitle(target);

  List<XFile>? files;
  try {
    final png = await renderPuzzleCard(numbers: numbers, target: target);
    files = [
      XFile.fromData(png, mimeType: 'image/png', name: 'addo-puzzle.png'),
    ];
  } catch (_) {
    files = null; // Fall back to text only.
  }
  final text = puzzleShareText(
      numbers: numbers, target: target, where: where, withPicture: files != null);

  try {
    final result = await SharePlus.instance.share(
      ShareParams(
        text: text,
        subject: title,
        title: title,
        files: files,
        fileNameOverrides: files == null ? null : ['addo-puzzle.png'],
        sharePositionOrigin: origin,
      ),
    );
    return result.status != ShareResultStatus.dismissed;
  } catch (_) {
    return false;
  }
}

// Brand colours, matching the app icon.
const _navy = Color(0xFF2F3E66);
const _navyDeep = Color(0xFF243152);
const _cream = Color(0xFFF6F1E7);
const _pink = Color(0xFFF4A6BE);

/// Draws a square picture of the puzzle (no answer) as PNG bytes.
Future<Uint8List> renderPuzzleCard({
  required List<int> numbers,
  required int target,
  double size = 1080,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, size, size));
  final s = size / 1080; // Layout below is designed at 1080 px.

  // Background.
  canvas.drawRect(
    Rect.fromLTWH(0, 0, size, size),
    Paint()
      ..shader = ui.Gradient.linear(
          Offset.zero, Offset(0, size), [_navy, _navyDeep]),
  );

  // Soft decorative circles.
  final glow = Paint()..color = _cream.withValues(alpha: 0.05);
  canvas.drawCircle(Offset(940 * s, 140 * s), 220 * s, glow);
  canvas.drawCircle(Offset(120 * s, 980 * s), 260 * s, glow);

  // Logo mark + wordmark, top left.
  _drawMark(canvas, Offset(80 * s, 70 * s), 96 * s);
  _text(canvas, 'Addo', Offset(196 * s, 82 * s),
      size: 64 * s, color: _cream, weight: FontWeight.w700);

  // Headline.
  _text(canvas, 'Can you make', Offset(size / 2, 250 * s),
      size: 60 * s,
      color: _cream.withValues(alpha: 0.8),
      align: TextAlign.center);
  _text(canvas, '$target', Offset(size / 2, 320 * s),
      size: 250 * s,
      color: _cream,
      weight: FontWeight.w800,
      align: TextAlign.center);

  // Number tiles.
  final count = numbers.length;
  const gap = 28.0;
  final tileW = math.min(180.0, (920 - gap * (count - 1)) / count) * s;
  final tileH = 150 * s;
  final rowW = tileW * count + gap * s * (count - 1);
  var x = (size - rowW) / 2;
  final y = 650 * s;
  for (final n in numbers) {
    final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, tileW, tileH), Radius.circular(32 * s));
    canvas.drawRRect(
        r.shift(Offset(0, 8 * s)), Paint()..color = Colors.black26);
    canvas.drawRRect(r, Paint()..color = _cream);
    final label = '$n';
    final fontSize = (label.length >= 3 ? 72 : 84) * s;
    _text(canvas, label, Offset(x + tileW / 2, y + (tileH - fontSize * 1.2) / 2),
        size: fontSize,
        color: _navy,
        weight: FontWeight.w800,
        align: TextAlign.center);
    x += tileW + gap * s;
  }

  // Rules + footer.
  _text(canvas, '+   −   ×   ÷', Offset(size / 2, 860 * s),
      size: 56 * s, color: _pink, weight: FontWeight.w700,
      align: TextAlign.center);
  _text(canvas, 'Each number at most once · exact answers win',
      Offset(size / 2, 945 * s),
      size: 36 * s,
      color: _cream.withValues(alpha: 0.7),
      align: TextAlign.center);

  final image =
      await recorder.endRecording().toImage(size.round(), size.round());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

/// The app-icon "a+" mark inside a rounded square of side [side].
void _drawMark(Canvas canvas, Offset topLeft, double side) {
  final k = side / 1024;
  canvas.save();
  canvas.translate(topLeft.dx, topLeft.dy);
  canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, side, side), Radius.circular(side * 0.24)),
      Paint()..color = _navyDeep);
  canvas.scale(k);
  canvas.translate(42, -48);
  canvas.drawCircle(
      const Offset(470, 560),
      200,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 104
        ..color = _cream);
  canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(618, 330, 104, 440), const Radius.circular(52)),
      Paint()..color = _cream);
  final pink = Paint()..color = _pink;
  canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(410, 544, 120, 32), const Radius.circular(16)),
      pink);
  canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(454, 500, 32, 120), const Radius.circular(16)),
      pink);
  canvas.restore();
}

/// Paints [text] with its top at [at]; centred horizontally on [at] when
/// [align] is centre, otherwise starting at [at].
void _text(
  Canvas canvas,
  String text,
  Offset at, {
  required double size,
  required Color color,
  FontWeight weight = FontWeight.w500,
  TextAlign align = TextAlign.left,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
          fontSize: size, color: color, fontWeight: weight, height: 1.2),
    ),
    textAlign: align,
    textDirection: TextDirection.ltr,
  )..layout();
  final dx = align == TextAlign.center ? at.dx - painter.width / 2 : at.dx;
  painter.paint(canvas, Offset(dx, at.dy));
}
