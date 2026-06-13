import 'dart:math';
import 'dart:ui';

// ─── GameState ────────────────────────────────────────────────────────────────

enum GameState {
  ready,
  playing,
  gameOver,
  levelComplete,
}

// ─── PowerUpType ──────────────────────────────────────────────────────────────

enum PowerUpType {
  growPaddle,
  shrinkPaddle,
  multiBall,
  slowBall,
  growBall,
  shrinkBall,
  extraLife,
}

// ─── Paddle ───────────────────────────────────────────────────────────────────

class Paddle {
  Paddle({required this.width, required this.height});

  double leftEdge = 0;
  double topEdge  = 0;
  double width;          // mutable: growPaddle / shrinkPaddle update it live
  final double height;

  double get centerX => leftEdge + width / 2;
}

// ─── Ball ─────────────────────────────────────────────────────────────────────

class Ball {
  Ball({required this.radius});

  double x      = 0;
  double y      = 0;
  double radius;         // mutable: growBall / shrinkBall update it live
  double dx     = 0;
  double dy     = 0;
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
  final Color  color;

  bool isAlive = true;
}

// ─── PowerUp ──────────────────────────────────────────────────────────────────

class PowerUp {
  PowerUp({required this.x, required this.y, required this.type});

  double x;
  double y;
  final PowerUpType type;

  static const double width     = 22;
  static const double height    = 16;
  static const double fallSpeed = 140; // px / sec
}

// ─── GameEngine ───────────────────────────────────────────────────────────────

class GameEngine {
  // ── Constants ──────────────────────────────────────────────────────────────

  static const double _normalPaddleWidth  = 100;
  static const double _paddleHeight       = 14;
  static const double _paddleBottomMargin = 60;
  static const double _minPaddleWidth     = 36;
  static const double _maxPaddleWidth     = 120;
  static const double _growPaddleBonus    = 24;  // px added by growPaddle
  static const double _shrinkPaddleStep   = 20;  // px removed per shrinkPaddle
  static const double _growPaddleDuration = 10;  // seconds

  static const double _normalBallRadius   = 7;
  static const double _shrunkBallRadius   = 4;
  static const double _initialBallDx      = 180.0;
  static const double _initialBallDy      = -320.0;
  static const double _slowBallFactor     = 0.7;
  static const double _slowBallDuration   = 8;   // seconds

  static const int    _maxTrailLength     = 6;
  static const int    _startingLives      = 3;

  static const double _speedIncreasePerLevel = 0.08;
  static const double _maxSpeedMultiplier    = 2.0;

  static const int    _totalPatterns      = 5;
  static const int    _brickColumns       = 7;
  static const double _brickHeight        = 14;
  static const double _brickGap           = 5;
  static const double _brickGridTopMargin = 80;

  static const double _powerUpSpawnChance = 0.18;

  static const List<Color> _rowColors = [
    Color(0xFFFF3B6B),
    Color(0xFFFF8E3B),
    Color(0xFFFFD23B),
    Color(0xFF3BFF8E),
    Color(0xFF3BD1FF),
  ];

  // Weighted pool — common types appear 2×; extraLife only 1× (rare).
  static const List<PowerUpType> _powerUpPool = [
    PowerUpType.growPaddle,
    PowerUpType.growPaddle,
    PowerUpType.shrinkPaddle,
    PowerUpType.shrinkPaddle,
    PowerUpType.multiBall,
    PowerUpType.multiBall,
    PowerUpType.slowBall,
    PowerUpType.slowBall,
    PowerUpType.growBall,
    PowerUpType.growBall,
    PowerUpType.shrinkBall,
    PowerUpType.shrinkBall,
    PowerUpType.extraLife,
  ];

  // ── Public state (read by GamePainter / GameScreen) ────────────────────────

  final Paddle             paddle         = Paddle(width: _normalPaddleWidth, height: _paddleHeight);
  final List<Ball>         balls          = [];
  final List<List<Offset>> ballTrails     = [];
  final List<Brick>        bricks         = [];
  final List<PowerUp>      activePowerUps = [];

  GameState gameState    = GameState.ready;
  int       lives        = _startingLives;
  int       score        = 0;
  int       currentLevel = 1;
  int       frameCount   = 0;

  // ── Private ────────────────────────────────────────────────────────────────

  final Random _rng   = Random();
  Size _screenSize    = Size.zero;
  bool _isInitialized = false;

  // Paddle-width effect state.
  double _levelShrinkAmt   = 0;     // cumulative shrinkPaddle, level-wide
  bool   _growPaddleActive = false;
  double _growPaddleTimer  = 0;

  // Ball effect state.
  bool   _ballShrunk     = false;   // level-wide shrinkBall flag
  bool   _slowBallActive = false;
  double _slowBallTimer  = 0;

  // ── Computed effective sizes ────────────────────────────────────────────────

  // Effective paddle width = base − levelShrink + (growBonus if active), clamped.
  double get _effectivePaddleWidth {
    final double base     = _normalPaddleWidth - _levelShrinkAmt;
    final double withGrow = base + (_growPaddleActive ? _growPaddleBonus : 0);
    return withGrow.clamp(_minPaddleWidth, _maxPaddleWidth);
  }

  double get _effectiveBallRadius =>
      _ballShrunk ? _shrunkBallRadius : _normalBallRadius;

  // ── Screen size ────────────────────────────────────────────────────────────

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
    _resetToBall();
    _applyLevelSpeed();
  }

  // Discards all balls and creates one fresh ball parked above the paddle.
  void _resetToBall() {
    balls.clear();
    ballTrails.clear();
    final Ball b = Ball(radius: _effectiveBallRadius);
    b.x = paddle.centerX;
    b.y = paddle.topEdge - b.radius - 4;
    balls.add(b);
    ballTrails.add([]);
  }

  void _parkBallsAbovePaddle() {
    if (balls.isEmpty) return;
    final Ball b = balls.first;
    b.x = paddle.centerX;
    b.y = paddle.topEdge - b.radius - 4;
  }

  // ── Speed scaling ──────────────────────────────────────────────────────────

  double _speedMultiplier(int level) =>
      (1.0 + (level - 1) * _speedIncreasePerLevel).clamp(1.0, _maxSpeedMultiplier);

  void _applyLevelSpeed() {
    if (balls.isEmpty) return;
    final double m = _speedMultiplier(currentLevel);
    balls.first.dx = _initialBallDx * m;
    balls.first.dy = _initialBallDy * m;
  }

  // ── Level system ───────────────────────────────────────────────────────────

  void buildLevel(int level) {
    bricks.clear();
    activePowerUps.clear();

    final double gameWidth  = _screenSize.width;
    final double brickWidth =
        (gameWidth * 0.92 - (_brickColumns - 1) * _brickGap) / _brickColumns;
    final double totalGridWidth =
        _brickColumns * brickWidth + (_brickColumns - 1) * _brickGap;
    final double gridLeft = (gameWidth - totalGridWidth) / 2;

    switch (((level - 1) % _totalPatterns) + 1) {
      case 1: _buildFullGrid(brickWidth, gridLeft);
      case 2: _buildPyramid(brickWidth, gridLeft);
      case 3: _buildCheckerboard(brickWidth, gridLeft);
      case 4: _buildDualBlocks(brickWidth, gridLeft);
      case 5: _buildHollowRect(brickWidth, gridLeft);
      default: _buildFullGrid(brickWidth, gridLeft);
    }
  }

  void _buildFromGrid(List<List<bool>> grid, double brickWidth, double gridLeft) {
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

  void _buildFullGrid(double w, double l) => _buildFromGrid([
    [true, true, true, true, true, true, true],
    [true, true, true, true, true, true, true],
    [true, true, true, true, true, true, true],
    [true, true, true, true, true, true, true],
    [true, true, true, true, true, true, true],
  ], w, l);

  void _buildPyramid(double w, double l) => _buildFromGrid([
    [false, false, false, true,  false, false, false],
    [false, false, true,  true,  true,  false, false],
    [false, true,  true,  true,  true,  true,  false],
    [true,  true,  true,  true,  true,  true,  true],
    [true,  true,  true,  true,  true,  true,  true],
  ], w, l);

  void _buildCheckerboard(double w, double l) => _buildFromGrid([
    [true,  false, true,  false, true,  false, true],
    [false, true,  false, true,  false, true,  false],
    [true,  false, true,  false, true,  false, true],
    [false, true,  false, true,  false, true,  false],
    [true,  false, true,  false, true,  false, true],
  ], w, l);

  void _buildDualBlocks(double w, double l) => _buildFromGrid([
    [true, true, true, false, true, true, true],
    [true, true, true, false, true, true, true],
    [true, true, true, false, true, true, true],
    [true, true, true, false, true, true, true],
    [true, true, true, false, true, true, true],
  ], w, l);

  void _buildHollowRect(double w, double l) => _buildFromGrid([
    [true,  true,  true,  true,  true,  true,  true],
    [true,  false, false, false, false, false, true],
    [true,  false, false, false, false, false, true],
    [true,  false, false, false, false, false, true],
    [true,  true,  true,  true,  true,  true,  true],
  ], w, l);

  // ── Input ──────────────────────────────────────────────────────────────────

  void updatePaddlePosition(double fingerX) {
    final double desiredLeft = fingerX - paddle.width / 2;
    final double maxLeft     = _screenSize.width - paddle.width;
    paddle.leftEdge = desiredLeft.clamp(0.0, maxLeft);
  }

  void launch() {
    if (gameState == GameState.ready) gameState = GameState.playing;
  }

  void advanceToNextLevel() {
    _clearAllEffects();
    paddle.width = _normalPaddleWidth;
    buildLevel(currentLevel);
    _placeObjectsAtStartPositions();
    gameState = GameState.ready;
  }

  void restart() {
    currentLevel = 1;
    lives        = _startingLives;
    score        = 0;
    _clearAllEffects();
    paddle.width = _normalPaddleWidth;
    buildLevel(currentLevel);
    _placeObjectsAtStartPositions();
    gameState = GameState.ready;
  }

  // ── Effect resets ──────────────────────────────────────────────────────────

  void _clearAllEffects() {
    _levelShrinkAmt  = 0;
    _ballShrunk      = false;
    _growPaddleActive = false;
    _growPaddleTimer  = 0;
    _slowBallActive  = false;
    _slowBallTimer   = 0;
    activePowerUps.clear();
  }

  // Only temporary (timed) effects clear on life loss.
  // Level-wide modifiers (shrinkPaddle, shrinkBall) survive within the same level.
  void _clearTemporaryEffects() {
    _growPaddleActive = false;
    _growPaddleTimer  = 0;
    _slowBallActive  = false;
    _slowBallTimer   = 0;
    paddle.width = _effectivePaddleWidth;
    paddle.leftEdge = paddle.leftEdge.clamp(0.0, _screenSize.width - paddle.width);
  }

  // ── Game loop ──────────────────────────────────────────────────────────────

  void update(Duration deltaTime) {
    frameCount++;

    if (gameState == GameState.ready) {
      _parkBallsAbovePaddle();
      return;
    }
    if (gameState != GameState.playing) return;

    final double dt = deltaTime.inMicroseconds / 1e6;

    _tickTimers(dt);
    _moveBalls(dt);
    _bounceOffWalls();
    _handlePaddleCollisions();
    _handleBrickCollisions();
    _movePowerUps(dt);
    _collectPowerUps();
    _checkLevelComplete();
    _handleBallsOutOfBounds();
    _updateTrails();
  }

  // ── Timers ─────────────────────────────────────────────────────────────────

  void _tickTimers(double dt) {
    if (_growPaddleActive) {
      _growPaddleTimer -= dt;
      if (_growPaddleTimer <= 0) {
        _growPaddleActive = false;
        _growPaddleTimer  = 0;
        paddle.width = _effectivePaddleWidth;
        paddle.leftEdge = paddle.leftEdge.clamp(0.0, _screenSize.width - paddle.width);
      }
    }

    if (_slowBallActive) {
      _slowBallTimer -= dt;
      if (_slowBallTimer <= 0) {
        for (final Ball b in balls) {
          b.dx /= _slowBallFactor;
          b.dy /= _slowBallFactor;
        }
        _slowBallActive = false;
        _slowBallTimer  = 0;
      }
    }
  }

  // ── Physics ────────────────────────────────────────────────────────────────

  void _moveBalls(double dt) {
    for (final Ball b in balls) {
      b.x += b.dx * dt;
      b.y += b.dy * dt;
    }
  }

  void _bounceOffWalls() {
    for (final Ball b in balls) {
      if (b.x - b.radius <= 0) {
        b.x  = b.radius;
        b.dx = b.dx.abs();
      }
      if (b.x + b.radius >= _screenSize.width) {
        b.x  = _screenSize.width - b.radius;
        b.dx = -b.dx.abs();
      }
      if (b.y - b.radius <= 0) {
        b.y  = b.radius;
        b.dy = b.dy.abs();
      }
    }
  }

  void _handlePaddleCollisions() {
    for (final Ball b in balls) {
      if (b.dy <= 0) continue;

      final bool hitsTop   = b.y + b.radius >= paddle.topEdge;
      final bool inWidth   = b.x >= paddle.leftEdge && b.x <= paddle.leftEdge + paddle.width;
      final bool notPassed = b.y - b.radius <= paddle.topEdge + paddle.height;

      if (hitsTop && inWidth && notPassed) {
        b.y = paddle.topEdge - b.radius;

        final double hitOffset = ((b.x - paddle.leftEdge) / paddle.width) * 2 - 1;
        final double speed     = sqrt(b.dx * b.dx + b.dy * b.dy);
        b.dx = speed * hitOffset * 0.75;
        b.dy = -sqrt(max(0, speed * speed - b.dx * b.dx));
      }
    }
  }

  // Each ball can destroy at most one brick per frame to prevent tunnelling.
  void _handleBrickCollisions() {
    for (final Ball b in balls) {
      final double r = b.radius;
      for (final Brick brick in bricks) {
        if (!brick.isAlive) continue;

        final bool inX = b.x >= brick.x - r && b.x <= brick.x + brick.width + r;
        final bool inY = b.y >= brick.y - r && b.y <= brick.y + brick.height + r;
        if (!inX || !inY) continue;

        final double oLeft   = (b.x - (brick.x - r)).abs();
        final double oRight  = ((brick.x + brick.width + r) - b.x).abs();
        final double oTop    = (b.y - (brick.y - r)).abs();
        final double oBottom = ((brick.y + brick.height + r) - b.y).abs();

        if (min(oTop, oBottom) < min(oLeft, oRight)) {
          b.dy = -b.dy;
        } else {
          b.dx = -b.dx;
        }

        brick.isAlive = false;
        score += 10;
        _trySpawnPowerUp(brick.x + brick.width / 2, brick.y + brick.height / 2);
        break;
      }
    }
  }

  // ── Power-up spawning ──────────────────────────────────────────────────────

  void _trySpawnPowerUp(double cx, double cy) {
    if (_rng.nextDouble() > _powerUpSpawnChance) return;
    activePowerUps.add(PowerUp(
      x:    cx,
      y:    cy,
      type: _powerUpPool[_rng.nextInt(_powerUpPool.length)],
    ));
  }

  // ── Power-up movement and collection ──────────────────────────────────────

  void _movePowerUps(double dt) {
    for (final PowerUp p in activePowerUps) {
      p.y += PowerUp.fallSpeed * dt;
    }
  }

  void _collectPowerUps() {
    activePowerUps.removeWhere((PowerUp p) {
      if (p.y > _screenSize.height + PowerUp.height) return true; // missed

      // AABB — p.x/p.y is the capsule centre.
      final bool overlapX = p.x + PowerUp.width / 2  >= paddle.leftEdge &&
                            p.x - PowerUp.width / 2  <= paddle.leftEdge + paddle.width;
      final bool overlapY = p.y + PowerUp.height / 2 >= paddle.topEdge &&
                            p.y - PowerUp.height / 2 <= paddle.topEdge + paddle.height;

      if (overlapX && overlapY) {
        _applyPowerUp(p.type);
        return true;
      }
      return false;
    });
  }

  void _applyPowerUp(PowerUpType type) {
    switch (type) {
      case PowerUpType.growPaddle:
        _growPaddleActive = true;
        _growPaddleTimer  = _growPaddleDuration;
        paddle.width = _effectivePaddleWidth;
        paddle.leftEdge = paddle.leftEdge.clamp(0.0, _screenSize.width - paddle.width);

      case PowerUpType.shrinkPaddle:
        _levelShrinkAmt += _shrinkPaddleStep;
        paddle.width = _effectivePaddleWidth;
        paddle.leftEdge = paddle.leftEdge.clamp(0.0, _screenSize.width - paddle.width);

      case PowerUpType.multiBall:
        _spawnExtraBalls();

      case PowerUpType.slowBall:
        // Only scale speeds on first activation; re-collecting just refreshes timer.
        if (!_slowBallActive) {
          for (final Ball b in balls) {
            b.dx *= _slowBallFactor;
            b.dy *= _slowBallFactor;
          }
        }
        _slowBallActive = true;
        _slowBallTimer  = _slowBallDuration;

      case PowerUpType.growBall:
        // Cancels shrinkBall; returns all balls to normal radius.
        _ballShrunk = false;
        for (final Ball b in balls) {
          b.radius = _normalBallRadius;
        }

      case PowerUpType.shrinkBall:
        _ballShrunk = true;
        for (final Ball b in balls) {
          b.radius = _shrunkBallRadius;
        }

      case PowerUpType.extraLife:
        lives++;
    }
  }

  void _spawnExtraBalls() {
    if (balls.isEmpty) return;
    final Ball   src   = balls.first;
    final double speed = sqrt(src.dx * src.dx + src.dy * src.dy);
    final double angle = atan2(src.dy, src.dx);

    for (final double offset in [-0.5, 0.5]) {
      final Ball nb = Ball(radius: src.radius);
      nb.x  = src.x;
      nb.y  = src.y;
      nb.dx = speed * cos(angle + offset);
      nb.dy = speed * sin(angle + offset);
      // Match the active slow state so new balls are not faster than existing ones.
      if (_slowBallActive) {
        nb.dx *= _slowBallFactor;
        nb.dy *= _slowBallFactor;
      }
      balls.add(nb);
      ballTrails.add([]);
    }
  }

  // ── Level complete ─────────────────────────────────────────────────────────

  void _checkLevelComplete() {
    if (bricks.isNotEmpty && bricks.every((b) => !b.isAlive)) {
      currentLevel++;
      gameState = GameState.levelComplete;
      // Clear so the update loop stays safe after the state change.
      balls.clear();
      ballTrails.clear();
      activePowerUps.clear();
    }
  }

  // ── Ball out of bounds ─────────────────────────────────────────────────────

  void _handleBallsOutOfBounds() {
    if (gameState != GameState.playing) return;

    // Remove individual balls that fell off the bottom.
    for (int i = balls.length - 1; i >= 0; i--) {
      if (balls[i].y >= _screenSize.height + balls[i].radius) {
        balls.removeAt(i);
        ballTrails.removeAt(i);
      }
    }

    // A life is only lost when the last ball is gone.
    if (balls.isNotEmpty) return;

    lives--;
    activePowerUps.clear();

    if (lives > 0) {
      _clearTemporaryEffects();
      _resetToBall();
      _applyLevelSpeed();
      gameState = GameState.ready;
    } else {
      gameState = GameState.gameOver;
    }
  }

  // ── Trail ──────────────────────────────────────────────────────────────────

  void _updateTrails() {
    for (int i = 0; i < balls.length; i++) {
      if (i >= ballTrails.length) break; // guard: lengths must always match
      final List<Offset> trail = ballTrails[i];
      trail.add(Offset(balls[i].x, balls[i].y));
      if (trail.length > _maxTrailLength) trail.removeAt(0);
    }
  }
}
