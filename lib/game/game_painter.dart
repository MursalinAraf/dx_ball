import 'package:flutter/material.dart';

import 'game_engine.dart';

/// Renders the current game state onto the canvas.
///
/// Every piece of drawing lives here — GameScreen stays layout-only.
class GamePainter extends CustomPainter {
  const GamePainter({required this.engine});

  final GameEngine engine;

  @override
  void paint(Canvas canvas, Size size) {
    _drawBackground(canvas, size);
    _drawDebugInfo(canvas, size);
  }

  // Fill the screen with the game's dark background colour.
  void _drawBackground(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF05060F),
    );
  }

  // Centred debug text: shows the running frame count so we know the loop works.
  void _drawDebugInfo(Canvas canvas, Size size) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: 'Frame: ${engine.frameCount}',
        style: const TextStyle(
          color: Colors.cyanAccent,
          fontSize: 24,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.5,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    // Centre the text on the canvas.
    final offset = Offset(
      (size.width - textPainter.width) / 2,
      (size.height - textPainter.height) / 2,
    );

    textPainter.paint(canvas, offset);
  }

  /// Always repaint because the game state changes every frame.
  @override
  bool shouldRepaint(GamePainter oldDelegate) => true;
}
