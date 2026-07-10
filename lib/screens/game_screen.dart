import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../game/background_painter.dart';
import '../game/game_engine.dart';
import '../game/game_painter.dart';
import '../services/high_score_service.dart';

/// The single screen of the game.
///
/// Responsibilities:
///   • owns the [Ticker] that drives the 60 fps game loop
///   • owns a separate [AnimationController] that drives background animations
///     (decoupled from game fps so backgrounds animate even on overlays)
///   • routes tap / drag input to [GameEngine] based on current [GameState]
///   • constrains the game area to a phone-like max width on wide screens
///   • composes [BackgroundPainter] + [GamePainter] in a Stack so the
///     background has a well-defined size via Positioned.fill
class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen>
    with TickerProviderStateMixin {
  /// Game column is capped at this width; sides stay dark on wide screens.
  static const double _maxGameWidth = 450;

  late final GameEngine          _engine;
  late final Ticker              _ticker;
  late final AnimationController _bgController;
  final      HighScoreService    _highScoreService = HighScoreService();

  Duration  _previousTickTime = Duration.zero;
  GameState _prevGameState    = GameState.ready;

  @override
  void initState() {
    super.initState();
    _engine = GameEngine();
    _ticker = createTicker(_onTick)..start();

    // Background animation: full cycle in 10 s, repeating.
    _bgController = AnimationController(
      vsync:    this,
      duration: const Duration(seconds: 10),
    )..repeat();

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

  void _handleTap() {
    switch (_engine.gameState) {
      case GameState.ready:         _engine.launch();
      case GameState.gameOver:      _engine.restart();
      case GameState.levelComplete: _engine.advanceToNextLevel();
      case GameState.playing:       _engine.tryFireLaser();
    }
  }

  void _onTapDown(TapDownDetails _)    => _handleTap();
  void _onPanStart(DragStartDetails _) => _handleTap();

  void _onPanUpdate(DragUpdateDetails details) {
    _engine.updatePaddlePosition(details.localPosition.dx);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _bgController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Size   screenSize = MediaQuery.sizeOf(context);
    final double gameWidth  = screenSize.width.clamp(0.0, _maxGameWidth);
    final Size   gameSize   = Size(gameWidth, screenSize.height);

    _engine.setScreenSize(gameSize);

    return Scaffold(
      backgroundColor: const Color(0xFF05060F),
      body: Center(
        child: SizedBox(
          width:  gameWidth,
          height: screenSize.height,
          child: Stack(
            children: <Widget>[
              // ── Background layer — MUST be first (renders behind gameplay) ──
              Positioned.fill(
                child: CustomPaint(
                  painter: BackgroundPainter(
                    theme:     levelTheme(_engine.currentLevel),
                    animValue: _bgController.value,
                  ),
                ),
              ),

              // ── Gameplay layer — input + all game elements ──────────────────
              Positioned.fill(
                child: ClipRect(
                  child: Transform.translate(
                    offset: _engine.shakeOffset,
                    child: GestureDetector(
                      onTapDown:   _onTapDown,
                      onPanStart:  _onPanStart,
                      onPanUpdate: _onPanUpdate,
                      child: CustomPaint(
                        painter: GamePainter(engine: _engine),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
