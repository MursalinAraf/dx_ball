import 'package:flutter/material.dart';

import 'game_engine.dart';

/// Renders the current game state onto the canvas.
///
/// All drawing lives here — [GameScreen] is layout/input only.
class GamePainter extends CustomPainter {
  const GamePainter({required this.engine});

  final GameEngine engine;

  @override
  void paint(Canvas canvas, Size size) {
    _drawBackground(canvas, size);
    _drawBricks(canvas);
    _drawBallTrail(canvas);
    _drawBall(canvas);
    _drawPaddle(canvas);
    _drawScore(canvas, size);
    _drawDebugInfo(canvas);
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
    final RRect roundedBrick =
        RRect.fromRectAndRadius(brickRect, const Radius.circular(4));

    // Glow layer — draw first so it appears behind the solid fill.
    canvas.drawRRect(
      roundedBrick,
      Paint()
        ..color = brick.color.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    // Solid fill at 90 % opacity.
    canvas.drawRRect(
      roundedBrick,
      Paint()..color = brick.color.withValues(alpha: 0.9),
    );

    // Top highlight — a thin white strip that gives the brick a lit look.
    final Rect highlightRect = Rect.fromLTWH(
      brick.x + 3,       // inset 3 px from left
      brick.y + 2,       // inset 2 px from top
      brick.width - 6,   // inset 3 px from right
      3,                 // 3 px tall
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(highlightRect, const Radius.circular(2)),
      Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.4),
    );
  }

  // ── Paddle ─────────────────────────────────────────────────────────────────

  void _drawPaddle(Canvas canvas) {
    final Paddle paddle = engine.paddle;

    final RRect roundedPaddle = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        paddle.leftEdge,
        paddle.topEdge,
        paddle.width,
        paddle.height,
      ),
      const Radius.circular(7),
    );

    canvas.drawRRect(roundedPaddle, Paint()..color = Colors.cyanAccent);
  }

  // ── Ball trail ─────────────────────────────────────────────────────────────

  void _drawBallTrail(Canvas canvas) {
    final List<Offset> trail = engine.ballTrail;
    if (trail.isEmpty) return;

    final int trailLength = trail.length;
    for (int i = 0; i < trailLength; i++) {
      final double progress = (i + 1) / trailLength;
      final double alpha = 0.05 + progress * 0.30;
      final double trailRadius = engine.ball.radius * (0.3 + progress * 0.7);

      canvas.drawCircle(
        trail[i],
        trailRadius,
        Paint()..color = const Color(0xFF3BD1FF).withValues(alpha: alpha),
      );
    }
  }

  // ── Ball ───────────────────────────────────────────────────────────────────

  void _drawBall(Canvas canvas) {
    final Ball ball = engine.ball;
    final Offset center = Offset(ball.x, ball.y);

    // Outer glow.
    canvas.drawCircle(
      center,
      ball.radius,
      Paint()
        ..color = const Color(0x663BD1FF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15),
    );

    // Inner glow.
    canvas.drawCircle(
      center,
      ball.radius,
      Paint()
        ..color = const Color(0x995AD1FF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );

    // Solid white core.
    canvas.drawCircle(
      center,
      ball.radius,
      Paint()..color = const Color(0xFFFFFFFF),
    );
  }

  // ── Score ──────────────────────────────────────────────────────────────────

  void _drawScore(Canvas canvas, Size canvasSize) {
    // Zero-pad score to 4 digits, e.g. "SCORE  0042".
    final String scoreText =
        'SCORE  ${engine.score.toString().padLeft(4, '0')}';

    final TextPainter scorePainter = TextPainter(
      text: TextSpan(
        text: scoreText,
        style: const TextStyle(
          color: Color(0xFF5AD1FF),
          fontSize: 16,
          fontFamily: 'monospace',
          letterSpacing: 1.5,
          shadows: [
            Shadow(
              color: Color(0xFF3BD1FF),
              blurRadius: 8,
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    // Top-right corner with a small margin.
    scorePainter.paint(
      canvas,
      Offset(canvasSize.width - scorePainter.width - 16, 48),
    );
  }

  // ── Debug overlay ──────────────────────────────────────────────────────────

  void _drawDebugInfo(Canvas canvas) {
    final TextPainter debugText = TextPainter(
      text: TextSpan(
        text: 'Frame: ${engine.frameCount}',
        style: const TextStyle(
          color: Colors.white30,
          fontSize: 14,
          letterSpacing: 1.2,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    debugText.paint(canvas, const Offset(12, 48));
  }

  @override
  bool shouldRepaint(GamePainter oldDelegate) => true;
}
