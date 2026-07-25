import 'dart:math';

import 'package:flutter/material.dart';

import 'background_painter.dart';
import 'game_engine.dart';

/// Renders the gameplay layer (bricks, ball, paddle, HUD, overlays).
///
/// The background is drawn by [BackgroundPainter] in a separate
/// [CustomPaint] behind this one — this painter must NOT fill the canvas
/// with a solid colour.
class GamePainter extends CustomPainter {
  const GamePainter({required this.engine});

  final GameEngine engine;

  // ── Shared palette ─────────────────────────────────────────────────────────

  static const Color _livesColor = Color(0xFFFF3B6B);
  static const Color _scoreColor = Color(0xFF5AD1FF);
  static const Color _scoreGlow  = Color(0xFF3BD1FF);

  LevelTheme get _theme => levelTheme(engine.currentLevel);

  @override
  void paint(Canvas canvas, Size size) {
    // Vignette first — darkens edges so gameplay area pops.
    _drawVignette(canvas, size);
    _drawBricks(canvas);
    _drawExplosions(canvas);
    _drawParticles(canvas);
    _drawFloatingTexts(canvas);

    for (int i = 0; i < engine.balls.length; i++) {
      if (i < engine.ballTrails.length) {
        _drawBallTrail(canvas, engine.ballTrails[i], engine.balls[i].radius);
      }
      _drawBall(canvas, engine.balls[i]);
    }

    _drawLaserBolts(canvas);
    _drawPowerUps(canvas);
    _drawPaddle(canvas);
    _drawHUD(canvas, size);

    if (engine.gameState == GameState.gameOver) {
      _drawGameOverOverlay(canvas, size);
    } else if (engine.gameState == GameState.levelComplete) {
      _drawLevelCompleteOverlay(canvas, size);
    }
  }

  // ── Vignette ───────────────────────────────────────────────────────────────

  void _drawVignette(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    canvas.drawRect(rect,
      Paint()..shader = RadialGradient(
        center: Alignment.center, radius: 0.9,
        colors: <Color>[Colors.transparent, const Color(0xFF000000).withValues(alpha: 0.38)],
        stops:  const <double>[0.45, 1.0],
      ).createShader(rect));
  }

  // ── Bricks ─────────────────────────────────────────────────────────────────

  void _drawBricks(Canvas canvas) {
    for (final Brick brick in engine.bricks) {
      if (!brick.isAlive) continue;
      switch (_theme) {
        case LevelTheme.forest:    _drawWoodBrick(canvas, brick);
        case LevelTheme.cave:      _drawRockBrick(canvas, brick);
        case LevelTheme.stoneWall: _drawStoneBrick(canvas, brick);
      }
    }
  }

  // Draws deterministic damage cracks and chipped corners based on damage stage.
  // All positions are seed-derived from brick coords so they're stable across frames.
  void _drawDamageCracks(Canvas canvas, Brick brick) {
    final int stage = brick.damageStage;
    if (stage == 0) return;

    final int   bseed = brick.x.toInt() * 7 + brick.y.toInt() * 13;
    final Paint cp    = Paint()
      ..color       = const Color(0xFF000000).withValues(alpha: 0.72)
      ..strokeWidth = 1.0
      ..style       = PaintingStyle.stroke
      ..strokeCap   = StrokeCap.round;

    // Primary crack: runs top → middle → bottom of the brick.
    final double x0  = brick.x + brick.width  * (0.22 + (bseed % 6) * 0.07);
    final double xm  = x0 + brick.width * ((bseed % 3 - 1) * 0.09);
    final double x1  = xm + brick.width * ((bseed % 4 - 2) * 0.07);
    canvas.drawPath(
      Path()
        ..moveTo(x0, brick.y + 1)
        ..lineTo(xm, brick.y + brick.height * 0.55)
        ..lineTo(x1, brick.y + brick.height - 1),
      cp,
    );

    if (stage >= 2) {
      // Second crack at a different horizontal position.
      final double sx  = brick.x + brick.width * (0.55 + (bseed % 4) * 0.06);
      final double sxm = sx - brick.width * 0.11;
      final double sx1 = sxm + brick.width * 0.09;
      canvas.drawPath(
        Path()
          ..moveTo(sx, brick.y + 1)
          ..lineTo(sxm, brick.y + brick.height * 0.42)
          ..lineTo(sx1, brick.y + brick.height - 1),
        cp..color = const Color(0xFF000000).withValues(alpha: 0.55),
      );

      // Chipped top-left corner to show structural damage.
      canvas.drawPath(
        Path()
          ..moveTo(brick.x, brick.y)
          ..lineTo(brick.x + brick.width * 0.12, brick.y)
          ..lineTo(brick.x, brick.y + brick.height * 0.30)
          ..close(),
        Paint()..color = const Color(0xFF000000).withValues(alpha: 0.42),
      );
    }
  }

  // Forest: wood plank — brown gradient, grain lines, damage stages.
  void _drawWoodBrick(Canvas canvas, Brick brick) {
    final int   stage   = brick.damageStage;
    final Rect  rect    = Rect.fromLTWH(brick.x, brick.y, brick.width, brick.height);
    final RRect rounded = RRect.fromRectAndRadius(rect, const Radius.circular(3));

    // Glow dims with damage.
    canvas.drawRRect(rounded,
      Paint()
        ..color      = brick.color.withValues(alpha: stage == 0 ? 0.28 : stage == 1 ? 0.16 : 0.08)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));

    // Wood gradient darkens at each hit.
    final List<Color> grad = stage == 0
        ? const <Color>[Color(0xFF8B521E), Color(0xFF5E3210)]
        : stage == 1
            ? const <Color>[Color(0xFF6B3A10), Color(0xFF3E1C06)]
            : const <Color>[Color(0xFF4A2808), Color(0xFF251004)];
    canvas.drawRRect(rounded,
      Paint()..shader = LinearGradient(
        begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: grad,
      ).createShader(rect));

    // Horizontal grain lines.
    final Paint grain = Paint()
      ..color       = const Color(0xFF3A1D08).withValues(alpha: 0.40)
      ..strokeWidth = 0.8;
    for (int g = 1; g <= 3; g++) {
      final double gy = brick.y + brick.height * g / 4;
      canvas.drawLine(Offset(brick.x + 3, gy), Offset(brick.x + brick.width - 3, gy), grain);
    }

    // Top sheen fades with damage.
    if (stage < 2) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(brick.x + 2, brick.y + 1, brick.width - 4, 2),
          const Radius.circular(1),
        ),
        Paint()..color = Colors.white.withValues(alpha: stage == 0 ? 0.28 : 0.12));
    }

    _drawDamageCracks(canvas, brick);
  }

  // Cave: rock chunk — gray gradient, inner shadow, damage stages + cracks.
  void _drawRockBrick(Canvas canvas, Brick brick) {
    final int   stage   = brick.damageStage;
    final Rect  rect    = Rect.fromLTWH(brick.x, brick.y, brick.width, brick.height);
    final RRect rounded = RRect.fromRectAndRadius(rect, const Radius.circular(4));

    canvas.drawRRect(rounded,
      Paint()
        ..color      = brick.color.withValues(alpha: stage == 0 ? 0.22 : stage == 1 ? 0.13 : 0.06)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));

    final List<Color> grad = stage == 0
        ? const <Color>[Color(0xFF626058), Color(0xFF3C3A36)]
        : stage == 1
            ? const <Color>[Color(0xFF4A4846), Color(0xFF2E2C2A)]
            : const <Color>[Color(0xFF32302E), Color(0xFF1C1A18)];
    canvas.drawRRect(rounded,
      Paint()..shader = LinearGradient(
        begin: Alignment.topLeft, end: Alignment.bottomRight, colors: grad,
      ).createShader(rect));

    // Inner shadow for rough surface feel.
    canvas.drawRect(
      Rect.fromLTWH(brick.x + 4, brick.y + 3, brick.width - 8, brick.height - 6),
      Paint()..color = const Color(0xFF2A2825).withValues(alpha: 0.35));

    // Decorative surface crack on fresh bricks (seed-based, ~1/3 of bricks).
    final int seed = brick.x.toInt() * 7 + brick.y.toInt() * 13;
    if (stage == 0 && seed % 3 == 0) {
      final double crx = brick.x + brick.width  * (0.25 + (seed % 5) * 0.10);
      final double cry = brick.y + brick.height * (0.20 + (seed % 4) * 0.15);
      canvas.drawPath(
        Path()
          ..moveTo(crx, cry)
          ..relativeLineTo( brick.width * 0.18, brick.height * 0.25)
          ..relativeLineTo(-brick.width * 0.10, brick.height * 0.20),
        Paint()
          ..color       = const Color(0xFF1A1714).withValues(alpha: 0.70)
          ..strokeWidth = 0.9
          ..style       = PaintingStyle.stroke);
    }

    // Damage cracks (stage 1 and 2).
    _drawDamageCracks(canvas, brick);

    if (stage < 2) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(brick.x + 2, brick.y + 1, brick.width - 4, 2),
          const Radius.circular(1),
        ),
        Paint()..color = Colors.white.withValues(alpha: stage == 0 ? 0.16 : 0.07));
    }
  }

  // Stone wall: carved block — bevel edges, fill darkens with damage.
  void _drawStoneBrick(Canvas canvas, Brick brick) {
    final int   stage   = brick.damageStage;
    final Rect  rect    = Rect.fromLTWH(brick.x, brick.y, brick.width, brick.height);
    final RRect rounded = RRect.fromRectAndRadius(rect, const Radius.circular(3));

    canvas.drawRRect(rounded,
      Paint()
        ..color      = brick.color.withValues(alpha: stage == 0 ? 0.30 : stage == 1 ? 0.18 : 0.08)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));

    // Stone fill darkens with damage.
    final Color fill = stage == 0
        ? const Color(0xFF6E6A64)
        : stage == 1 ? const Color(0xFF545250) : const Color(0xFF3A3836);
    canvas.drawRRect(rounded, Paint()..color = fill);

    // Bevel edges — lighten at top-left, darken at bottom-right.
    // Bevel strength fades with damage (structurally breaking apart).
    if (stage < 2) {
      final double hiA  = stage == 0 ? 0.38 : 0.20;
      final double hiA2 = stage == 0 ? 0.22 : 0.10;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(brick.x + 1, brick.y + 1, brick.width - 2, 2.5), const Radius.circular(1)),
        Paint()..color = Colors.white.withValues(alpha: hiA));
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(brick.x + 1, brick.y + 1, 2.5, brick.height - 2), const Radius.circular(1)),
        Paint()..color = Colors.white.withValues(alpha: hiA2));
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(brick.x + 1, brick.y + brick.height - 3.5, brick.width - 2, 2.5), const Radius.circular(1)),
        Paint()..color = const Color(0xFF000000).withValues(alpha: 0.32));
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(brick.x + brick.width - 3.5, brick.y + 1, 2.5, brick.height - 2), const Radius.circular(1)),
        Paint()..color = const Color(0xFF000000).withValues(alpha: 0.22));
    }

    _drawDamageCracks(canvas, brick);
  }

  // ── Paddle ─────────────────────────────────────────────────────────────────

  // Returns the ambient glow accent colour for the current level theme.
  // Shape/fill never changes — only the outer glow shifts slightly.
  Color get _paddleGlowColor => switch (_theme) {
    LevelTheme.forest    => const Color(0xFF00FFFF), // cyan
    LevelTheme.cave      => const Color(0xFF9B6BFF), // purple-ish
    LevelTheme.stoneWall => const Color(0xFFFFCE44), // gold
  };

  void _drawPaddle(Canvas canvas) {
    final Paddle paddle = engine.paddle;
    final Rect   rect   = Rect.fromLTWH(paddle.leftEdge, paddle.topEdge, paddle.width, paddle.height);
    final RRect  rr     = RRect.fromRectAndRadius(rect, const Radius.circular(7));

    // Ambient glow — tinted to match the current level theme accent.
    canvas.drawRRect(rr,
      Paint()
        ..color      = _paddleGlowColor.withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));

    // Power-up pickup flash pulse.
    if (engine.paddlePulse > 0) {
      final double pulse = engine.paddlePulse;
      canvas.drawRRect(rr,
        Paint()
          ..color      = engine.lastPowerUpColor.withValues(alpha: pulse * 0.50)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 18 * pulse));
    }

    // Extra pulsing glow when laser is armed.
    if (engine.laserArmed) {
      final double pulse = (engine.frameCount % 30) / 30.0;
      canvas.drawRRect(rr,
        Paint()
          ..color      = const Color(0xFF3BD1FF).withValues(alpha: 0.22 + pulse * 0.30)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16));
    }

    // Gradient fill — always neon cyan, theme-independent.
    canvas.drawRRect(rr,
      Paint()..shader = const LinearGradient(
        begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: <Color>[Color(0xFF5AFFFF), Color(0xFF00E0FF)],
      ).createShader(rect));

    // Top highlight strip.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(paddle.leftEdge + 4, paddle.topEdge + 2, paddle.width - 8, 2.5),
        const Radius.circular(1),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.55));
  }

  // ── Ball trail ─────────────────────────────────────────────────────────────

  void _drawBallTrail(Canvas canvas, List<Offset> trail, double ballRadius) {
    if (trail.isEmpty) return;

    final Color trailColor = engine.fireballActive
        ? const Color(0xFFFF8E3B)
        : engine.bombBallActive
            ? const Color(0xFFFFD23B)
            : const Color(0xFF3BD1FF);

    final int len = trail.length;
    for (int i = 0; i < len; i++) {
      final double t      = (i + 1) / len;
      final double alpha  = 0.05 + t * 0.35;
      final double radius = ballRadius * (0.25 + t * 0.75);

      if (t > 0.5) {
        canvas.drawCircle(trail[i], radius,
          Paint()
            ..color      = trailColor.withValues(alpha: alpha * 0.5)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
      }
      canvas.drawCircle(trail[i], radius, Paint()..color = trailColor.withValues(alpha: alpha));
    }
  }

  // ── Floating score texts ───────────────────────────────────────────────────

  void _drawFloatingTexts(Canvas canvas) {
    for (final FloatingText ft in engine.floatingTexts) {
      final double alpha = ft.life.clamp(0.0, 1.0);
      final TextPainter tp = TextPainter(
        text: TextSpan(
          text: ft.text,
          style: TextStyle(
            color:      ft.color.withValues(alpha: alpha),
            fontSize:   13,
            fontWeight: FontWeight.bold,
            fontFamily: 'monospace',
            shadows:    <Shadow>[
              Shadow(color: ft.color.withValues(alpha: alpha * 0.7), blurRadius: 8),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(ft.x - tp.width / 2, ft.y - tp.height / 2));
    }
  }

  // ── Particles ──────────────────────────────────────────────────────────────

  void _drawParticles(Canvas canvas) {
    for (final Particle p in engine.particles) {
      final double radius = p.size * p.life;
      final double alpha  = p.life.clamp(0.0, 1.0);

      canvas.drawCircle(Offset(p.x, p.y), radius * 1.8,
        Paint()
          ..color      = p.color.withValues(alpha: alpha * 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
      canvas.drawCircle(Offset(p.x, p.y), radius,
        Paint()..color = p.color.withValues(alpha: alpha));
    }
  }

  // ── Ball ───────────────────────────────────────────────────────────────────

  void _drawBall(Canvas canvas, Ball ball) {
    final Offset center = Offset(ball.x, ball.y);

    if (engine.fireballActive) {
      canvas.drawCircle(center, ball.radius * 1.6,
        Paint()
          ..color      = const Color(0xFFFF8E3B).withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
      canvas.drawCircle(center, ball.radius,
        Paint()..color = const Color(0xFF3BD1FF).withValues(alpha: 0.95));
    } else if (engine.bombBallActive) {
      canvas.drawCircle(center, ball.radius,
        Paint()
          ..color      = const Color(0xFFFFD23B).withValues(alpha: 0.55)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
      canvas.drawCircle(center, ball.radius, Paint()..color = const Color(0xFFFFD23B));
    } else {
      // Outer wide glow.
      canvas.drawCircle(center, ball.radius * 1.4,
        Paint()
          ..color      = const Color(0xFF3BD1FF).withValues(alpha: 0.20)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
      // Inner tight glow.
      canvas.drawCircle(center, ball.radius,
        Paint()
          ..color      = const Color(0xFF5AD1FF).withValues(alpha: 0.55)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
      // White core.
      canvas.drawCircle(center, ball.radius, Paint()..color = Colors.white);
    }
  }

  // ── Laser bolts ────────────────────────────────────────────────────────────

  void _drawLaserBolts(Canvas canvas) {
    for (final LaserBolt bolt in engine.laserBolts) {
      final Offset tip  = Offset(bolt.x, bolt.y);
      final Offset base = Offset(bolt.x, bolt.y + LaserBolt.length);

      canvas.drawLine(tip, base,
        Paint()
          ..color       = const Color(0xFF3BD1FF).withValues(alpha: 0.45)
          ..strokeWidth = 7
          ..maskFilter  = const MaskFilter.blur(BlurStyle.normal, 8));
      canvas.drawLine(tip, base,
        Paint()
          ..color       = Colors.white
          ..strokeWidth = LaserBolt.width);
    }
  }

  // ── Explosions ─────────────────────────────────────────────────────────────

  void _drawExplosions(Canvas canvas) {
    for (final Explosion e in engine.explosions) {
      final double radius = e.progress * Explosion.maxRadius;
      final double fade   = (1.0 - e.progress).clamp(0.0, 1.0);
      final Offset center = Offset(e.x, e.y);

      canvas.drawCircle(center, radius,
        Paint()
          ..color      = const Color(0xFFFFD23B).withValues(alpha: fade * 0.5)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 20 * fade));
      canvas.drawCircle(center, radius * 0.45,
        Paint()..color = Colors.white.withValues(alpha: fade * 0.7));
    }
  }

  // ── Power-ups ──────────────────────────────────────────────────────────────

  void _drawPowerUps(Canvas canvas) {
    for (final PowerUp p in engine.activePowerUps) {
      _drawSinglePowerUp(canvas, p);
    }
  }

  // Returns the glow/border colour for each power-up type.
  static Color _powerUpColor(PowerUpType type) => switch (type) {
    PowerUpType.growPaddle   => const Color(0xFF3BFF8E),
    PowerUpType.shrinkPaddle => const Color(0xFFFF3B6B),
    PowerUpType.multiBall    => const Color(0xFF7B6BFF),
    PowerUpType.slowBall     => const Color(0xFF3BD1FF),
    PowerUpType.growBall     => const Color(0xFF3BFF8E),
    PowerUpType.shrinkBall   => const Color(0xFFFF8E3B),
    PowerUpType.extraLife    => const Color(0xFFFF3B6B),
    PowerUpType.laser        => const Color(0xFF3BD1FF),
    PowerUpType.fireball     => const Color(0xFFFF8E3B),
    PowerUpType.bombBall     => const Color(0xFFFFD23B),
    PowerUpType.danger       => const Color(0xFFFF3B6B),
  };

  // Destructive power-ups signal danger via angular capsule shape.
  static bool _isDestructive(PowerUpType type) =>
      type == PowerUpType.shrinkPaddle ||
      type == PowerUpType.shrinkBall   ||
      type == PowerUpType.danger;

  void _drawSinglePowerUp(Canvas canvas, PowerUp p) {
    final Color  color  = _powerUpColor(p.type);
    final Offset center = Offset(p.x, p.y);
    const double w      = PowerUp.width;
    const double h      = PowerUp.height;

    if (_isDestructive(p.type)) {
      // Angular hexagon — flat left/right points signal danger.
      final double indent = h * 0.42;
      final Path hex = Path()
        ..moveTo(p.x - w / 2 + indent, p.y - h / 2)
        ..lineTo(p.x + w / 2 - indent, p.y - h / 2)
        ..lineTo(p.x + w / 2,          p.y)
        ..lineTo(p.x + w / 2 - indent, p.y + h / 2)
        ..lineTo(p.x - w / 2 + indent, p.y + h / 2)
        ..lineTo(p.x - w / 2,          p.y)
        ..close();
      canvas.drawPath(hex,
        Paint()
          ..color      = color.withValues(alpha: 0.32)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
      canvas.drawPath(hex, Paint()..color = const Color(0xFF0A0B1A));
      canvas.drawPath(hex,
        Paint()
          ..color       = color.withValues(alpha: 0.85)
          ..style       = PaintingStyle.stroke
          ..strokeWidth = 1.5);
    } else {
      // Rounded pill — friendly / helpful.
      final RRect rr = RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: w, height: h),
        const Radius.circular(8),
      );
      canvas.drawRRect(rr,
        Paint()
          ..color      = color.withValues(alpha: 0.30)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
      canvas.drawRRect(rr, Paint()..color = const Color(0xFF0A0B1A));
      canvas.drawRRect(rr,
        Paint()
          ..color       = color.withValues(alpha: 0.85)
          ..style       = PaintingStyle.stroke
          ..strokeWidth = 1.5);
    }

    _drawPowerUpIcon(canvas, p.type, center, color);
  }

  // Icon radius — fits comfortably inside the 22×16 capsule.
  static const double _ir = 4.2;

  void _drawPowerUpIcon(Canvas canvas, PowerUpType type, Offset c, Color color) {
    final Paint fp = Paint()..color = color; // filled
    final Paint sp = Paint()               // stroked
      ..color       = color
      ..strokeWidth = 1.4
      ..style       = PaintingStyle.stroke
      ..strokeCap   = StrokeCap.round;

    switch (type) {
      case PowerUpType.growPaddle:
        // Up arrow + down arrow
        canvas.drawPath(
          Path()..moveTo(c.dx, c.dy - _ir)..lineTo(c.dx - _ir * 0.6, c.dy - _ir * 0.3)..lineTo(c.dx + _ir * 0.6, c.dy - _ir * 0.3)..close(),
          fp);
        canvas.drawPath(
          Path()..moveTo(c.dx, c.dy + _ir)..lineTo(c.dx - _ir * 0.6, c.dy + _ir * 0.3)..lineTo(c.dx + _ir * 0.6, c.dy + _ir * 0.3)..close(),
          fp);

      case PowerUpType.shrinkPaddle:
        // Bar + single down arrow
        canvas.drawLine(Offset(c.dx - _ir * 0.85, c.dy - _ir * 0.85), Offset(c.dx + _ir * 0.85, c.dy - _ir * 0.85), sp);
        canvas.drawPath(
          Path()..moveTo(c.dx, c.dy + _ir * 0.9)..lineTo(c.dx - _ir * 0.7, c.dy - _ir * 0.2)..lineTo(c.dx + _ir * 0.7, c.dy - _ir * 0.2)..close(),
          fp);

      case PowerUpType.multiBall:
        // Three dots in a row
        canvas.drawCircle(Offset(c.dx - _ir * 0.95, c.dy), _ir * 0.38, fp);
        canvas.drawCircle(c, _ir * 0.38, fp);
        canvas.drawCircle(Offset(c.dx + _ir * 0.95, c.dy), _ir * 0.38, fp);

      case PowerUpType.slowBall:
        // Hourglass shape
        canvas.drawPath(
          Path()
            ..moveTo(c.dx - _ir * 0.72, c.dy - _ir)
            ..lineTo(c.dx + _ir * 0.72, c.dy - _ir)
            ..lineTo(c.dx, c.dy)
            ..lineTo(c.dx + _ir * 0.72, c.dy + _ir)
            ..lineTo(c.dx - _ir * 0.72, c.dy + _ir)
            ..lineTo(c.dx, c.dy)
            ..close(),
          fp);

      case PowerUpType.growBall:
        // Circle + 4 outward tick marks (N/S/E/W)
        canvas.drawCircle(c, _ir * 0.45, sp);
        for (int i = 0; i < 4; i++) {
          final double a = i * pi / 2;
          canvas.drawLine(
            Offset(c.dx + cos(a) * _ir * 0.60, c.dy + sin(a) * _ir * 0.60),
            Offset(c.dx + cos(a) * _ir,         c.dy + sin(a) * _ir),
            sp);
        }

      case PowerUpType.shrinkBall:
        // Circle + 4 inward tick marks
        canvas.drawCircle(c, _ir * 0.35, sp);
        for (int i = 0; i < 4; i++) {
          final double a = i * pi / 2;
          canvas.drawLine(
            Offset(c.dx + cos(a) * _ir,         c.dy + sin(a) * _ir),
            Offset(c.dx + cos(a) * _ir * 0.55, c.dy + sin(a) * _ir * 0.55),
            sp);
        }

      case PowerUpType.extraLife:
        // Heart
        canvas.drawPath(_heartPath(c.dx, c.dy + _ir * 0.1, _ir * 0.78), fp);

      case PowerUpType.laser:
        // Lightning bolt zigzag
        canvas.drawPath(
          Path()
            ..moveTo(c.dx + _ir * 0.25, c.dy - _ir)
            ..lineTo(c.dx - _ir * 0.35, c.dy - _ir * 0.05)
            ..lineTo(c.dx + _ir * 0.12, c.dy - _ir * 0.05)
            ..lineTo(c.dx - _ir * 0.25, c.dy + _ir)
            ..lineTo(c.dx + _ir * 0.35, c.dy + _ir * 0.05)
            ..lineTo(c.dx - _ir * 0.12, c.dy + _ir * 0.05)
            ..close(),
          fp);

      case PowerUpType.fireball:
        // Teardrop flame pointing up
        canvas.drawPath(
          Path()
            ..moveTo(c.dx, c.dy + _ir)
            ..cubicTo(c.dx - _ir * 0.75, c.dy + _ir * 0.3, c.dx - _ir * 0.6, c.dy - _ir * 0.4, c.dx, c.dy - _ir)
            ..cubicTo(c.dx + _ir * 0.6, c.dy - _ir * 0.4, c.dx + _ir * 0.75, c.dy + _ir * 0.3, c.dx, c.dy + _ir)
            ..close(),
          fp);

      case PowerUpType.bombBall:
        // Circle + 8 radiating lines
        canvas.drawCircle(c, _ir * 0.42, fp);
        for (int i = 0; i < 8; i++) {
          final double a = i * pi / 4 + pi / 8;
          canvas.drawLine(
            Offset(c.dx + cos(a) * _ir * 0.56, c.dy + sin(a) * _ir * 0.56),
            Offset(c.dx + cos(a) * _ir,         c.dy + sin(a) * _ir),
            sp);
        }

      case PowerUpType.danger:
        // Geometric skull: oval head + two eye holes + three teeth
        final Paint dark = Paint()..color = const Color(0xFF0A0B1A);
        canvas.drawOval(
          Rect.fromCenter(center: Offset(c.dx, c.dy - _ir * 0.10), width: _ir * 1.55, height: _ir * 1.45),
          fp);
        // Eye cutouts (dark circles over the filled oval)
        canvas.drawCircle(Offset(c.dx - _ir * 0.37, c.dy - _ir * 0.12), _ir * 0.30, dark);
        canvas.drawCircle(Offset(c.dx + _ir * 0.37, c.dy - _ir * 0.12), _ir * 0.30, dark);
        // Three rectangular teeth at the bottom of the skull
        for (int i = 0; i < 3; i++) {
          canvas.drawRect(
            Rect.fromLTWH(c.dx - _ir * 0.55 + i * _ir * 0.55, c.dy + _ir * 0.48, _ir * 0.36, _ir * 0.50),
            fp);
        }
    }
  }

  // ── HUD ────────────────────────────────────────────────────────────────────
  // Row 1 (y ≈ 42–47): neon hearts top-left | SCORE top-right
  // Row 2 (y ≈ 64):    LVL left | BEST centred

  void _drawHUD(Canvas canvas, Size size) {
    _drawHudBar(canvas, size);
    _drawLives(canvas);
    _drawScore(canvas, size);
    _drawLevel(canvas);
    _drawBest(canvas, size);
  }

  void _drawHudBar(Canvas canvas, Size size) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, 82),
      Paint()..shader = LinearGradient(
        begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: <Color>[const Color(0xFF000000).withValues(alpha: 0.58), Colors.transparent],
      ).createShader(Rect.fromLTWH(0, 0, size.width, 82)));
  }

  // Neon bezier hearts for lives — filled (alive) or dim outline (lost).
  void _drawLives(Canvas canvas) {
    const double heartR  = 5.5;
    const double spacing = 20;
    const double startX  = 18;
    const double heartY  = 47;

    for (int i = 0; i < 3; i++) {
      final double cx    = startX + i * spacing;
      final bool   alive = i < engine.lives;
      final Path   path  = _heartPath(cx, heartY, heartR);

      if (alive) {
        canvas.drawPath(path,
          Paint()
            ..color      = _livesColor.withValues(alpha: 0.50)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
        canvas.drawPath(path, Paint()..color = _livesColor);
      } else {
        canvas.drawPath(path,
          Paint()
            ..color       = _livesColor.withValues(alpha: 0.22)
            ..style       = PaintingStyle.stroke
            ..strokeWidth = 1.2);
      }
    }
  }

  static Path _heartPath(double cx, double cy, double r) {
    return Path()
      ..moveTo(cx, cy + r)
      ..cubicTo(cx - r * 2.2, cy + r * 0.3, cx - r * 2.2, cy - r * 0.8, cx, cy - r * 0.15)
      ..cubicTo(cx + r * 2.2, cy - r * 0.8, cx + r * 2.2, cy + r * 0.3, cx, cy + r)
      ..close();
  }

  void _drawLevel(Canvas canvas) {
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: 'LVL  ${engine.currentLevel}',
        style: TextStyle(
          color:         _scoreColor.withValues(alpha: 0.65),
          fontSize:      12,
          fontFamily:    'monospace',
          letterSpacing: 1.2,
          shadows:       <Shadow>[Shadow(color: _scoreGlow.withValues(alpha: 0.40), blurRadius: 6)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, const Offset(16, 64));
  }

  void _drawBest(Canvas canvas, Size canvasSize) {
    if (engine.highScore == 0) return;
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: 'BEST  ${engine.highScore.toString().padLeft(4, '0')}',
        style: TextStyle(
          color:         _scoreColor.withValues(alpha: 0.50),
          fontSize:      12,
          fontFamily:    'monospace',
          letterSpacing: 1.2,
          shadows:       <Shadow>[Shadow(color: _scoreGlow.withValues(alpha: 0.30), blurRadius: 6)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset((canvasSize.width - tp.width) / 2, 64));
  }

  void _drawScore(Canvas canvas, Size canvasSize) {
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: 'SCORE  ${engine.score.toString().padLeft(4, '0')}',
        style: const TextStyle(
          color:         _scoreColor,
          fontSize:      16,
          fontFamily:    'monospace',
          letterSpacing: 1.5,
          shadows:       <Shadow>[Shadow(color: _scoreGlow, blurRadius: 8)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(canvasSize.width - tp.width - 16, 42));
  }

  // ── Overlays ───────────────────────────────────────────────────────────────

  void _drawGameOverOverlay(Canvas canvas, Size size) {
    _drawDimOverlay(canvas, size);

    if (engine.isNewHighScore) {
      _drawCenteredText(canvas, size,
          text: 'GAME OVER', color: Colors.white, fontSize: 32, bold: true,
          glowColor: _livesColor, glowRadius: 18, yOffset: -90);
      _drawCenteredText(canvas, size,
          text: '✦  NEW BEST  ✦',
          color: const Color(0xFFFFD700), fontSize: 18, bold: true,
          glowColor: const Color(0xFFFFD700), glowRadius: 16, yOffset: -50);
      _drawOverlaySeparator(canvas, size, yOffset: -24);
      _drawCenteredText(canvas, size,
          text: 'SCORE  ${engine.score.toString().padLeft(4, '0')}',
          color: _scoreColor, fontSize: 18,
          glowColor: _scoreGlow, glowRadius: 10, yOffset: -4);
      _drawCenteredText(canvas, size,
          text: 'BEST   ${engine.highScore.toString().padLeft(4, '0')}',
          color: _scoreColor.withValues(alpha: 0.60), fontSize: 14, yOffset: 26);
      _drawOverlaySeparator(canvas, size, yOffset: 50);
      _drawCenteredText(canvas, size,
          text: 'TAP TO RESTART', color: const Color(0xFF7A85A8),
          fontSize: 13, yOffset: 68);
    } else {
      _drawCenteredText(canvas, size,
          text: 'GAME OVER', color: Colors.white, fontSize: 32, bold: true,
          glowColor: _livesColor, glowRadius: 18, yOffset: -68);
      _drawOverlaySeparator(canvas, size, yOffset: -34);
      _drawCenteredText(canvas, size,
          text: 'SCORE  ${engine.score.toString().padLeft(4, '0')}',
          color: _scoreColor, fontSize: 18,
          glowColor: _scoreGlow, glowRadius: 10, yOffset: -14);
      _drawCenteredText(canvas, size,
          text: 'BEST   ${engine.highScore.toString().padLeft(4, '0')}',
          color: _scoreColor.withValues(alpha: 0.60), fontSize: 14, yOffset: 18);
      _drawOverlaySeparator(canvas, size, yOffset: 42);
      _drawCenteredText(canvas, size,
          text: 'TAP TO RESTART', color: const Color(0xFF7A85A8),
          fontSize: 13, yOffset: 60);
    }
  }

  void _drawLevelCompleteOverlay(Canvas canvas, Size size) {
    _drawDimOverlay(canvas, size);
    _drawCenteredText(canvas, size,
        text: 'LEVEL ${engine.currentLevel}', color: Colors.white,
        fontSize: 30, bold: true,
        glowColor: _scoreGlow, glowRadius: 18, yOffset: -30);
    _drawCenteredText(canvas, size,
        text: 'GET READY',
        color: _scoreColor.withValues(alpha: 0.70),
        fontSize: 13, letterSpacing: 3.0, yOffset: 10);
    _drawCenteredText(canvas, size,
        text: 'TAP TO CONTINUE', color: const Color(0xFF7A85A8),
        fontSize: 12, yOffset: 40);
  }

  void _drawDimOverlay(Canvas canvas, Size size) {
    final double fade = engine.overlayFade;
    if (fade <= 0) return;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = Color.fromARGB(
        (0xE6 * fade).round().clamp(0, 255),
        0x06, 0x06, 0x0F,
      ),
    );
  }

  void _drawOverlaySeparator(Canvas canvas, Size size, {required double yOffset}) {
    final double cy = size.height / 2 + yOffset;
    canvas.drawLine(
      Offset(size.width * 0.22, cy), Offset(size.width * 0.78, cy),
      Paint()
        ..color       = _scoreColor.withValues(alpha: 0.20)
        ..strokeWidth = 0.5);
  }

  void _drawCenteredText(
    Canvas canvas,
    Size canvasSize, {
    required String text,
    required Color  color,
    required double fontSize,
    bool   bold          = false,
    Color  glowColor     = Colors.transparent,
    double glowRadius    = 0,
    double yOffset       = 0,
    double letterSpacing = 1.5,
  }) {
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color:         color,
          fontSize:      fontSize,
          fontWeight:    bold ? FontWeight.bold : FontWeight.normal,
          letterSpacing: letterSpacing,
          shadows:       glowRadius > 0
              ? <Shadow>[Shadow(color: glowColor, blurRadius: glowRadius)]
              : null,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    tp.paint(canvas, Offset(
      (canvasSize.width  - tp.width)  / 2,
      (canvasSize.height - tp.height) / 2 + yOffset,
    ));
  }

  @override
  bool shouldRepaint(GamePainter oldDelegate) => true;
}
