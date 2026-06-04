import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../game/game_engine.dart';
import '../game/game_painter.dart';

/// The single screen of the game.
///
/// Responsibilities here are deliberately narrow:
///   • own the [Ticker] that drives the 60 fps loop
///   • forward input events (drag / mouse move) to [GameEngine]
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

  // Tracks the timestamp of the last tick so we can compute delta-time.
  Duration _previousTickTime = Duration.zero;

  @override
  void initState() {
    super.initState();

    _engine = GameEngine();

    // createTicker hooks into the widget's vsync provider (the mixin above),
    // which ties the tick rate to the display refresh rate (~60 fps).
    _ticker = createTicker(_onTick)..start();
  }

  /// Called on every vsync signal (~60 times per second).
  void _onTick(Duration totalElapsed) {
    // On the very first tick there is no "previous" time, so delta is zero.
    final Duration deltaTime = _previousTickTime == Duration.zero
        ? Duration.zero
        : totalElapsed - _previousTickTime;
    _previousTickTime = totalElapsed;

    _engine.update(deltaTime);

    // Trigger a repaint. setState is intentional here: the entire game state
    // lives outside the widget tree, so no deep rebuild actually happens.
    setState(() {});
  }

  /// Called whenever the player's finger moves across the screen (or the
  /// mouse pointer moves while the button is held on desktop/web).
  void _onDragUpdate(DragUpdateDetails dragDetails) {
    _engine.updatePaddlePosition(dragDetails.localPosition.dx);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Give the engine the current canvas size so it can position game objects.
    // MediaQuery.sizeOf is efficient — it only rebuilds when the size changes.
    final Size canvasSize = MediaQuery.sizeOf(context);
    _engine.setScreenSize(canvasSize);

    return Scaffold(
      backgroundColor: const Color(0xFF05060F),
      body: SizedBox.expand(
        // GestureDetector sits outside CustomPaint so the whole screen is
        // sensitive to touch, even over areas with no painted object.
        child: GestureDetector(
          onPanUpdate: _onDragUpdate,
          child: CustomPaint(
            painter: GamePainter(engine: _engine),
          ),
        ),
      ),
    );
  }
}
