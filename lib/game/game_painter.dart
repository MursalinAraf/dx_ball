import 'package:flutter/material.dart';

import 'game_engine.dart';

/// Renders the current game state onto the canvas.
///
/// All drawing lives here — [GameScreen] is layout/input only.
class GamePainter extends CustomPainter {
  const GamePainter({required this.engine});

  final GameEngine engine;

  // ── Colours reused across methods ──────────────────────────────────────────

  static const Color _livesColor = Color(0xFFFF3B6B);
  static const Color _scoreColor = Color(0xFF5AD1FF);
  static const Color _scoreGlow  = Color(0xFF3BD1FF);

  @override
  void paint(Canvas canvas, Size size) {
    _drawBackground(canvas, size);
    _drawBricks(canvas);
    _drawBallTrail(canvas);
    _drawBall(canvas);
    _drawPaddle(canvas);
    _drawHUD(canvas, size);

    // Overlays always render on top.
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
    final Rect brickRect =
        Rect.fromLTWH(brick.x, brick.y, brick.width, brick.height);
    final RRect rounded =
        RRect.fromRectAndRadius(brickRect, const Radius.circular(4));

    // Glow behind the solid fill.
    canvas.drawRRect(
      rounded,
      Paint()
        ..color = brick.color.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    // Solid fill at 90 % opacity.
    canvas.drawRRect(
      rounded,
      Paint()..color = brick.color.withValues(alpha: 0.9),
    );

    // White highlight strip along the top edge.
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
        Rect.fromLTWH(
            paddle.leftEdge, paddle.topEdge, paddle.width, paddle.height),
        const Radius.circular(7),
      ),
      Paint()..color = Colors.cyanAccent,
    );
  }

  // ── Ball trail ─────────────────────────────────────────────────────────────

  void _drawBallTrail(Canvas canvas) {
    final List<Offset> trail = engine.ballTrail;
    if (trail.isEmpty) return;

    final int len = trail.length;
    for (int i = 0; i < len; i++) {
      final double progress = (i + 1) / len;
      canvas.drawCircle(
        trail[i],
        engine.ball.radius * (0.3 + progress * 0.7),
        Paint()
          ..color =
              const Color(0xFF3BD1FF).withValues(alpha: 0.05 + progress * 0.30),
      );
    }
  }

  // ── Ball ───────────────────────────────────────────────────────────────────

  void _drawBall(Canvas canvas) {
    final Ball ball = engine.ball;
    final Offset center = Offset(ball.x, ball.y);

    // Outer glow.
    canvas.drawCircle(
      center, ball.radius,
      Paint()
        ..color = const Color(0x663BD1FF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15),
    );
    // Inner glow.
    canvas.drawCircle(
      center, ball.radius,
      Paint()
        ..color = const Color(0x995AD1FF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    // Solid white core.
    canvas.drawCircle(center, ball.radius, Paint()..color = Colors.white);
  }

  // ── HUD ────────────────────────────────────────────────────────────────────

  void _drawHUD(Canvas canvas, Size size) {
    _drawLives(canvas);
    _drawScore(canvas, size);
    _drawLevel(canvas, size);
  }

  /// Three small neon circles — filled (alive) or dim outline (lost).
  void _drawLives(Canvas canvas) {
    const double dotRadius  = 6;
    const double dotSpacing = 18; // center-to-center
    const double startX     = 16 + dotRadius;
    const double dotY       = 50;

    for (int i = 0; i < 3; i++) {
      final Offset center = Offset(startX + i * dotSpacing, dotY);
      final bool alive = i < engine.lives;

      if (alive) {
        // Glow.
        canvas.drawCircle(
          center, dotRadius,
          Paint()
            ..color = _livesColor.withValues(alpha: 0.55)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
        );
        // Filled dot.
        canvas.drawCircle(center, dotRadius, Paint()..color = _livesColor);
      } else {
        // Dim hollow ring for a lost life.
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
    final String text = 'LEVEL  ${engine.currentLevel}';

    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: _scoreColor,
          fontSize: 16,
          fontFamily: 'monospace',
          letterSpacing: 1.5,
          shadows: [Shadow(color: _scoreGlow, blurRadius: 8)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    painter.paint(
        canvas, Offset((canvasSize.width - painter.width) / 2, 42));
  }

  void _drawScore(Canvas canvas, Size canvasSize) {
    final String text =
        'SCORE  ${engine.score.toString().padLeft(4, '0')}';

    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: _scoreColor,
          fontSize: 16,
          fontFamily: 'monospace',
          letterSpacing: 1.5,
          shadows: [Shadow(color: _scoreGlow, blurRadius: 8)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    painter.paint(canvas, Offset(canvasSize.width - painter.width - 16, 42));
  }

  // ── Overlays ───────────────────────────────────────────────────────────────

  void _drawGameOverOverlay(Canvas canvas, Size size) {
    _drawDimOverlay(canvas, size);
    _drawCenteredText(canvas, size,
        text: 'GAME OVER',
        color: Colors.white,
        fontSize: 32,
        bold: true,
        glowColor: _livesColor,
        glowRadius: 16,
        yOffset: -52);
    _drawCenteredText(canvas, size,
        text: 'SCORE  ${engine.score.toString().padLeft(4, '0')}',
        color: _scoreColor,
        fontSize: 16,
        glowColor: _scoreGlow,
        glowRadius: 8,
        yOffset: 4);
    _drawCenteredText(canvas, size,
        text: 'TAP TO RESTART',
        color: const Color(0xFF7A85A8),
        fontSize: 13,
        yOffset: 40);
  }

  void _drawLevelCompleteOverlay(Canvas canvas, Size size) {
    _drawDimOverlay(canvas, size);
    _drawCenteredText(canvas, size,
        text: 'LEVEL ${engine.currentLevel}',
        color: Colors.white,
        fontSize: 28,
        bold: true,
        glowColor: const Color(0xFF3BD1FF),
        glowRadius: 16,
        yOffset: -28);
    _drawCenteredText(canvas, size,
        text: 'TAP TO CONTINUE',
        color: const Color(0xFF7A85A8),
        fontSize: 13,
        yOffset: 16);
  }

  /// Semi-transparent dark sheet that dims gameplay behind an overlay.
  void _drawDimOverlay(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      // rgba(5, 6, 15, 0.82) → alpha ≈ 0xD1
      Paint()..color = const Color(0xD105060F),
    );
  }

  /// Draws [text] horizontally centred on the canvas, vertically centred
  /// with an additional [yOffset] (positive = lower on screen).
  void _drawCenteredText(
    Canvas canvas,
    Size canvasSize, {
    required String text,
    required Color color,
    required double fontSize,
    bool bold = false,
    Color glowColor = Colors.transparent,
    double glowRadius = 0,
    double yOffset = 0,
  }) {
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          letterSpacing: 1.5,
          shadows: glowRadius > 0
              ? [Shadow(color: glowColor, blurRadius: glowRadius)]
              : null,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    painter.paint(
      canvas,
      Offset(
        (canvasSize.width - painter.width) / 2,
        (canvasSize.height - painter.height) / 2 + yOffset,
      ),
    );
  }

  @override
  bool shouldRepaint(GamePainter oldDelegate) => true;
}
