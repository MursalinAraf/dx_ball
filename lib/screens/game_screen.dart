import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../game/game_engine.dart';
import '../game/game_painter.dart';

/// The single screen of the game.
///
/// Owns the Ticker that drives the 60 fps update/repaint cycle.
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

  // Track the timestamp of the previous tick so we can compute delta-time.
  Duration _previousTime = Duration.zero;

  @override
  void initState() {
    super.initState();

    _engine = GameEngine();

    // The Ticker fires on every vsync (≈ 60 fps on most devices).
    _ticker = createTicker(_onTick)..start();
  }

  /// Called every frame by the Ticker.
  void _onTick(Duration elapsed) {
    // Compute how much time has passed since the last frame.
    final dt = _previousTime == Duration.zero
        ? Duration.zero
        : elapsed - _previousTime;
    _previousTime = elapsed;

    // Tell the engine to advance by dt.
    _engine.update(dt);

    // Rebuild the widget so CustomPaint gets a fresh paint call.
    // We use setState here because it is the simplest correct way to
    // trigger a repaint at this stage — no game-object state is stored
    // in the widget tree, so the rebuild cost is negligible.
    setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF05060F),
      body: SizedBox.expand(
        // CustomPaint covers the entire screen.
        child: CustomPaint(
          painter: GamePainter(engine: _engine),
        ),
      ),
    );
  }
}
