import 'package:flutter/material.dart';

import 'game_engine.dart';

/// Renders the current game state onto the canvas.
///
/// All drawing lives here — [GameScreen] is layout/input only.
class GamePainter extends CustomPainter {
  const GamePainter({required this.engine});

  final GameEngine engine;

  // ── Shared HUD colours ─────────────────────────────────────────────────────

  static const Color _livesColor = Color(0xFFFF3B6B);
  static const Color _scoreColor = Color(0xFF5AD1FF);
  static const Color _scoreGlow  = Color(0xFF3BD1FF);

  @override
  void paint(Canvas canvas, Size size) {
    _drawBackground(canvas, size);
    _drawBricks(canvas);

    // Draw every ball with its own motion trail.
    for (int i = 0; i < engine.balls.length; i++) {
      if (i < engine.ballTrails.length) {
        _drawBallTrail(canvas, engine.ballTrails[i], engine.balls[i].radius);
      }
      _drawBall(canvas, engine.balls[i]);
    }

    _drawPowerUps(canvas);
    _drawPaddle(canvas);
    _drawHUD(canvas, size);

    if (engine.gameState == GameState.gameOver) {
      _drawGameOverOverlay(canvas, size);
    } else if (engine.gameState == GameState.levelComplete) {
      _drawLevelCompleteOverlay(canvas, size);
    }
  }

  // ── Background ─────────────────────────────────────────────────────────────

  void _drawBackground(Canvas canvas, Size canvasSize) {
    canvas.drawRect(
      Offset.zero & canvasSize,
      Paint()..color = const Color(0xFF05060F),
    );
  }

  // ── Bricks ─────────────────────────────────────────────────────────────────

  void _drawBricks(Canvas canvas) {
    for (final Brick brick in engine.bricks) {
      if (!brick.isAlive) continue;
      _drawSingleBrick(canvas, brick);
    }
  }

  void _drawSingleBrick(Canvas canvas, Brick brick) {
    final Rect  brickRect = Rect.fromLTWH(brick.x, brick.y, brick.width, brick.height);
    final RRect rounded   = RRect.fromRectAndRadius(brickRect, const Radius.circular(4));

    canvas.drawRRect(
      rounded,
      Paint()
        ..color = brick.color.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawRRect(rounded, Paint()..color = brick.color.withValues(alpha: 0.9));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(brick.x + 3, brick.y + 2, brick.width - 6, 3),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.4),
    );
  }

  // ── Paddle ─────────────────────────────────────────────────────────────────

  void _drawPaddle(Canvas canvas) {
    final Paddle paddle = engine.paddle;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(paddle.leftEdge, paddle.topEdge, paddle.width, paddle.height),
        const Radius.circular(7),
      ),
      Paint()..color = Colors.cyanAccent,
    );
  }

  // ── Ball trail ─────────────────────────────────────────────────────────────

  void _drawBallTrail(Canvas canvas, List<Offset> trail, double ballRadius) {
    if (trail.isEmpty) return;
    final int len = trail.length;
    for (int i = 0; i < len; i++) {
      final double progress = (i + 1) / len;
      canvas.drawCircle(
        trail[i],
        ballRadius * (0.3 + progress * 0.7),
        Paint()
          ..color = const Color(0xFF3BD1FF).withValues(alpha: 0.05 + progress * 0.30),
      );
    }
  }

  // ── Ball ───────────────────────────────────────────────────────────────────

  void _drawBall(Canvas canvas, Ball ball) {
    final Offset center = Offset(ball.x, ball.y);

    canvas.drawCircle(
      center, ball.radius,
      Paint()
        ..color = const Color(0x663BD1FF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15),
    );
    canvas.drawCircle(
      center, ball.radius,
      Paint()
        ..color = const Color(0x995AD1FF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawCircle(center, ball.radius, Paint()..color = Colors.white);
  }

  // ── Power-ups ──────────────────────────────────────────────────────────────

  void _drawPowerUps(Canvas canvas) {
    for (final PowerUp p in engine.activePowerUps) {
      _drawSinglePowerUp(canvas, p);
    }
  }

  void _drawSinglePowerUp(Canvas canvas, PowerUp p) {
    final (Color color, String label) = _powerUpStyle(p.type);

    final Rect  rect    = Rect.fromCenter(
      center: Offset(p.x, p.y),
      width:  PowerUp.width,
      height: PowerUp.height,
    );
    final RRect rounded = RRect.fromRectAndRadius(rect, const Radius.circular(8));

    // Glow halo.
    canvas.drawRRect(
      rounded,
      Paint()
        ..color = color.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );

    // Dark fill so the label is readable against the background.
    canvas.drawRRect(rounded, Paint()..color = const Color(0xFF0A0B1A));

    // Coloured border.
    canvas.drawRRect(
      rounded,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Centred label.
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color:      color,
          fontSize:   9,
          fontWeight: FontWeight.bold,
          fontFamily: 'monospace',
        ),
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
  };

  // ── HUD ────────────────────────────────────────────────────────────────────

  void _drawHUD(Canvas canvas, Size size) {
    _drawLives(canvas);
    _drawScore(canvas, size);
    _drawLevel(canvas, size);
  }

  void _drawLives(Canvas canvas) {
    const double dotRadius  = 6;
    const double dotSpacing = 18;
    const double startX     = 16 + dotRadius;
    const double dotY       = 50;

    for (int i = 0; i < 3; i++) {
      final Offset center = Offset(startX + i * dotSpacing, dotY);
      final bool   alive  = i < engine.lives;

      if (alive) {
        canvas.drawCircle(
          center, dotRadius,
          Paint()
            ..color = _livesColor.withValues(alpha: 0.55)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
        );
        canvas.drawCircle(center, dotRadius, Paint()..color = _livesColor);
      } else {
        canvas.drawCircle(
          center, dotRadius,
          Paint()
            ..color = _livesColor.withValues(alpha: 0.22)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
    }
  }

  void _drawLevel(Canvas canvas, Size canvasSize) {
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: 'LEVEL  ${engine.currentLevel}',
        style: const TextStyle(
          color:         _scoreColor,
          fontSize:      16,
          fontFamily:    'monospace',
          letterSpacing: 1.5,
          shadows:       [Shadow(color: _scoreGlow, blurRadius: 8)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset((canvasSize.width - tp.width) / 2, 42));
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
          shadows:       [Shadow(color: _scoreGlow, blurRadius: 8)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(canvasSize.width - tp.width - 16, 42));
  }

  // ── Overlays ───────────────────────────────────────────────────────────────

  void _drawGameOverOverlay(Canvas canvas, Size size) {
    _drawDimOverlay(canvas, size);
    _drawCenteredText(canvas, size,
        text:      'GAME OVER',
        color:     Colors.white,
        fontSize:  32,
        bold:      true,
        glowColor: _livesColor,
        glowRadius: 16,
        yOffset:   -52);
    _drawCenteredText(canvas, size,
        text:      'SCORE  ${engine.score.toString().padLeft(4, '0')}',
        color:     _scoreColor,
        fontSize:  16,
        glowColor: _scoreGlow,
        glowRadius: 8,
        yOffset:   4);
    _drawCenteredText(canvas, size,
        text:    'TAP TO RESTART',
        color:   const Color(0xFF7A85A8),
        fontSize: 13,
        yOffset:  40);
  }

  void _drawLevelCompleteOverlay(Canvas canvas, Size size) {
    _drawDimOverlay(canvas, size);
    _drawCenteredText(canvas, size,
        text:      'LEVEL ${engine.currentLevel}',
        color:     Colors.white,
        fontSize:  28,
        bold:      true,
        glowColor: const Color(0xFF3BD1FF),
        glowRadius: 16,
        yOffset:   -28);
    _drawCenteredText(canvas, size,
        text:    'TAP TO CONTINUE',
        color:   const Color(0xFF7A85A8),
        fontSize: 13,
        yOffset:  16);
  }

  void _drawDimOverlay(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xD105060F),
    );
  }

  void _drawCenteredText(
    Canvas canvas,
    Size canvasSize, {
    required String text,
    required Color  color,
    required double fontSize,
    bool   bold       = false,
    Color  glowColor  = Colors.transparent,
    double glowRadius = 0,
    double yOffset    = 0,
  }) {
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color:         color,
          fontSize:      fontSize,
          fontWeight:    bold ? FontWeight.bold : FontWeight.normal,
          letterSpacing: 1.5,
          shadows:       glowRadius > 0
              ? [Shadow(color: glowColor, blurRadius: glowRadius)]
              : null,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    tp.paint(
      canvas,
      Offset(
        (canvasSize.width - tp.width) / 2,
        (canvasSize.height - tp.height) / 2 + yOffset,
      ),
    );
  }

  @override
  bool shouldRepaint(GamePainter oldDelegate) => true;
}
