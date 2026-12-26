import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart' show Ticker;

/// Each unit has a season: a soft sky and slow falling (or floating) things.
/// Unit 1 is a calm, neutral blue; the seasons begin from Unit 2.
enum Season { calm, spring, summer, autumn, winter }

const List<Season> _cycle = [
  Season.spring,
  Season.summer,
  Season.autumn,
  Season.winter,
];

/// Unit 1 calm, then 2 spring, 3 summer, 4 autumn, 5 winter, 6 spring…
Season seasonForUnit(int unitIndex) =>
    unitIndex == 0 ? Season.calm : _cycle[(unitIndex - 1) % _cycle.length];

class SeasonStyle {
  const SeasonStyle({
    required this.name,
    required this.emoji,
    required this.skyTop,
    required this.skyBottom,
    required this.accent,
    required this.particles,
  });

  final String name;
  final String emoji;
  final Color skyTop;
  final Color skyBottom;

  /// Used for unit headers and finished levels on the path.
  final Color accent;

  /// Colours the particles are drawn in.
  final List<Color> particles;
}

const Map<Season, SeasonStyle> seasonStyles = {
  Season.calm: SeasonStyle(
    name: '',
    emoji: '',
    skyTop: Color(0xFFE2EBF8),
    skyBottom: Color(0xFFF4F7FC),
    accent: Color(0xFF4F6FA6),
    particles: [],
  ),
  Season.spring: SeasonStyle(
    name: 'Spring',
    emoji: '🌸',
    skyTop: Color(0xFFFBE3EC),
    skyBottom: Color(0xFFFFF8F4),
    accent: Color(0xFFD9668F),
    particles: [Color(0xFFF7B6CB), Color(0xFFF9C9D8), Color(0xFFF29BB8)],
  ),
  Season.summer: SeasonStyle(
    name: 'Summer',
    emoji: '🌿',
    skyTop: Color(0xFFDDF3E4),
    skyBottom: Color(0xFFFFFBE8),
    accent: Color(0xFF3E9A6A),
    particles: [Color(0xFFFFE680), Color(0xFFFFF2B0), Color(0xFFF8D85A)],
  ),
  Season.autumn: SeasonStyle(
    name: 'Autumn',
    emoji: '🍁',
    skyTop: Color(0xFFFBE2C8),
    skyBottom: Color(0xFFFFF6EC),
    accent: Color(0xFFCC6A24),
    particles: [
      Color(0xFFE07B39),
      Color(0xFFC4472E),
      Color(0xFFE9B23F),
      Color(0xFF9C5B2E),
    ],
  ),
  Season.winter: SeasonStyle(
    name: 'Winter',
    emoji: '❄️',
    skyTop: Color(0xFFD8E7F8),
    skyBottom: Color(0xFFF5F9FF),
    accent: Color(0xFF3F74B5),
    particles: [Color(0xFFFFFFFF), Color(0xFFF2F7FF)],
  ),
};

/// A calm animated backdrop behind [child]: a gradient sky with slowly
/// drifting petals, fireflies, leaves or snow, depending on [season].
class SeasonBackground extends StatefulWidget {
  const SeasonBackground({
    super.key,
    required this.season,
    required this.child,
    this.scenery = false,
  });

  final Season season;
  final Widget child;

  /// Adds a tree (or clouds) in each bottom corner, behind [child].
  final bool scenery;

  /// Turned off in widget tests so screens can settle.
  static bool animationsEnabled = true;

  @override
  State<SeasonBackground> createState() => _SeasonBackgroundState();
}

class _SeasonBackgroundState extends State<SeasonBackground>
    with SingleTickerProviderStateMixin {
  static const int _count = 20;

  final ValueNotifier<double> _time = ValueNotifier(0);
  late final Ticker _ticker;
  late final List<_Particle> _particles;

  @override
  void initState() {
    super.initState();
    final rng = Random(7);
    _particles = List.generate(_count, (_) => _Particle.random(rng));
    _ticker = createTicker((elapsed) {
      _time.value = elapsed.inMicroseconds / 1e6;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final animate = SeasonBackground.animationsEnabled && !reduceMotion;
    if (animate && !_ticker.isActive) _ticker.start();
    if (!animate && _ticker.isActive) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = seasonStyles[widget.season]!;
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [style.skyTop, style.skyBottom],
              ),
            ),
          ),
        ),
        if (widget.scenery) ...[
          Positioned(
            left: -12,
            bottom: 0,
            child: IgnorePointer(
              child: SeasonScenery(season: widget.season, size: 130),
            ),
          ),
          Positioned(
            right: -12,
            bottom: 0,
            child: IgnorePointer(
              child: SeasonScenery(
                  season: widget.season, size: 110, mirrored: true),
            ),
          ),
        ],
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _SeasonPainter(
                  season: widget.season,
                  style: style,
                  particles: _particles,
                  time: _time,
                ),
              ),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

/// One drifting thing, in normalised (0–1) screen coordinates.
class _Particle {
  _Particle.random(Random rng)
      : x = rng.nextDouble(),
        y = rng.nextDouble(),
        size = 6 + rng.nextDouble() * 8,
        speed = 0.012 + rng.nextDouble() * 0.018, // screen heights / second
        sway = 0.015 + rng.nextDouble() * 0.03,
        swaySpeed = 0.3 + rng.nextDouble() * 0.5,
        phase = rng.nextDouble() * pi * 2,
        spin = (rng.nextDouble() - 0.5) * 1.2,
        colorIndex = rng.nextInt(1 << 16);

  final double x, y, size, speed, sway, swaySpeed, phase, spin;
  final int colorIndex;
}

class _SeasonPainter extends CustomPainter {
  _SeasonPainter({
    required this.season,
    required this.style,
    required this.particles,
    required this.time,
  }) : super(repaint: time);

  final Season season;
  final SeasonStyle style;
  final List<_Particle> particles;
  final ValueNotifier<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    if (style.particles.isEmpty) return;
    final t = time.value;
    for (final p in particles) {
      // Falling things wrap from bottom to top; fireflies drift upward.
      final travel = p.speed * t * (season == Season.summer ? -0.5 : 1);
      final yn = ((p.y + travel) % 1.15 + 1.15) % 1.15 - 0.075;
      final xn = p.x + p.sway * sin(t * p.swaySpeed + p.phase);
      final pos = Offset(xn * size.width, yn * size.height);
      final color = style.particles[p.colorIndex % style.particles.length];
      final angle = p.phase + p.spin * t;
      switch (season) {
        case Season.calm:
          break;
        case Season.spring:
          _petal(canvas, pos, p.size, angle, color);
        case Season.summer:
          _firefly(canvas, pos, p.size, t, p.phase, color);
        case Season.autumn:
          _leaf(canvas, pos, p.size * 1.3, angle, color);
        case Season.winter:
          _snowflake(canvas, pos, p.size * 0.45, color);
      }
    }
  }

  void _petal(Canvas c, Offset at, double s, double angle, Color color) {
    c.save();
    c.translate(at.dx, at.dy);
    c.rotate(angle);
    final path = Path()
      ..moveTo(0, -s)
      ..quadraticBezierTo(s * 0.25, -s * 0.75, 0, -s * 0.55) // little notch
      ..quadraticBezierTo(s * 0.9, -s * 0.6, 0, s)
      ..quadraticBezierTo(-s * 0.9, -s * 0.6, 0, -s * 0.55)
      ..quadraticBezierTo(-s * 0.25, -s * 0.75, 0, -s)
      ..close();
    c.drawPath(path, Paint()..color = color.withValues(alpha: 0.75));
    c.restore();
  }

  void _leaf(Canvas c, Offset at, double s, double angle, Color color) {
    c.save();
    c.translate(at.dx, at.dy);
    c.rotate(angle);
    final path = Path()
      ..moveTo(0, -s)
      ..quadraticBezierTo(s * 0.65, 0, 0, s)
      ..quadraticBezierTo(-s * 0.65, 0, 0, -s)
      ..close();
    c.drawPath(path, Paint()..color = color.withValues(alpha: 0.7));
    c.drawLine(
      Offset(0, -s * 0.85),
      Offset(0, s * 1.15),
      Paint()
        ..color = Colors.brown.withValues(alpha: 0.35)
        ..strokeWidth = 1,
    );
    c.restore();
  }

  void _snowflake(Canvas c, Offset at, double r, Color color) {
    c.drawCircle(
      at,
      r,
      Paint()
        ..color = color.withValues(alpha: 0.95)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2),
    );
  }

  void _firefly(
      Canvas c, Offset at, double s, double t, double phase, Color color) {
    final pulse = 0.35 + 0.35 * (1 + sin(t * 1.3 + phase)) / 2;
    c.drawCircle(
      at,
      s * 0.9,
      Paint()
        ..color = color.withValues(alpha: pulse * 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    c.drawCircle(at, s * 0.22, Paint()..color = color.withValues(alpha: pulse));
  }

  @override
  bool shouldRepaint(_SeasonPainter old) =>
      old.season != season || old.particles != particles;
}

/// A season's tree for empty spaces: sakura, leafy green, maple, snowy
/// pine, or soft clouds for the calm unit. [size] is its height.
class SeasonScenery extends StatelessWidget {
  const SeasonScenery({
    super.key,
    required this.season,
    this.size = 100,
    this.mirrored = false,
  });

  final Season season;
  final double size;
  final bool mirrored;

  @override
  Widget build(BuildContext context) {
    final art = CustomPaint(
      size: Size(size * 0.9, size),
      painter: _SceneryPainter(season),
    );
    return mirrored
        ? Transform.flip(flipX: true, child: art)
        : art;
  }
}

class _SceneryPainter extends CustomPainter {
  _SceneryPainter(this.season);

  final Season season;

  @override
  void paint(Canvas canvas, Size size) {
    switch (season) {
      case Season.calm:
        _clouds(canvas, size);
      case Season.spring:
        _roundTree(canvas, size, const [
          Color(0xFFF8BBD0),
          Color(0xFFF48FB1),
          Color(0xFFFCE4EC),
          Color(0xFFF6A5C0),
        ], blossoms: true);
      case Season.summer:
        _roundTree(canvas, size, const [
          Color(0xFF81C784),
          Color(0xFF66BB6A),
          Color(0xFFA5D6A7),
          Color(0xFF4CAF50),
        ]);
      case Season.autumn:
        _roundTree(canvas, size, const [
          Color(0xFFE07B39),
          Color(0xFFC4472E),
          Color(0xFFE9B23F),
          Color(0xFFD9822B),
        ]);
      case Season.winter:
        _pine(canvas, size);
    }
  }

  /// Trunk with two branches and a canopy of overlapping puffs.
  void _roundTree(Canvas c, Size s, List<Color> leaves,
      {bool blossoms = false}) {
    final w = s.width, h = s.height;
    final bark = Paint()
      ..color = const Color(0xFF7A5544)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    // Ground shadow.
    c.drawOval(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.97), width: w * 0.7, height: h * 0.06),
      Paint()..color = Colors.black.withValues(alpha: 0.06),
    );
    // Trunk and branches.
    c.drawPath(
      Path()
        ..moveTo(w * 0.5, h * 0.97)
        ..quadraticBezierTo(w * 0.46, h * 0.75, w * 0.52, h * 0.55),
      bark..strokeWidth = w * 0.08,
    );
    c.drawPath(
      Path()
        ..moveTo(w * 0.5, h * 0.7)
        ..quadraticBezierTo(w * 0.35, h * 0.6, w * 0.28, h * 0.45),
      bark..strokeWidth = w * 0.045,
    );
    c.drawPath(
      Path()
        ..moveTo(w * 0.51, h * 0.62)
        ..quadraticBezierTo(w * 0.66, h * 0.55, w * 0.74, h * 0.42),
      bark..strokeWidth = w * 0.04,
    );
    // Canopy puffs (fixed layout so the tree always looks the same).
    const puffs = [
      (0.50, 0.30, 0.26),
      (0.28, 0.40, 0.20),
      (0.72, 0.38, 0.21),
      (0.40, 0.20, 0.18),
      (0.62, 0.20, 0.18),
      (0.50, 0.46, 0.18),
      (0.20, 0.30, 0.13),
      (0.82, 0.28, 0.13),
    ];
    for (var i = 0; i < puffs.length; i++) {
      final (x, y, r) = puffs[i];
      c.drawCircle(
        Offset(w * x, h * y),
        w * r,
        Paint()..color = leaves[i % leaves.length].withValues(alpha: 0.92),
      );
    }
    if (blossoms) {
      // Tiny white highlights, like individual flowers.
      const dots = [
        (0.35, 0.25), (0.55, 0.15), (0.70, 0.32), (0.45, 0.40),
        (0.25, 0.38), (0.62, 0.44), (0.80, 0.24), (0.50, 0.28),
      ];
      for (final (x, y) in dots) {
        c.drawCircle(Offset(w * x, h * y), w * 0.025,
            Paint()..color = Colors.white.withValues(alpha: 0.85));
      }
    }
  }

  /// A pine with snow on each tier and a snowdrift at its foot.
  void _pine(Canvas c, Size s) {
    final w = s.width, h = s.height;
    c.drawRect(
      Rect.fromLTWH(w * 0.46, h * 0.78, w * 0.08, h * 0.17),
      Paint()..color = const Color(0xFF6D4C41),
    );
    const tiers = [(0.08, 0.40, 0.30), (0.28, 0.60, 0.40), (0.48, 0.82, 0.48)];
    for (final (top, bottom, half) in tiers) {
      final tier = Path()
        ..moveTo(w * 0.5, h * top)
        ..lineTo(w * (0.5 + half), h * bottom)
        ..lineTo(w * (0.5 - half), h * bottom)
        ..close();
      c.drawPath(tier, Paint()..color = const Color(0xFF3F7464));
      // Snow cap along the tier's upper edges.
      final cap = Path()
        ..moveTo(w * 0.5, h * top)
        ..lineTo(w * (0.5 + half * 0.55), h * (top + (bottom - top) * 0.55))
        ..quadraticBezierTo(w * 0.5, h * (top + (bottom - top) * 0.42),
            w * (0.5 - half * 0.55), h * (top + (bottom - top) * 0.55))
        ..close();
      c.drawPath(cap, Paint()..color = Colors.white.withValues(alpha: 0.95));
    }
    c.drawOval(
      Rect.fromCenter(
          center: Offset(w * 0.5, h * 0.96), width: w * 0.95, height: h * 0.1),
      Paint()..color = Colors.white,
    );
  }

  /// Two soft clouds for the calm unit.
  void _clouds(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.85);
    void cloud(double cx, double cy, double scale) {
      for (final (dx, dy, r) in const [
        (-0.18, 0.02, 0.12),
        (0.0, -0.04, 0.16),
        (0.18, 0.02, 0.12),
        (0.0, 0.05, 0.13),
      ]) {
        c.drawCircle(Offset(w * (cx + dx * scale), h * (cy + dy * scale)),
            w * r * scale, paint);
      }
    }
    cloud(0.45, 0.35, 1.0);
    cloud(0.6, 0.72, 0.75);
  }

  @override
  bool shouldRepaint(_SceneryPainter old) => old.season != season;
}
