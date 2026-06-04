import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../game/game_engine.dart';
import '../game/game_painter.dart';

/// The single screen of the game.
///
/// Responsibilities:
///   • own the [Ticker] that drives the 60 fps loop
///   • forward input (drag / tap) to [GameEngine]
///   • constrain the game area to a phone-like width on wide screens
///   • pass the constrained game size to [GameEngine]
///
/// All game state lives in [GameEngine]; all drawing lives in [GamePainter].
class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen>
    with SingleTickerProviderStateMixin {
  // On screens wider than this (e.g. web / tablet), the game is centred and
  // the sides are left as dark empty space, so proportions stay phone-like.
  static const double _maxGameWidth = 450;

  late final GameEngine _engine;
  late final Ticker _ticker;

  Duration _previousTickTime = Duration.zero;

  @override
  void initState() {
    super.initState();
    _engine = GameEngine();
    _ticker = createTicker(_onTick)..start();
  }

  void _onTick(Duration totalElapsed) {
    final Duration deltaTime = _previousTickTime == Duration.zero
        ? Duration.zero
        : totalElapsed - _previousTickTime;
    _previousTickTime = totalElapsed;

    _engine.update(deltaTime);
    setState(() {});
  }

  void _onTapDown(TapDownDetails details) {
    _engine.launch();
  }

  void _onPanStart(DragStartDetails details) {
    _engine.launch();
  }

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
    final Size screenSize = MediaQuery.sizeOf(context);

    // Cap the game width at _maxGameWidth; on a phone it equals the screen width.
    final double gameWidth = screenSize.width.clamp(0.0, _maxGameWidth);
    final Size gameSize = Size(gameWidth, screenSize.height);

    // Engine must know the game area dimensions, not the raw browser dimensions.
    _engine.setScreenSize(gameSize);

    return Scaffold(
      // Dark background fills the full screen; side gutters on wide displays
      // are automatically this colour.
      backgroundColor: const Color(0xFF05060F),
      body: Center(
        // SizedBox pins the game column to exactly gameWidth × full height,
        // so everything — paddle, ball, bricks — lives in this column.
        child: SizedBox(
          width: gameWidth,
          height: screenSize.height,
          child: GestureDetector(
            onTapDown: _onTapDown,
            onPanStart: _onPanStart,
            onPanUpdate: _onPanUpdate,
            child: CustomPaint(
              painter: GamePainter(engine: _engine),
            ),
          ),
        ),
      ),
    );
  }
}
