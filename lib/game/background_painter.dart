import 'dart:math';
import 'package:flutter/material.dart';

/// Three nature-themed backgrounds that cycle across levels.
enum LevelTheme { forest, cave, stoneWall }

/// Returns the theme for a given level (1-based), cycling modulo 3.
LevelTheme levelTheme(int level) =>
    LevelTheme.values[(level - 1) % LevelTheme.values.length];

/// Paints the level background behind all gameplay elements.
///
/// Driven by [animValue] (0 → 1, repeating) from a dedicated
/// [AnimationController] in [GameScreen]. shouldRepaint fires whenever
/// [animValue] or [theme] changes — never hardcoded to false.
class BackgroundPainter extends CustomPainter {
  const BackgroundPainter({required this.theme, required this.animValue});

  final LevelTheme theme;
  final double     animValue; // 0.0 → 1.0, full cycle via AnimationController

  // ── Forest: tree silhouettes ──────────────────────────────────────────────
  // Each entry: [xFrac, heightFrac, trunkWidthFrac]
  static const List<List<double>> _trees = <List<double>>[
    <double>[0.02, 0.55, 0.025], <double>[0.09, 0.68, 0.030],
    <double>[0.16, 0.46, 0.022], <double>[0.83, 0.60, 0.028],
    <double>[0.90, 0.50, 0.024], <double>[0.96, 0.72, 0.032],
  ];
  // Firefly: x, y fractions and per-fly phase offsets (0–2π)
  static const List<double> _ffX  = <double>[0.25, 0.38, 0.55, 0.30, 0.68, 0.44, 0.35, 0.72, 0.50, 0.20];
  static const List<double> _ffY  = <double>[0.60, 0.70, 0.55, 0.80, 0.65, 0.75, 0.50, 0.85, 0.45, 0.72];
  static const List<double> _ffPh = <double>[0.0,  1.2,  2.4,  3.6,  0.8,  2.0,  3.2,  0.4,  1.6,  2.8];
  // Falling leaves: initial y fraction + x fraction
  static const List<double> _lfX  = <double>[0.22, 0.40, 0.58, 0.72, 0.35, 0.62];
  static const List<double> _lfY0 = <double>[0.10, 0.25, 0.05, 0.40, 0.15, 0.30];

  // ── Cave: formations ──────────────────────────────────────────────────────
  // Each entry: [xFrac, widthFrac, lengthFrac]
  static const List<List<double>> _stalactites = <List<double>>[
    <double>[0.05, 0.040, 0.15], <double>[0.12, 0.030, 0.22], <double>[0.20, 0.050, 0.12],
    <double>[0.28, 0.040, 0.19], <double>[0.36, 0.030, 0.25], <double>[0.45, 0.050, 0.10],
    <double>[0.53, 0.040, 0.26], <double>[0.61, 0.030, 0.14], <double>[0.70, 0.050, 0.18],
    <double>[0.78, 0.040, 0.21], <double>[0.86, 0.030, 0.15], <double>[0.93, 0.050, 0.11],
  ];
  static const List<List<double>> _stalagmites = <List<double>>[
    <double>[0.08, 0.035, 0.13], <double>[0.20, 0.040, 0.17], <double>[0.32, 0.030, 0.10],
    <double>[0.42, 0.045, 0.19], <double>[0.55, 0.035, 0.14], <double>[0.65, 0.040, 0.11],
    <double>[0.75, 0.030, 0.21], <double>[0.88, 0.040, 0.16], <double>[0.96, 0.035, 0.09],
  ];
  // Dust mist positions
  static const List<double> _dustX = <double>[0.15, 0.35, 0.55, 0.70, 0.25, 0.80, 0.45, 0.60];
  static const List<double> _dustY = <double>[0.40, 0.55, 0.35, 0.60, 0.70, 0.45, 0.50, 0.65];

  // ── Stone wall: torch positions ───────────────────────────────────────────
  static const List<double> _torchX = <double>[0.25, 0.50, 0.75];
  static const List<double> _torchY = <double>[0.38, 0.22, 0.38];

  // ── Dispatch ──────────────────────────────────────────────────────────────

  @override
  void paint(Canvas canvas, Size size) {
    switch (theme) {
      case LevelTheme.forest:    _drawForest(canvas, size);
      case LevelTheme.cave:      _drawCave(canvas, size);
      case LevelTheme.stoneWall: _drawStoneWall(canvas, size);
    }
  }

  @override
  bool shouldRepaint(BackgroundPainter old) =>
      old.animValue != animValue || old.theme != theme;

  // ── Theme: Forest ─────────────────────────────────────────────────────────

  void _drawForest(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;

    // Gradient base — deep forest green.
    canvas.drawRect(rect,
      Paint()..shader = const LinearGradient(
        begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: <Color>[Color(0xFF0B1A0D), Color(0xFF172E1C)],
      ).createShader(rect));

    // Tree silhouettes along the side edges.
    for (final List<double> t in _trees) {
      _drawTree(canvas, size, t[0], t[1], t[2]);
    }

    // Falling leaves — tiny ellipses drifting down + sideways.
    for (int i = 0; i < _lfX.length; i++) {
      final double fy = (_lfY0[i] + animValue * 0.75) % 1.0;
      final double fx = _lfX[i] + sin(animValue * 2 * pi + i * 1.2) * 0.025;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(size.width * fx.clamp(0.02, 0.98), size.height * fy),
          width: 7, height: 3.5,
        ),
        Paint()..color = const Color(0xFF2A5A1A).withValues(alpha: 0.32),
      );
    }

    // Fireflies — drifting softly glowing dots.
    for (int i = 0; i < _ffX.length; i++) {
      final double pulse  = 0.5 + 0.5 * sin(animValue * 2 * pi + _ffPh[i]);
      final double driftX = sin(animValue * 2 * pi * 0.7 + i * 2.1) * size.width  * 0.015;
      final double driftY = cos(animValue * 2 * pi * 0.5 + i * 1.7) * size.height * 0.009;
      final Offset pos    = Offset(
        size.width  * _ffX[i] + driftX,
        size.height * _ffY[i] + driftY,
      );
      // Layered circles — no blur, just diminishing radii.
      canvas.drawCircle(pos, 6.0, Paint()..color = const Color(0xFFC8FF44).withValues(alpha: 0.07 * pulse));
      canvas.drawCircle(pos, 3.0, Paint()..color = const Color(0xFFE0FF88).withValues(alpha: 0.20 * pulse));
      canvas.drawCircle(pos, 1.5, Paint()..color = const Color(0xFFFFFFBB).withValues(alpha: 0.65 * pulse));
    }
  }

  void _drawTree(Canvas canvas, Size size, double xFrac, double hFrac, double twFrac) {
    final double trunkW = size.width  * twFrac;
    final double trunkH = size.height * hFrac * 0.22;
    final double ground = size.height * 0.88;
    final double cx     = size.width  * xFrac;
    final double trunkY = ground - trunkH;

    // Trunk rectangle.
    canvas.drawRect(
      Rect.fromLTWH(cx - trunkW / 2, trunkY, trunkW, trunkH),
      Paint()..color = const Color(0xFF0E1D0B),
    );

    // Canopy: two overlapping circles of dark green.
    final double r = size.height * hFrac * 0.17;
    canvas.drawCircle(Offset(cx, trunkY),                          r * 1.15,
      Paint()..color = const Color(0xFF163A1A).withValues(alpha: 0.94));
    canvas.drawCircle(Offset(cx + r * 0.22, trunkY - r * 0.32),   r * 0.90,
      Paint()..color = const Color(0xFF0F2C12).withValues(alpha: 0.90));
  }

  // ── Theme: Cave ───────────────────────────────────────────────────────────

  void _drawCave(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;

    // Gradient base — dark brownish stone.
    canvas.drawRect(rect,
      Paint()..shader = const LinearGradient(
        begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: <Color>[Color(0xFF100C0C), Color(0xFF201A18)],
      ).createShader(rect));

    // Stalactites hanging from top.
    for (final List<double> s in _stalactites) {
      _drawFormation(canvas, size, s[0], s[1], s[2], fromTop: true);
    }
    // Stalagmites rising from bottom.
    for (final List<double> s in _stalagmites) {
      _drawFormation(canvas, size, s[0], s[1], s[2], fromTop: false);
    }

    // Crystals at tips of selected formations: indices 2, 5, 8.
    for (final int idx in <int>[2, 5, 8]) {
      final double p1 = 0.5 + 0.5 * sin(animValue * 2 * pi + idx * 1.4);
      final double p2 = 0.5 + 0.5 * sin(animValue * 2 * pi + idx * 1.9);
      _drawCrystal(canvas,
        Offset(size.width  * _stalactites[idx][0], size.height * _stalactites[idx][2]),
        const Color(0xFF00FFEE), p1);
      _drawCrystal(canvas,
        Offset(size.width  * _stalagmites[idx][0], size.height - size.height * _stalagmites[idx][2]),
        const Color(0xFFAA44FF), p2);
    }

    // Drifting dust mist — tiny dim circles.
    for (int i = 0; i < _dustX.length; i++) {
      final double speed = 0.04 + (i % 3) * 0.02;
      final double fx    = (_dustX[i] + animValue * speed) % 1.0;
      final double fy    = _dustY[i] + sin(animValue * 2 * pi + i * 1.3) * 0.012;
      canvas.drawCircle(
        Offset(size.width * fx, size.height * fy.clamp(0.1, 0.9)),
        2.5,
        Paint()..color = const Color(0xFFBBAA9C).withValues(alpha: 0.07),
      );
    }
  }

  void _drawFormation(Canvas canvas, Size size, double xFrac, double widthFrac,
      double lenFrac, {required bool fromTop}) {
    final double cx  = size.width  * xFrac;
    final double hw  = size.width  * widthFrac / 2;
    final double len = size.height * lenFrac;
    final Path   p   = Path();
    if (fromTop) {
      p.moveTo(cx - hw, 0); p.lineTo(cx + hw, 0); p.lineTo(cx, len);
    } else {
      p.moveTo(cx - hw, size.height); p.lineTo(cx + hw, size.height); p.lineTo(cx, size.height - len);
    }
    p.close();
    canvas.drawPath(p, Paint()..color = const Color(0xFF2C2218));
  }

  // Layered circles for crystal glow — no blur per-spec.
  void _drawCrystal(Canvas canvas, Offset pos, Color color, double pulse) {
    canvas.drawCircle(pos, 9, Paint()..color = color.withValues(alpha: 0.04 * pulse));
    canvas.drawCircle(pos, 4, Paint()..color = color.withValues(alpha: 0.16 * pulse));
    canvas.drawCircle(pos, 2, Paint()..color = color.withValues(alpha: 0.42 * pulse));
  }

  // ── Theme: Stone Wall ─────────────────────────────────────────────────────

  void _drawStoneWall(Canvas canvas, Size size) {
    // Dark mortar base.
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF0D0C0B));

    const double bW  = 54.0; // block width
    const double bH  = 28.0; // block height
    const double gap = 3.0;

    final int rows = (size.height / (bH + gap)).ceil() + 2;
    final int cols = (size.width  / (bW + gap)).ceil() + 2;

    for (int row = 0; row <= rows; row++) {
      final double offsetX = row.isOdd ? (bW + gap) / 2 : 0;
      for (int col = -1; col <= cols; col++) {
        final double bx = col * (bW + gap) + offsetX;
        final double by = row * (bH + gap);

        // Deterministic per-block brightness ±10 out of 0x28 base.
        final int seed  = row * 97 + (col + 5) * 53;
        final int var10 = (seed % 21) - 10; // −10 … +10
        final int gray  = (0x28 + var10).clamp(0x18, 0x38);
        final Color blockColor = Color.fromARGB(255, gray, gray - 1, gray - 2);

        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(bx + gap, by + gap, bW - gap, bH - gap),
            const Radius.circular(2),
          ),
          Paint()..color = blockColor,
        );

        // Crack on roughly 1-in-13 blocks.
        if (seed % 13 == 0) {
          _drawWallCrack(canvas, bx + gap, by + gap, bW - gap, bH - gap, seed);
        }
      }
    }

    // Flickering torches at fixed positions.
    for (int i = 0; i < _torchX.length; i++) {
      _drawTorch(canvas, Offset(size.width * _torchX[i], size.height * _torchY[i]), i);
    }
  }

  void _drawWallCrack(Canvas canvas, double bx, double by, double bw, double bh, int seed) {
    final double sx = bx + bw * (0.20 + (seed % 5) * 0.12);
    final double sy = by + bh * (0.30 + (seed % 3) * 0.15);
    final Path crack = Path()
      ..moveTo(sx, sy)
      ..relativeLineTo(bw * 0.14, ((seed % 5) - 2.0) * bh * 0.14)
      ..relativeLineTo(bw * 0.10, ((seed % 7) - 3.0) * bh * 0.10);
    canvas.drawPath(crack,
      Paint()
        ..color       = const Color(0xFF080706).withValues(alpha: 0.65)
        ..strokeWidth = 0.9
        ..style       = PaintingStyle.stroke);
  }

  // Torch with a flickering layered flame — no blur per-spec.
  void _drawTorch(Canvas canvas, Offset pos, int index) {
    // Bracket
    canvas.drawRect(
      Rect.fromCenter(center: pos, width: 6, height: 14),
      Paint()..color = const Color(0xFF2A2218),
    );

    // Two independent flicker phases so the flame isn't perfectly symmetric.
    final double fA = 0.5 + 0.5 * sin(animValue * 2 * pi * 1.3 + index * 1.1);
    final double fB = 0.5 + 0.5 * sin(animValue * 2 * pi * 0.9 + index * 1.9 + 1.2);
    final Offset flame = Offset(
      pos.dx + sin(animValue * 2 * pi * 0.7 + index * 0.8) * 2,
      pos.dy - 13,
    );

    canvas.drawCircle(flame, 18, Paint()..color = const Color(0xFFFF8800).withValues(alpha: 0.030 * fA));
    canvas.drawCircle(flame, 10, Paint()..color = const Color(0xFFFF8800).withValues(alpha: 0.075 * fA));
    canvas.drawCircle(flame,  6, Paint()..color = const Color(0xFFFFAA00).withValues(alpha: 0.160 * fB));
    canvas.drawCircle(flame,  3, Paint()..color = const Color(0xFFFFCC44).withValues(alpha: 0.420 * fA));
    canvas.drawCircle(flame,  1.5, Paint()..color = const Color(0xFFFFFFBB).withValues(alpha: 0.88));
  }
}
