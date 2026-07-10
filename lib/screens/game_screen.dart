import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../game/game_engine.dart';
import '../game/game_painter.dart';
import '../services/high_score_service.dart';

/// The single screen of the game.
///
/// Responsibilities:
///   • own the [Ticker] that drives the 60 fps loop
///   • route tap / drag input to [GameEngine] based on current [GameState]
///   • constrain the game area to a phone-like max width on wide screens
///   • pass the constrained game size to [GameEngine]
class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen>
    with SingleTickerProviderStateMixin {
  /// Game column is capped at this width; sides stay dark on wide screens.
  static const double _maxGameWidth = 450;

  late final GameEngine       _engine;
  late final Ticker           _ticker;
  final      HighScoreService _highScoreService = HighScoreService();

  Duration  _previousTickTime = Duration.zero;
  GameState _prevGameState    = GameState.ready;

  @override
  void initState() {
    super.initState();
    _engine = GameEngine();
    _ticker = createTicker(_onTick)..start();

    // Load persisted high score without blocking the game loop.
    _highScoreService.getHighScore().then((int saved) {
      if (mounted) setState(() => _engine.highScore = saved);
    });
  }

  void _onTick(Duration totalElapsed) {
    final Duration deltaTime = _previousTickTime == Duration.zero
        ? Duration.zero
        : totalElapsed - _previousTickTime;
    _previousTickTime = totalElapsed;

    _engine.update(deltaTime);

    // On the first frame in gameOver, fire-and-forget the persistence write.
    if (_engine.gameState == GameState.gameOver &&
        _prevGameState    != GameState.gameOver) {
      _highScoreService.saveHighScore(_engine.score);
    }
    _prevGameState = _engine.gameState;

    setState(() {});
  }

  // ── Input ──────────────────────────────────────────────────────────────────

  /// Routes a tap to the correct engine action based on the current game state.
  void _handleTap() {
    switch (_engine.gameState) {
      case GameState.ready:
        // Ball is waiting — launch it.
        _engine.launch();
      case GameState.gameOver:
        // Overlay is showing — start a fresh game.
        _engine.restart();
      case GameState.levelComplete:
        // Level transition overlay — advance to next level.
        _engine.advanceToNextLevel();
      case GameState.playing:
        // While laser is armed, tap fires a bolt; otherwise no-op.
        _engine.tryFireLaser();
    }
  }

  void _onTapDown(TapDownDetails _) => _handleTap();

  void _onPanStart(DragStartDetails _) => _handleTap();

  /// Paddle follows the finger at all times (including ready/overlay states
  /// so the player can reposition before tapping to launch).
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

    final double gameWidth = screenSize.width.clamp(0.0, _maxGameWidth);
    final Size gameSize = Size(gameWidth, screenSize.height);

    _engine.setScreenSize(gameSize);

    return Scaffold(
      backgroundColor: const Color(0xFF05060F),
      body: Center(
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
