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
    _drawBallTrail(canvas);
    _drawBall(canvas);
    _drawPaddle(canvas);
    _drawDebugInfo(canvas);
  }

  // ── Background ─────────────────────────────────────────────────────────────

  void _drawBackground(Canvas canvas, Size canvasSize) {
    canvas.drawRect(
      Offset.zero & canvasSize,
      Paint()..color = const Color(0xFF05060F),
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
      // i = 0 is the oldest position, i = trailLength-1 is the most recent.
      // progress goes from ~0 (oldest) to ~1 (newest).
      final double progress = (i + 1) / trailLength;

      // Alpha fades from 0.05 (oldest) to 0.35 (newest).
      final double alpha = 0.05 + progress * 0.30;

      // Radius shrinks for older positions: 30 % → 100 % of ball radius.
      final double trailRadius = engine.ball.radius * (0.3 + progress * 0.7);

      canvas.drawCircle(
        trail[i],
        trailRadius,
        Paint()
          ..color = const Color(0xFF3BD1FF).withValues(alpha: alpha),
      );
    }
  }

  // ── Ball ───────────────────────────────────────────────────────────────────

  void _drawBall(Canvas canvas) {
    final Ball ball = engine.ball;
    final Offset center = Offset(ball.x, ball.y);

    // Outer glow — wide, soft.
    canvas.drawCircle(
      center,
      ball.radius,
      Paint()
        ..color = const Color(0x663BD1FF) // #3BD1FF at ~40 % opacity
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15),
    );

    // Inner glow — tighter halo.
    canvas.drawCircle(
      center,
      ball.radius,
      Paint()
        ..color = const Color(0x995AD1FF) // slightly lighter, ~60 % opacity
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );

    // Solid white core on top.
    canvas.drawCircle(
      center,
      ball.radius,
      Paint()..color = const Color(0xFFFFFFFF),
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
