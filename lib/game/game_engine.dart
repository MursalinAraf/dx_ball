import 'dart:math';
import 'dart:ui';

// ─── GameState ────────────────────────────────────────────────────────────────

/// All possible phases of a game session.
enum GameState {
  /// Ball parked above paddle, waiting for the player's tap.
  ready,

  /// Ball in motion; physics run every frame.
  playing,

  /// Player lost all lives — game over screen shown.
  gameOver,

  /// All bricks cleared — level-transition overlay shown.
  levelComplete,
}

// ─── Paddle ───────────────────────────────────────────────────────────────────

class Paddle {
  Paddle({required this.width, required this.height});

  double leftEdge = 0;
  double topEdge = 0;

  final double width;
  final double height;

  double get centerX => leftEdge + width / 2;
}

// ─── Ball ─────────────────────────────────────────────────────────────────────

class Ball {
  Ball({required this.radius});

  double x = 0;
  double y = 0;

  final double radius;

  /// Velocity in pixels per second. Negative dy = moving upward.
  double dx = 0;
  double dy = 0;
}

// ─── Brick ────────────────────────────────────────────────────────────────────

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
  final Color color;

  bool isAlive = true;
}

// ─── GameEngine ───────────────────────────────────────────────────────────────

/// Holds all game state and advances it one frame at a time.
///
/// Widget-unaware — only raw numbers, [Size], and [Color].
/// [GameScreen] feeds it time and input; [GamePainter] reads its state.
class GameEngine {
  // ── Constants ──────────────────────────────────────────────────────────────

  static const double _paddleWidth  = 100;
  static const double _paddleHeight = 14;
  static const double _paddleBottomMargin = 60;

  static const double _ballRadius   = 7;
  static const double _initialBallDx = 180.0;
  static const double _initialBallDy = -320.0;

  static const int    _maxTrailLength = 6;
  static const int    _startingLives  = 3;

  // Speed scales up each level by this fraction, capped at _maxSpeedMultiplier.
  static const double _speedIncreasePerLevel = 0.08;
  static const double _maxSpeedMultiplier    = 2.0;

  // Number of distinct level patterns before cycling.
  static const int _totalPatterns = 5;

  // Brick grid geometry (shared by all layouts).
  static const int    _brickColumns        = 7;
  static const double _brickHeight         = 14;
  static const double _brickGap            = 5;
  static const double _brickGridTopMargin  = 80;

  // Row colours, top → bottom (indexed by row number).
  static const List<Color> _rowColors = [
    Color(0xFFFF3B6B), // row 0 — red-pink
    Color(0xFFFF8E3B), // row 1 — orange
    Color(0xFFFFD23B), // row 2 — yellow
    Color(0xFF3BFF8E), // row 3 — green
    Color(0xFF3BD1FF), // row 4 — cyan
  ];

  // ── Public state (read by GamePainter / GameScreen) ────────────────────────

  final Paddle       paddle    = Paddle(width: _paddleWidth, height: _paddleHeight);
  final Ball         ball      = Ball(radius: _ballRadius);
  final List<Offset> ballTrail = [];
  final List<Brick>  bricks    = [];

  GameState gameState   = GameState.ready;
  int       lives       = _startingLives;
  int       score       = 0;
  int       currentLevel = 1; // never resets between levels; only on restart
  int       frameCount  = 0;

  // ── Private ────────────────────────────────────────────────────────────────

  Size _screenSize    = Size.zero;
  bool _isInitialized = false;

  // ── Screen size ────────────────────────────────────────────────────────────

  /// Called every build by [GameScreen]. Initialises once; rebuilds grid on resize.
  void setScreenSize(Size screenSize) {
    if (screenSize == _screenSize) return;
    _screenSize = screenSize;

    if (!_isInitialized && screenSize != Size.zero) {
      _isInitialized = true;
      _placeObjectsAtStartPositions();
    }

    if (screenSize != Size.zero) {
      buildLevel(currentLevel);
    }
  }

  void _placeObjectsAtStartPositions() {
    paddle.leftEdge = (_screenSize.width - paddle.width) / 2;
    paddle.topEdge  = _screenSize.height - paddle.height - _paddleBottomMargin;
    _parkBallAbovePaddle();
    _applyLevelSpeed();
  }

  void _parkBallAbovePaddle() {
    ball.x = paddle.centerX;
    ball.y = paddle.topEdge - ball.radius - 4;
  }

  // ── Speed scaling ──────────────────────────────────────────────────────────

  /// Returns the speed multiplier for [level].
  /// Grows by 8 % per level, capped at 2× to stay playable.
  double _speedMultiplier(int level) =>
      (1.0 + (level - 1) * _speedIncreasePerLevel)
          .clamp(1.0, _maxSpeedMultiplier);

  /// Sets ball velocity scaled to the current level's difficulty.
  void _applyLevelSpeed() {
    final double mult = _speedMultiplier(currentLevel);
    ball.dx = _initialBallDx * mult;
    ball.dy = _initialBallDy * mult;
  }

  // ── Level system ───────────────────────────────────────────────────────────

  /// Builds the brick layout for [level].
  ///
  /// For levels beyond [_totalPatterns] the patterns cycle
  /// (pattern = ((level-1) % totalPatterns) + 1) while speed keeps rising.
  void buildLevel(int level) {
    bricks.clear();

    // Compute brick geometry from the current game-area width.
    final double gameWidth  = _screenSize.width;
    final double brickWidth =
        (gameWidth * 0.92 - (_brickColumns - 1) * _brickGap) / _brickColumns;
    final double totalGridWidth =
        _brickColumns * brickWidth + (_brickColumns - 1) * _brickGap;
    final double gridLeft = (gameWidth - totalGridWidth) / 2;

    final int pattern = ((level - 1) % _totalPatterns) + 1;

    switch (pattern) {
      case 1: _buildFullGrid(brickWidth, gridLeft);
      case 2: _buildPyramid(brickWidth, gridLeft);
      case 3: _buildCheckerboard(brickWidth, gridLeft);
      case 4: _buildDualBlocks(brickWidth, gridLeft);
      case 5: _buildHollowRect(brickWidth, gridLeft);
      default: _buildFullGrid(brickWidth, gridLeft);
    }
  }

  /// Converts a 2-D bool grid into positioned [Brick] objects.
  /// Row colour is assigned by row index so the rainbow always reads
  /// top-to-bottom regardless of pattern.
  void _buildFromGrid(
    List<List<bool>> grid,
    double brickWidth,
    double gridLeft,
  ) {
    for (int row = 0; row < grid.length; row++) {
      final List<bool> cols = grid[row];
      for (int col = 0; col < cols.length; col++) {
        if (!cols[col]) continue;
        bricks.add(Brick(
          x:      gridLeft + col * (brickWidth + _brickGap),
          y:      _brickGridTopMargin + row * (_brickHeight + _brickGap),
          width:  brickWidth,
          height: _brickHeight,
          color:  _rowColors[row % _rowColors.length],
        ));
      }
    }
  }

  // ── Level 1 — classic full 7 × 5 grid ─────────────────────────────────────
  void _buildFullGrid(double w, double l) => _buildFromGrid([
    [true,  true,  true,  true,  true,  true,  true],
    [true,  true,  true,  true,  true,  true,  true],
    [true,  true,  true,  true,  true,  true,  true],
    [true,  true,  true,  true,  true,  true,  true],
    [true,  true,  true,  true,  true,  true,  true],
  ], w, l);

  // ── Level 2 — pyramid: single peak at top, wide base at bottom ─────────────
  void _buildPyramid(double w, double l) => _buildFromGrid([
    [false, false, false, true,  false, false, false], // 1 brick — peak
    [false, false, true,  true,  true,  false, false], // 3 bricks
    [false, true,  true,  true,  true,  true,  false], // 5 bricks
    [true,  true,  true,  true,  true,  true,  true],  // 7 bricks
    [true,  true,  true,  true,  true,  true,  true],  // 7 bricks — base
  ], w, l);

  // ── Level 3 — checkerboard: alternating bricks and gaps ───────────────────
  void _buildCheckerboard(double w, double l) => _buildFromGrid([
    [true,  false, true,  false, true,  false, true],
    [false, true,  false, true,  false, true,  false],
    [true,  false, true,  false, true,  false, true],
    [false, true,  false, true,  false, true,  false],
    [true,  false, true,  false, true,  false, true],
  ], w, l);

  // ── Level 4 — dual blocks: left and right clusters, gap in centre ──────────
  void _buildDualBlocks(double w, double l) => _buildFromGrid([
    [true,  true,  true,  false, true,  true,  true],
    [true,  true,  true,  false, true,  true,  true],
    [true,  true,  true,  false, true,  true,  true],
    [true,  true,  true,  false, true,  true,  true],
    [true,  true,  true,  false, true,  true,  true],
  ], w, l);

  // ── Level 5 — hollow rectangle: filled border, empty interior ─────────────
  void _buildHollowRect(double w, double l) => _buildFromGrid([
    [true,  true,  true,  true,  true,  true,  true],  // top edge
    [true,  false, false, false, false, false, true],   // sides
    [true,  false, false, false, false, false, true],   // sides
    [true,  false, false, false, false, false, true],   // sides
    [true,  true,  true,  true,  true,  true,  true],  // bottom edge
  ], w, l);

  // ── Input ──────────────────────────────────────────────────────────────────

  void updatePaddlePosition(double fingerX) {
    final double desiredLeft = fingerX - paddle.width / 2;
    final double maxLeft     = _screenSize.width - paddle.width;
    paddle.leftEdge = desiredLeft.clamp(0.0, maxLeft);
  }

  /// Transitions from [GameState.ready] → [GameState.playing].
  void launch() {
    if (gameState == GameState.ready) {
      gameState = GameState.playing;
    }
  }

  /// Loads the next level layout and returns to [GameState.ready].
  /// Called when the player taps the level-complete overlay.
  void advanceToNextLevel() {
    buildLevel(currentLevel);
    _placeObjectsAtStartPositions();
    ballTrail.clear();
    gameState = GameState.ready;
  }

  /// Full reset — returns to level 1, zeroes score and lives.
  void restart() {
    currentLevel = 1;
    lives        = _startingLives;
    score        = 0;
    gameState    = GameState.ready;
    ballTrail.clear();
    buildLevel(currentLevel);
    _placeObjectsAtStartPositions();
  }

  // ── Game loop ──────────────────────────────────────────────────────────────

  void update(Duration deltaTime) {
    frameCount++;

    if (gameState == GameState.ready) {
      _parkBallAbovePaddle();
      return;
    }

    if (gameState != GameState.playing) return;

    final double dtSeconds = deltaTime.inMicroseconds / 1e6;

    _moveBall(dtSeconds);
    _bounceOffWalls();
    _handlePaddleCollision();
    _handleBrickCollisions();
    _checkLevelComplete();    // must run after brick collisions
    _handleBallOutOfBounds(); // guards itself against state changes above
    _updateTrail();
  }

  // ── Physics ────────────────────────────────────────────────────────────────

  void _moveBall(double dt) {
    ball.x += ball.dx * dt;
    ball.y += ball.dy * dt;
  }

  void _bounceOffWalls() {
    if (ball.x - ball.radius <= 0) {
      ball.x  = ball.radius;
      ball.dx = ball.dx.abs();
    }
    if (ball.x + ball.radius >= _screenSize.width) {
      ball.x  = _screenSize.width - ball.radius;
      ball.dx = -ball.dx.abs();
    }
    if (ball.y - ball.radius <= 0) {
      ball.y  = ball.radius;
      ball.dy = ball.dy.abs();
    }
  }

  void _handlePaddleCollision() {
    if (ball.dy <= 0) return;

    final bool hitsTop     = ball.y + ball.radius >= paddle.topEdge;
    final bool withinWidth = ball.x >= paddle.leftEdge &&
                             ball.x <= paddle.leftEdge + paddle.width;
    final bool notPassed   = ball.y - ball.radius <=
                             paddle.topEdge + paddle.height;

    if (hitsTop && withinWidth && notPassed) {
      ball.y = paddle.topEdge - ball.radius;

      final double hitOffset =
          ((ball.x - paddle.leftEdge) / paddle.width) * 2 - 1;
      final double speed = sqrt(ball.dx * ball.dx + ball.dy * ball.dy);

      ball.dx = speed * hitOffset * 0.75;
      ball.dy = -sqrt(max(0, speed * speed - ball.dx * ball.dx));
    }
  }

  /// AABB collision — one brick per frame to prevent tunnelling.
  void _handleBrickCollisions() {
    final double r = ball.radius;

    for (final Brick brick in bricks) {
      if (!brick.isAlive) continue;

      final bool withinX =
          ball.x >= brick.x - r && ball.x <= brick.x + brick.width + r;
      final bool withinY =
          ball.y >= brick.y - r && ball.y <= brick.y + brick.height + r;

      if (!withinX || !withinY) continue;

      final double oLeft   = (ball.x - (brick.x - r)).abs();
      final double oRight  = ((brick.x + brick.width + r) - ball.x).abs();
      final double oTop    = (ball.y - (brick.y - r)).abs();
      final double oBottom = ((brick.y + brick.height + r) - ball.y).abs();

      if (min(oTop, oBottom) < min(oLeft, oRight)) {
        ball.dy = -ball.dy;
      } else {
        ball.dx = -ball.dx;
      }

      brick.isAlive = false;
      score += 10;
      break;
    }
  }

  /// Advances to the next level when all bricks are cleared.
  void _checkLevelComplete() {
    if (bricks.isNotEmpty && bricks.every((b) => !b.isAlive)) {
      // Increment here so GamePainter can read the upcoming level number
      // directly from currentLevel while showing the transition overlay.
      currentLevel++;
      gameState = GameState.levelComplete;
      ballTrail.clear();
    }
  }

  void _handleBallOutOfBounds() {
    if (gameState != GameState.playing) return;
    if (ball.y < _screenSize.height + ball.radius) return;

    lives--;
    ballTrail.clear();

    if (lives > 0) {
      _parkBallAbovePaddle();
      _applyLevelSpeed(); // keep current-level speed after a lost life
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
