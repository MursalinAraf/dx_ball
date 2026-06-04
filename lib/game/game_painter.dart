import 'package:flutter/material.dart';

import 'game_engine.dart';

/// Renders the current game state onto the canvas.
///
/// Every drawing call lives here so [GameScreen] stays purely layout/input.
class GamePainter extends CustomPainter {
  const GamePainter({required this.engine});

  final GameEngine engine;

  @override
  void paint(Canvas canvas, Size size) {
    _drawBackground(canvas, size);
    _drawPaddle(canvas);
    _drawDebugInfo(canvas, size);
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

    final Rect paddleRect = Rect.fromLTWH(
      paddle.leftEdge,
      paddle.topEdge,
      paddle.width,
      paddle.height,
    );

    // Rounded ends give the paddle a classic arcade look.
    final RRect paddleRoundedRect = RRect.fromRectAndRadius(
      paddleRect,
      const Radius.circular(7),
    );

    canvas.drawRRect(paddleRoundedRect, Paint()..color = Colors.cyanAccent);
  }

  // ── Debug overlay ──────────────────────────────────────────────────────────

  // Shows the live frame count so we can confirm the loop is running.
  // Remove or hide this once gameplay is in.
  void _drawDebugInfo(Canvas canvas, Size canvasSize) {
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

    // Top-left corner, out of the way of gameplay.
    debugText.paint(canvas, const Offset(12, 48));
  }

  /// Always repaint — game state changes every frame.
  @override
  bool shouldRepaint(GamePainter oldDelegate) => true;
}
