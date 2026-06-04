import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../game/game_engine.dart';
import '../game/game_painter.dart';

/// The single screen of the game.
///
/// Responsibilities:
///   • own the [Ticker] that drives the 60 fps loop
///   • forward input (drag / tap) to [GameEngine]
///   • pass the canvas size to [GameEngine] once per build
///
/// All game state lives in [GameEngine]; all drawing lives in [GamePainter].
class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen>
    with SingleTickerProviderStateMixin {
  late final GameEngine _engine;
  late final Ticker _ticker;

  Duration _previousTickTime = Duration.zero;

  @override
  void initState() {
    super.initState();
    _engine = GameEngine();
    _ticker = createTicker(_onTick)..start();
  }

  /// Fires every vsync (~60 fps). Computes delta-time and steps the engine.
  void _onTick(Duration totalElapsed) {
    final Duration deltaTime = _previousTickTime == Duration.zero
        ? Duration.zero
        : totalElapsed - _previousTickTime;
    _previousTickTime = totalElapsed;

    _engine.update(deltaTime);
    setState(() {});
  }

  // ── Input handlers ─────────────────────────────────────────────────────────

  /// First touch down → launch the ball (no-op if already launched).
  void _onTapDown(TapDownDetails details) {
    _engine.launch();
  }

  /// Drag start also launches, so the player can swipe to begin.
  void _onPanStart(DragStartDetails details) {
    _engine.launch();
  }

  /// Finger moving → slide the paddle.
  void _onPanUpdate(DragUpdateDetails details) {
    _engine.updatePaddlePosition(details.localPosition.dx);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Size canvasSize = MediaQuery.sizeOf(context);
    _engine.setScreenSize(canvasSize);

    return Scaffold(
      backgroundColor: const Color(0xFF05060F),
      body: SizedBox.expand(
        child: GestureDetector(
          onTapDown: _onTapDown,
          onPanStart: _onPanStart,
          onPanUpdate: _onPanUpdate,
          child: CustomPaint(
            painter: GamePainter(engine: _engine),
          ),
        ),
      ),
    );
  }
}
