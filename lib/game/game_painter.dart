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

  // Forest: wood plank — horizontal grain + brown gradient fill.
  void _drawWoodBrick(Canvas canvas, Brick brick) {
    final Rect  rect    = Rect.fromLTWH(brick.x, brick.y, brick.width, brick.height);
    final RRect rounded = RRect.fromRectAndRadius(rect, const Radius.circular(3));

    // Colour-coded glow preserves tier readability.
    canvas.drawRRect(rounded,
      Paint()
        ..color      = brick.color.withValues(alpha: 0.28)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));

    // Wood gradient fill.
    canvas.drawRRect(rounded,
      Paint()..shader = const LinearGradient(
        begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: <Color>[Color(0xFF8B521E), Color(0xFF5E3210)],
      ).createShader(rect));

    // Horizontal grain lines.
    final Paint grain = Paint()
      ..color       = const Color(0xFF3A1D08).withValues(alpha: 0.40)
      ..strokeWidth = 0.8;
    for (int g = 1; g <= 3; g++) {
      final double y = brick.y + brick.height * g / 4;
      canvas.drawLine(Offset(brick.x + 3, y), Offset(brick.x + brick.width - 3, y), grain);
    }

    // Top sheen.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(brick.x + 2, brick.y + 1, brick.width - 4, 2),
        const Radius.circular(1),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.28));
  }

  // Cave: rock chunk — gray gradient + rough inner shadow + crack.
  void _drawRockBrick(Canvas canvas, Brick brick) {
    final Rect  rect    = Rect.fromLTWH(brick.x, brick.y, brick.width, brick.height);
    final RRect rounded = RRect.fromRectAndRadius(rect, const Radius.circular(4));

    canvas.drawRRect(rounded,
      Paint()
        ..color      = brick.color.withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));

    canvas.drawRRect(rounded,
      Paint()..shader = const LinearGradient(
        begin: Alignment.topLeft, end: Alignment.bottomRight,
        colors: <Color>[Color(0xFF626058), Color(0xFF3C3A36)],
      ).createShader(rect));

    // Inner shadow to suggest rough surface.
    canvas.drawRect(
      Rect.fromLTWH(brick.x + 4, brick.y + 3, brick.width - 8, brick.height - 6),
      Paint()..color = const Color(0xFF2A2825).withValues(alpha: 0.35));

    // Deterministic crack on ~1/3 of bricks.
    final int seed = brick.x.toInt() * 7 + brick.y.toInt() * 13;
    if (seed % 3 == 0) {
      final double cx = brick.x + brick.width  * (0.25 + (seed % 5) * 0.10);
      final double cy = brick.y + brick.height * (0.20 + (seed % 4) * 0.15);
      final Path   cr = Path()
        ..moveTo(cx, cy)
        ..relativeLineTo( brick.width * 0.18, brick.height * 0.25)
        ..relativeLineTo(-brick.width * 0.10, brick.height * 0.20);
      canvas.drawPath(cr,
        Paint()
          ..color       = const Color(0xFF1A1714).withValues(alpha: 0.75)
          ..strokeWidth = 0.9
          ..style       = PaintingStyle.stroke);
    }

    // Top edge highlight.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(brick.x + 2, brick.y + 1, brick.width - 4, 2),
        const Radius.circular(1),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.16));
  }

  // Stone wall: carved block — bevel effect (light top-left, dark bottom-right).
  void _drawStoneBrick(Canvas canvas, Brick brick) {
    final Rect  rect    = Rect.fromLTWH(brick.x, brick.y, brick.width, brick.height);
    final RRect rounded = RRect.fromRectAndRadius(rect, const Radius.circular(3));

    canvas.drawRRect(rounded,
      Paint()
        ..color      = brick.color.withValues(alpha: 0.30)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));

    // Stone fill.
    canvas.drawRRect(rounded, Paint()..color = const Color(0xFF6E6A64));

    // Top highlight (bevel light edge).
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(brick.x + 1, brick.y + 1, brick.width - 2, 2.5),
        const Radius.circular(1),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.38));
    // Left highlight.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(brick.x + 1, brick.y + 1, 2.5, brick.height - 2),
        const Radius.circular(1),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.22));

    // Bottom shadow (bevel dark edge).
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(brick.x + 1, brick.y + brick.height - 3.5, brick.width - 2, 2.5),
        const Radius.circular(1),
      ),
      Paint()..color = const Color(0xFF000000).withValues(alpha: 0.32));
    // Right shadow.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(brick.x + brick.width - 3.5, brick.y + 1, 2.5, brick.height - 2),
        const Radius.circular(1),
      ),
      Paint()..color = const Color(0xFF000000).withValues(alpha: 0.22));
  }

  // ── Paddle ─────────────────────────────────────────────────────────────────

  void _drawPaddle(Canvas canvas) {
    final Paddle paddle = engine.paddle;
    final Rect   rect   = Rect.fromLTWH(paddle.leftEdge, paddle.topEdge, paddle.width, paddle.height);
    final RRect  rr     = RRect.fromRectAndRadius(rect, const Radius.circular(7));

    // Ambient glow.
    canvas.drawRRect(rr,
      Paint()
        ..color      = const Color(0xFF00FFFF).withValues(alpha: 0.18)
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

    // Gradient fill.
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

  void _drawSinglePowerUp(Canvas canvas, PowerUp p) {
    final (Color color, String label) = _powerUpStyle(p.type);

    final Rect  rect    = Rect.fromCenter(center: Offset(p.x, p.y), width: PowerUp.width, height: PowerUp.height);
    final RRect rounded = RRect.fromRectAndRadius(rect, const Radius.circular(8));

    canvas.drawRRect(rounded,
      Paint()
        ..color      = color.withValues(alpha: 0.30)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
    canvas.drawRRect(rounded, Paint()..color = const Color(0xFF0A0B1A));
    canvas.drawRRect(rounded,
      Paint()
        ..color       = color.withValues(alpha: 0.85)
        ..style       = PaintingStyle.stroke
        ..strokeWidth = 1.5);

    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.bold, fontFamily: 'monospace'),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(p.x - tp.width / 2, p.y - tp.height / 2));
  }

  (Color, String) _powerUpStyle(PowerUpType type) => switch (type) {
    PowerUpType.growPaddle   => (const Color(0xFF3BFF8E), '+'),
    PowerUpType.shrinkPaddle => (const Color(0xFFFF3B6B), '−'),
    PowerUpType.multiBall    => (const Color(0xFF7B6BFF), 'x3'),
    PowerUpType.slowBall     => (const Color(0xFF3BD1FF), '<<'),
    PowerUpType.growBall     => (const Color(0xFF3BFF8E), 'O'),
    PowerUpType.shrinkBall   => (const Color(0xFFFF8E3B), 'o'),
    PowerUpType.extraLife    => (const Color(0xFFFF3B6B), '+1'),
    PowerUpType.laser        => (const Color(0xFF3BD1FF), 'LZR'),
    PowerUpType.fireball     => (const Color(0xFFFF8E3B), 'FRB'),
    PowerUpType.bombBall     => (const Color(0xFFFFD23B), 'BOM'),
    PowerUpType.danger       => (const Color(0xFFFF3B6B), '!'),
  };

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
