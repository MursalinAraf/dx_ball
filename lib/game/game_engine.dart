import 'dart:math';
import 'dart:ui';

// ─── GameState ────────────────────────────────────────────────────────────────

/// All possible phases of a game session.
enum GameState {
  /// Ball is parked above the paddle, waiting for the player's first tap.
  ready,

  /// Ball is in motion; physics run every frame.
  playing,

  /// Player lost all lives.
  gameOver,

  /// All bricks destroyed — player wins.
  won,
}

// ─── Paddle ───────────────────────────────────────────────────────────────────

/// A rectangular bar the player slides left and right to deflect the ball.
class Paddle {
  Paddle({required this.width, required this.height});

  double leftEdge = 0;
  double topEdge = 0;

  final double width;
  final double height;

  double get centerX => leftEdge + width / 2;
}

// ─── Ball ─────────────────────────────────────────────────────────────────────

/// The ball that bounces around the play field.
class Ball {
  Ball({required this.radius});

  /// Center position on the canvas (pixels).
  double x = 0;
  double y = 0;

  final double radius;

  /// Velocity in pixels per second. Negative dy = moving upward.
  double dx = 0;
  double dy = 0;
}

// ─── Brick ────────────────────────────────────────────────────────────────────

/// One destructible block in the grid.
class Brick {
  Brick({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.color,
  });

  final double x;
  final double y;
  final double width;
  final double height;

  /// The fill/glow colour for this brick (varies by row).
  final Color color;

  /// False once the ball has hit this brick.
  bool isAlive = true;
}

// ─── GameEngine ───────────────────────────────────────────────────────────────

/// Holds all game state and advances it one frame at a time.
///
/// Widget-unaware — only raw numbers, [Size], and [Color].
/// [GameScreen] feeds it time and input; [GamePainter] reads its state.
class GameEngine {
  // ── Constants ──────────────────────────────────────────────────────────────

  static const double _paddleWidth = 100;
  static const double _paddleHeight = 14;
  static const double _paddleBottomMargin = 60;

  static const double _ballRadius = 7;
  static const double _initialBallDx = 180.0;
  static const double _initialBallDy = -320.0;

  static const int _maxTrailLength = 6;
  static const int _startingLives = 3;

  // Brick grid layout.
  static const int _brickColumns = 7;
  static const int _brickRows = 5;
  static const double _brickHeight = 14;
  static const double _brickGap = 5;
  static const double _brickGridTopMargin = 80;

  // Row colours, top → bottom.
  static const List<Color> _rowColors = [
    Color(0xFFFF3B6B), // row 0 — red-pink
    Color(0xFFFF8E3B), // row 1 — orange
    Color(0xFFFFD23B), // row 2 — yellow
    Color(0xFF3BFF8E), // row 3 — green
    Color(0xFF3BD1FF), // row 4 — cyan
  ];

  // ── Public state (read by GamePainter) ─────────────────────────────────────

  final Paddle paddle = Paddle(width: _paddleWidth, height: _paddleHeight);
  final Ball ball = Ball(radius: _ballRadius);

  /// Ball positions from previous frames, oldest first (motion trail).
  final List<Offset> ballTrail = [];

  /// All bricks; dead bricks remain so the list index stays stable.
  final List<Brick> bricks = [];

  /// Current phase of the game session.
  GameState gameState = GameState.ready;

  /// Remaining lives. Decrements when ball falls below screen.
  int lives = _startingLives;

  /// Accumulated score — +10 per brick broken.
  int score = 0;

  int frameCount = 0;

  // ── Private ────────────────────────────────────────────────────────────────

  Size _screenSize = Size.zero;
  bool _isInitialized = false;

  // ── Screen size ────────────────────────────────────────────────────────────

  /// Called every build from [GameScreen].
  /// Positions are initialised once; the brick grid rebuilds on any resize.
  void setScreenSize(Size screenSize) {
    if (screenSize == _screenSize) return;
    _screenSize = screenSize;

    if (!_isInitialized && screenSize != Size.zero) {
      _isInitialized = true;
      _placeObjectsAtStartPositions();
    }

    if (screenSize != Size.zero) {
      buildBrickGrid();
    }
  }

  void _placeObjectsAtStartPositions() {
    paddle.leftEdge = (_screenSize.width - paddle.width) / 2;
    paddle.topEdge =
        _screenSize.height - paddle.height - _paddleBottomMargin;

    _parkBallAbovePaddle();
    ball.dx = _initialBallDx;
    ball.dy = _initialBallDy;
  }

  /// Snaps ball to just above the paddle center, ready for relaunch.
  void _parkBallAbovePaddle() {
    ball.x = paddle.centerX;
    ball.y = paddle.topEdge - ball.radius - 4;
  }

  // ── Brick grid ─────────────────────────────────────────────────────────────

  /// Builds (or rebuilds) the grid centred in the game area.
  void buildBrickGrid() {
    bricks.clear();

    final double gameWidth = _screenSize.width;
    final double brickWidth =
        (gameWidth * 0.92 - (_brickColumns - 1) * _brickGap) / _brickColumns;
    final double totalGridWidth =
        _brickColumns * brickWidth + (_brickColumns - 1) * _brickGap;
    final double gridLeftEdge = (gameWidth - totalGridWidth) / 2;

    for (int row = 0; row < _brickRows; row++) {
      for (int col = 0; col < _brickColumns; col++) {
        bricks.add(Brick(
          x: gridLeftEdge + col * (brickWidth + _brickGap),
          y: _brickGridTopMargin + row * (_brickHeight + _brickGap),
          width: brickWidth,
          height: _brickHeight,
          color: _rowColors[row],
        ));
      }
    }
  }

  // ── Input ──────────────────────────────────────────────────────────────────

  /// Slides the paddle horizontally; clamped so it never leaves the screen.
  void updatePaddlePosition(double fingerX) {
    final double desiredLeftEdge = fingerX - paddle.width / 2;
    final double maxLeftEdge = _screenSize.width - paddle.width;
    paddle.leftEdge = desiredLeftEdge.clamp(0.0, maxLeftEdge);
  }

  /// Transitions from [GameState.ready] to [GameState.playing].
  void launch() {
    if (gameState == GameState.ready) {
      gameState = GameState.playing;
    }
  }

  /// Resets everything to a brand-new game in [GameState.ready].
  void restart() {
    lives = _startingLives;
    score = 0;
    gameState = GameState.ready;
    ballTrail.clear();
    buildBrickGrid();
    _placeObjectsAtStartPositions();
  }

  // ── Game loop ──────────────────────────────────────────────────────────────

  /// Advances all game state by [deltaTime].
  /// Called once per vsync tick from [GameScreen].
  void update(Duration deltaTime) {
    frameCount++;

    if (gameState == GameState.ready) {
      // Keep the ball glued to the paddle until the player taps.
      _parkBallAbovePaddle();
      return;
    }

    // gameOver and won states freeze the simulation.
    if (gameState != GameState.playing) return;

    final double dtSeconds = deltaTime.inMicroseconds / 1e6;

    _moveBall(dtSeconds);
    _bounceOffWalls();
    _handlePaddleCollision();
    _handleBrickCollisions();
    _checkWinCondition();    // must run after brick collisions
    _handleBallOutOfBounds(); // guards itself against non-playing states
    _updateTrail();
  }

  // ── Physics ────────────────────────────────────────────────────────────────

  void _moveBall(double dtSeconds) {
    ball.x += ball.dx * dtSeconds;
    ball.y += ball.dy * dtSeconds;
  }

  void _bounceOffWalls() {
    if (ball.x - ball.radius <= 0) {
      ball.x = ball.radius;
      ball.dx = ball.dx.abs();
    }
    if (ball.x + ball.radius >= _screenSize.width) {
      ball.x = _screenSize.width - ball.radius;
      ball.dx = -ball.dx.abs();
    }
    if (ball.y - ball.radius <= 0) {
      ball.y = ball.radius;
      ball.dy = ball.dy.abs();
    }
  }

  void _handlePaddleCollision() {
    if (ball.dy <= 0) return;

    final bool hitsTop = ball.y + ball.radius >= paddle.topEdge;
    final bool withinWidth =
        ball.x >= paddle.leftEdge && ball.x <= paddle.leftEdge + paddle.width;
    final bool notPassed =
        ball.y - ball.radius <= paddle.topEdge + paddle.height;

    if (hitsTop && withinWidth && notPassed) {
      ball.y = paddle.topEdge - ball.radius;

      final double hitOffset =
          ((ball.x - paddle.leftEdge) / paddle.width) * 2 - 1;
      final double currentSpeed =
          sqrt(ball.dx * ball.dx + ball.dy * ball.dy);

      ball.dx = currentSpeed * hitOffset * 0.75;
      ball.dy = -sqrt(max(0, currentSpeed * currentSpeed - ball.dx * ball.dx));
    }
  }

  /// AABB collision — one brick hit per frame to prevent tunnelling.
  void _handleBrickCollisions() {
    final double r = ball.radius;

    for (final Brick brick in bricks) {
      if (!brick.isAlive) continue;

      final bool withinX =
          ball.x >= brick.x - r && ball.x <= brick.x + brick.width + r;
      final bool withinY =
          ball.y >= brick.y - r && ball.y <= brick.y + brick.height + r;

      if (!withinX || !withinY) continue;

      final double overlapLeft   = (ball.x - (brick.x - r)).abs();
      final double overlapRight  = ((brick.x + brick.width + r) - ball.x).abs();
      final double overlapTop    = (ball.y - (brick.y - r)).abs();
      final double overlapBottom = ((brick.y + brick.height + r) - ball.y).abs();

      if (min(overlapTop, overlapBottom) < min(overlapLeft, overlapRight)) {
        ball.dy = -ball.dy;
      } else {
        ball.dx = -ball.dx;
      }

      brick.isAlive = false;
      score += 10;
      break;
    }
  }

  /// Sets state to [GameState.won] when every brick has been destroyed.
  void _checkWinCondition() {
    if (bricks.isNotEmpty && bricks.every((b) => !b.isAlive)) {
      gameState = GameState.won;
      ballTrail.clear();
    }
  }

  /// Handles the ball falling below the screen.
  /// Decrements lives; triggers game-over if none remain.
  void _handleBallOutOfBounds() {
    // Guard: win condition may have already changed the state this frame.
    if (gameState != GameState.playing) return;

    if (ball.y - ball.radius <= _screenSize.height) return;

    lives--;
    ballTrail.clear();

    if (lives > 0) {
      // Reset ball above paddle — player taps to relaunch.
      _parkBallAbovePaddle();
      ball.dx = _initialBallDx;
      ball.dy = _initialBallDy;
      gameState = GameState.ready;
    } else {
      gameState = GameState.gameOver;
    }
  }

  void _updateTrail() {
    ballTrail.add(Offset(ball.x, ball.y));
    if (ballTrail.length > _maxTrailLength) {
      ballTrail.removeAt(0);
    }
  }
}
