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
  // ── Common (PR #7a) ────────────────────────────────────────────────────────
  growPaddle,
  shrinkPaddle,
  multiBall,
  slowBall,
  growBall,
  shrinkBall,
  extraLife,
  // ── Special / destructive (PR #7b) ────────────────────────────────────────
  laser,     // armed paddle; tap-to-fire bolt
  fireball,  // balls pass through bricks for 8 s
  bombBall,  // every brick hit causes area blast for 6 s
  danger,    // red capsule — instant game over if caught
}

// ─── Paddle ───────────────────────────────────────────────────────────────────

class Paddle {
  Paddle({required this.width, required this.height});

  double leftEdge = 0;
  double topEdge  = 0;
  double width;
  final double height;

  double get centerX => leftEdge + width / 2;
}

// ─── Ball ─────────────────────────────────────────────────────────────────────

class Ball {
  Ball({required this.radius});

  double x      = 0;
  double y      = 0;
  double radius;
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
    this.maxHits = 1,
  }) : hitsRemaining = maxHits;

  final double x;
  final double y;
  final double width;
  final double height;
  final Color  color;
  final int    maxHits;
  int          hitsRemaining;

  bool get isAlive     => hitsRemaining > 0;
  // 0 = fresh, 1 = one hit taken, 2 = two hits taken (about to break)
  int  get damageStage => maxHits - hitsRemaining;
}

// ─── PowerUp ──────────────────────────────────────────────────────────────────

class PowerUp {
  PowerUp({required this.x, required this.y, required this.type, required this.color});

  double x;
  double y;
  final PowerUpType type;
  final Color       color; // used for the collection particle burst

  static const double width     = 22;
  static const double height    = 16;
  static const double fallSpeed = 140; // px / sec
}

// ─── LaserBolt ────────────────────────────────────────────────────────────────

class LaserBolt {
  LaserBolt({required this.x, required this.y});

  double x;
  double y; // tip of the bolt (moves upward)

  static const double speed  = 800; // px / sec
  static const double length = 22;  // visual height in px
  static const double width  = 3;
}

// ─── Explosion ────────────────────────────────────────────────────────────────

class Explosion {
  Explosion({required this.x, required this.y});

  final double x;
  final double y;
  double progress = 0; // 0 → 1 over [duration] seconds

  static const double duration  = 0.4; // seconds
  static const double maxRadius = 72;  // px at peak
}

// ─── Particle ─────────────────────────────────────────────────────────────────

class Particle {
  Particle({
    required this.x,
    required this.y,
    required this.dx,
    required this.dy,
    required this.color,
    required this.size,
  });

  double x;
  double y;
  double dx;
  double dy;
  double life = 1.0; // 1.0 (fresh) → 0.0 (dead)
  final Color  color;
  final double size;
}

// ─── FloatingText ─────────────────────────────────────────────────────────────

class FloatingText {
  FloatingText({required this.x, required this.y, required this.text, required this.color});

  double x;
  double y;
  final String text;
  final Color  color;
  double life = 1.0; // 1.0 (fresh) → 0.0 (dead)

  static const double duration  = 0.9; // seconds until fully faded
  static const double riseSpeed = 55;  // px / sec upward
}

// ─── GameEngine ───────────────────────────────────────────────────────────────

class GameEngine {
  // ── Constants ──────────────────────────────────────────────────────────────

  static const double _normalPaddleWidth  = 100;
  static const double _paddleHeight       = 14;
  static const double _paddleBottomMargin = 60;
  static const double _minPaddleWidth     = 36;
  static const double _maxPaddleWidth     = 120;
  static const double _growPaddleBonus    = 24;
  static const double _shrinkPaddleStep   = 20;
  static const double _growPaddleDuration = 10;

  static const double _normalBallRadius   = 7;
  static const double _shrunkBallRadius   = 4;
  static const double _initialBallDx      = 180.0;
  static const double _initialBallDy      = -320.0;
  static const double _slowBallFactor     = 0.7;
  static const double _slowBallDuration   = 8;

  static const double _laserArmedDuration   = 10; // seconds
  static const double _fireballDuration     = 8;  // seconds
  static const double _bombBallDuration     = 6;  // seconds
  static const double _bombBlastRadius      = 60; // px

  static const int    _maxTrailLength     = 10; // increased for smoother trail
  static const int    _startingLives      = 3;

  static const int    _maxParticles       = 200;
  static const double _particleGravity    = 260; // px/s² downward pull
  static const double _particleDecay      = 1.8; // life units lost per second
  static const double _speedIncreasePerLevel = 0.06; // +6% per level → cap at ~level 13
  static const double _maxSpeedMultiplier    = 1.75; // 1.75× base speed ceiling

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

  // Weighted pool.
  // Common types: 2× each  |  extraLife: 1× (rare)
  // danger: 3× (medium)  |  laser/fireball/bombBall: 1× each (super rare)
  static const List<PowerUpType> _powerUpPool = [
    PowerUpType.growPaddle,   PowerUpType.growPaddle,
    PowerUpType.shrinkPaddle, PowerUpType.shrinkPaddle,
    PowerUpType.multiBall,    PowerUpType.multiBall,
    PowerUpType.slowBall,     PowerUpType.slowBall,
    PowerUpType.growBall,     PowerUpType.growBall,
    PowerUpType.shrinkBall,   PowerUpType.shrinkBall,
    PowerUpType.extraLife,
    PowerUpType.danger,    PowerUpType.danger, PowerUpType.danger,
    PowerUpType.laser,
    PowerUpType.fireball,
    PowerUpType.bombBall,
  ];

  // ── Public state ───────────────────────────────────────────────────────────

  final Paddle             paddle         = Paddle(width: _normalPaddleWidth, height: _paddleHeight);
  final List<Ball>         balls          = [];
  final List<List<Offset>> ballTrails     = [];
  final List<Brick>        bricks         = [];
  final List<PowerUp>      activePowerUps = [];
  final List<LaserBolt>    laserBolts     = [];
  final List<Explosion>    explosions     = [];
  final List<Particle>     particles      = [];
  final List<FloatingText> floatingTexts  = [];

  GameState gameState    = GameState.ready;
  int       lives        = _startingLives;
  int       score        = 0;
  int       currentLevel = 1;
  int       frameCount   = 0;

  // Loaded from storage by GameScreen at startup; compared on game over.
  int  highScore      = 0;
  bool isNewHighScore = false;

  // Expose special-mode flags so GamePainter can alter ball / paddle visuals.
  bool   get laserArmed       => _laserArmed;
  bool   get fireballActive   => _fireballActive;
  bool   get bombBallActive   => _bombBallActive;
  Offset get shakeOffset      => Offset(_shakeX, _shakeY);
  double get overlayFade      => _overlayFade;
  double get paddlePulse      => _paddlePulse;
  Color  get lastPowerUpColor => _lastPowerUpColor;

  // ── Private ────────────────────────────────────────────────────────────────

  final Random _rng   = Random();
  Size _screenSize    = Size.zero;
  bool _isInitialized = false;

  // Paddle-width effects.
  double _levelShrinkAmt   = 0;
  bool   _growPaddleActive = false;
  double _growPaddleTimer  = 0;

  // Ball effects.
  bool   _ballShrunk     = false;
  bool   _slowBallActive = false;
  double _slowBallTimer  = 0;

  // Special effects (PR #7b).
  bool   _laserArmed     = false;
  double _laserTimer     = 0;
  bool   _fireballActive = false;
  double _fireballTimer  = 0;
  bool   _bombBallActive = false;
  double _bombBallTimer  = 0;

  // Screen shake.
  double _shakeMagnitude = 0;
  double _shakeX         = 0;
  double _shakeY         = 0;

  // Overlay fade (0 → 1 as game-over / level-complete fades in).
  double _overlayFade = 0;

  // Power-up pickup pulse visual.
  double _paddlePulse     = 0;
  Color  _lastPowerUpColor = const Color(0xFF3BD1FF);

  // ── Computed effective sizes ────────────────────────────────────────────────

  double get _effectivePaddleWidth {
    final double base     = _normalPaddleWidth - _levelShrinkAmt;
    final double withGrow = base + (_growPaddleActive ? _growPaddleBonus : 0);
    return withGrow.clamp(_minPaddleWidth, _maxPaddleWidth);
  }

  double get _effectiveBallRadius =>
      _ballShrunk ? _shrunkBallRadius : _normalBallRadius;

  // ── Screen size ────────────────────────────────────────────────────────────

  void setScreenSize(Size size) {
    if (size == _screenSize) return;
    _screenSize = size;

    if (!_isInitialized && size != Size.zero) {
      _isInitialized = true;
      _placeObjectsAtStartPositions();
    }
    if (size != Size.zero) buildLevel(currentLevel);
  }

  void _placeObjectsAtStartPositions() {
    paddle.leftEdge = (_screenSize.width - paddle.width) / 2;
    paddle.topEdge  = _screenSize.height - paddle.height - _paddleBottomMargin;
    _resetToBall();
    _applyLevelSpeed();
  }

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
    final double totalW   = _brickColumns * brickWidth + (_brickColumns - 1) * _brickGap;
    final double gridLeft = (gameWidth - totalW) / 2;

    switch (((level - 1) % _totalPatterns) + 1) {
      case 1: _buildFullGrid(brickWidth, gridLeft);
      case 2: _buildPyramid(brickWidth, gridLeft);
      case 3: _buildCheckerboard(brickWidth, gridLeft);
      case 4: _buildDualBlocks(brickWidth, gridLeft);
      case 5: _buildHollowRect(brickWidth, gridLeft);
      default: _buildFullGrid(brickWidth, gridLeft);
    }
  }

  // ── HP distribution ─────────────────────────────────────────────────────────
  // (oneHit%, twoHit%, threeHit%) per level — tunable without touching core logic.
  static (double, double, double) _hpDist(int level) {
    if (level <= 2) return (1.00, 0.00, 0.00);
    if (level == 3) return (0.80, 0.20, 0.00);
    if (level == 4) return (0.65, 0.35, 0.00);
    if (level == 5) return (0.40, 0.50, 0.10);
    if (level == 6) return (0.35, 0.50, 0.15);
    if (level == 7) return (0.20, 0.45, 0.35);
    return               (0.10, 0.40, 0.50); // level 8+
  }

  int _assignMaxHits(int level) {
    final (double one, double two, double three) = _hpDist(level);
    final double roll = _rng.nextDouble();
    if (roll < one)       return 1;
    if (roll < one + two) return 2;
    return                       3;
  }

  void _buildFromGrid(List<List<bool>> grid, double brickWidth, double gridLeft) {
    for (int row = 0; row < grid.length; row++) {
      for (int col = 0; col < grid[row].length; col++) {
        if (!grid[row][col]) continue;
        bricks.add(Brick(
          x:       gridLeft + col * (brickWidth + _brickGap),
          y:       _brickGridTopMargin + row * (_brickHeight + _brickGap),
          width:   brickWidth,
          height:  _brickHeight,
          color:   _rowColors[row % _rowColors.length],
          maxHits: _assignMaxHits(currentLevel),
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
    paddle.leftEdge = desiredLeft.clamp(0.0, _screenSize.width - paddle.width);
  }

  void launch() {
    if (gameState == GameState.ready) gameState = GameState.playing;
  }

  /// Called by GameScreen on every tap while in [GameState.playing].
  /// Fires a laser bolt if the paddle is armed; otherwise no-op.
  void tryFireLaser() {
    if (!_laserArmed || gameState != GameState.playing) return;
    laserBolts.add(LaserBolt(x: paddle.centerX, y: paddle.topEdge));
  }

  void advanceToNextLevel() {
    _clearAllEffects();
    paddle.width = _normalPaddleWidth;
    buildLevel(currentLevel);
    _placeObjectsAtStartPositions();
    gameState = GameState.ready;
  }

  // Synchronously updates highScore / isNewHighScore at game-over time.
  // The actual disk write is triggered by GameScreen (keeps service out of engine).
  void _checkHighScore() {
    if (score > highScore) {
      highScore      = score;
      isNewHighScore = true;
    } else {
      isNewHighScore = false;
    }
  }

  void restart() {
    currentLevel    = 1;
    lives           = _startingLives;
    score           = 0;
    isNewHighScore  = false;
    _clearAllEffects();
    paddle.width = _normalPaddleWidth;
    buildLevel(currentLevel);
    _placeObjectsAtStartPositions();
    gameState = GameState.ready;
  }

  // ── Effect resets ──────────────────────────────────────────────────────────

  void _clearAllEffects() {
    _levelShrinkAmt   = 0;
    _ballShrunk       = false;
    _growPaddleActive = false;
    _growPaddleTimer  = 0;
    _slowBallActive   = false;
    _slowBallTimer    = 0;
    _laserArmed       = false;
    _laserTimer       = 0;
    _fireballActive   = false;
    _fireballTimer    = 0;
    _bombBallActive   = false;
    _bombBallTimer    = 0;
    activePowerUps.clear();
    laserBolts.clear();
    explosions.clear();
    particles.clear();
    floatingTexts.clear();
  }

  // Only timed effects clear on life loss; level-wide modifiers survive.
  void _clearTemporaryEffects() {
    _growPaddleActive = false;
    _growPaddleTimer  = 0;
    _slowBallActive   = false;
    _slowBallTimer    = 0;
    _laserArmed       = false;
    _laserTimer       = 0;
    _fireballActive   = false;
    _fireballTimer    = 0;
    _bombBallActive   = false;
    _bombBallTimer    = 0;
    paddle.width = _effectivePaddleWidth;
    paddle.leftEdge = paddle.leftEdge.clamp(0.0, _screenSize.width - paddle.width);
    laserBolts.clear();
    explosions.clear();
  }

  // ── Game loop ──────────────────────────────────────────────────────────────

  void update(Duration deltaTime) {
    frameCount++;
    final double dt = deltaTime.inMicroseconds / 1e6;

    // Run every frame regardless of state.
    _updateShake(dt);
    _updateOverlayFade(dt);
    _updateFloatingTexts(dt);
    _updatePaddlePulse(dt);

    if (gameState == GameState.ready) {
      _parkBallsAbovePaddle();
      return;
    }
    if (gameState != GameState.playing) return;

    _tickTimers(dt);
    _moveBalls(dt);
    _bounceOffWalls();
    _handlePaddleCollisions();
    _handleBrickCollisions();
    _updateLaserBolts(dt);
    _updateExplosions(dt);
    _movePowerUps(dt);
    _collectPowerUps();
    _checkLevelComplete();
    _handleBallsOutOfBounds();
    _updateTrails();
    _updateParticles(dt);
  }

  void _triggerShake(double magnitude) {
    if (magnitude > _shakeMagnitude) _shakeMagnitude = magnitude;
  }

  void _spawnFloatingText(double x, double y, String text, Color color) {
    floatingTexts.add(FloatingText(x: x, y: y, text: text, color: color));
  }

  void _updateShake(double dt) {
    if (_shakeMagnitude > 0.5) {
      _shakeMagnitude -= _shakeMagnitude * 8.0 * dt;
      _shakeX = (_rng.nextDouble() * 2 - 1) * _shakeMagnitude;
      _shakeY = (_rng.nextDouble() * 2 - 1) * _shakeMagnitude;
    } else {
      _shakeMagnitude = 0;
      _shakeX = 0;
      _shakeY = 0;
    }
  }

  void _updateOverlayFade(double dt) {
    final bool show = gameState == GameState.gameOver || gameState == GameState.levelComplete;
    if (show) {
      _overlayFade = (_overlayFade + dt * 4.0).clamp(0.0, 1.0);
    } else {
      _overlayFade = 0.0;
    }
  }

  void _updateFloatingTexts(double dt) {
    floatingTexts.removeWhere((FloatingText ft) {
      ft.y    -= FloatingText.riseSpeed * dt;
      ft.life -= dt / FloatingText.duration;
      return ft.life <= 0;
    });
  }

  void _updatePaddlePulse(double dt) {
    if (_paddlePulse > 0) {
      _paddlePulse = (_paddlePulse - dt * 3.0).clamp(0.0, 1.0);
    }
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

    if (_laserArmed) {
      _laserTimer -= dt;
      if (_laserTimer <= 0) {
        _laserArmed = false;
        _laserTimer = 0;
      }
    }

    if (_fireballActive) {
      _fireballTimer -= dt;
      if (_fireballTimer <= 0) {
        _fireballActive = false;
        _fireballTimer  = 0;
      }
    }

    if (_bombBallActive) {
      _bombBallTimer -= dt;
      if (_bombBallTimer <= 0) {
        _bombBallActive = false;
        _bombBallTimer  = 0;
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
        spawnParticles(b.x, paddle.topEdge, const Color(0xFF3BD1FF), 5);
      }
    }
  }

  void _handleBrickCollisions() {
    for (final Ball b in balls) {
      if (_fireballActive) {
        _fireballBrickCollision(b);
      } else {
        _normalBrickCollision(b);
      }
    }
  }

  // Fireball: pass through and destroy every touched brick; no bounce, no spawns.
  void _fireballBrickCollision(Ball b) {
    final double r = b.radius;
    for (final Brick brick in bricks) {
      if (!brick.isAlive) continue;
      final bool inX = b.x >= brick.x - r && b.x <= brick.x + brick.width + r;
      final bool inY = b.y >= brick.y - r && b.y <= brick.y + brick.height + r;
      if (inX && inY) {
        brick.hitsRemaining = 0; // fireball insta-kills regardless of HP
        score += 10;
        final double cx = brick.x + brick.width / 2;
        final double cy = brick.y + brick.height / 2;
        spawnParticles(cx, cy, brick.color, 6);
        _triggerShake(2.0);
        _spawnFloatingText(cx, cy, '+10', brick.color);
      }
    }
  }

  // Normal: one brick per frame, bounce, spawn power-up or trigger bomb.
  void _normalBrickCollision(Ball b) {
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

      brick.hitsRemaining--;

      final double cx = brick.x + brick.width / 2;
      final double cy = brick.y + brick.height / 2;

      if (!brick.isAlive) {
        // Brick destroyed
        score += 10;
        spawnParticles(cx, cy, brick.color, 12);
        _triggerShake(2.5);
        _spawnFloatingText(cx, cy, '+10', brick.color);
        if (_bombBallActive) {
          _triggerExplosion(cx, cy);
        } else {
          _trySpawnPowerUp(cx, cy);
        }
      } else {
        // Brick survived — small feedback
        spawnParticles(cx, cy, brick.color, 4);
        _triggerShake(1.5);
      }
      break;
    }
  }

  // ── Laser bolts ────────────────────────────────────────────────────────────

  void _updateLaserBolts(double dt) {
    laserBolts.removeWhere((LaserBolt bolt) {
      bolt.y -= LaserBolt.speed * dt;

      if (bolt.y + LaserBolt.length < 0) return true; // left the screen

      for (final Brick brick in bricks) {
        if (!brick.isAlive) continue;
        final bool inX = bolt.x >= brick.x && bolt.x <= brick.x + brick.width;
        final bool inY = bolt.y <= brick.y + brick.height && bolt.y + LaserBolt.length >= brick.y;
        if (inX && inY) {
          brick.hitsRemaining = 0; // laser insta-kills regardless of HP
          score += 10;
          final double cx = brick.x + brick.width / 2;
          final double cy = brick.y + brick.height / 2;
          spawnParticles(cx, cy, brick.color, 10);
          _triggerShake(2.0);
          _spawnFloatingText(cx, cy, '+10', brick.color);
          return true; // bolt is consumed
        }
      }
      return false;
    });
  }

  // ── Bomb explosion ─────────────────────────────────────────────────────────

  void _triggerExplosion(double cx, double cy) {
    explosions.add(Explosion(x: cx, y: cy));
    spawnParticles(cx, cy, const Color(0xFFFFD23B), 20);
    _triggerShake(4.0);

    for (final Brick brick in bricks) {
      if (!brick.isAlive) continue;
      final double bcx  = brick.x + brick.width / 2;
      final double bcy  = brick.y + brick.height / 2;
      final double dist = sqrt((bcx - cx) * (bcx - cx) + (bcy - cy) * (bcy - cy));
      if (dist <= _bombBlastRadius) {
        brick.hitsRemaining = 0; // explosion insta-kills regardless of HP
        score += 10;
        _spawnFloatingText(bcx, bcy, '+10', const Color(0xFFFFD23B));
      }
    }
  }

  void _updateExplosions(double dt) {
    explosions.removeWhere((Explosion e) {
      e.progress += dt / Explosion.duration;
      return e.progress >= 1.0;
    });
  }

  // ── Power-up spawning ──────────────────────────────────────────────────────

  void _trySpawnPowerUp(double cx, double cy) {
    if (_rng.nextDouble() > _powerUpSpawnChance) return;
    final PowerUpType type = _powerUpPool[_rng.nextInt(_powerUpPool.length)];
    activePowerUps.add(PowerUp(
      x:     cx,
      y:     cy,
      type:  type,
      color: _powerUpParticleColor(type),
    ));
  }

  // ── Power-up movement and collection ──────────────────────────────────────

  void _movePowerUps(double dt) {
    for (final PowerUp p in activePowerUps) {
      p.y += PowerUp.fallSpeed * dt;
    }
  }

  void _collectPowerUps() {
    bool dangerHit = false;

    activePowerUps.removeWhere((PowerUp p) {
      if (dangerHit) return true; // clear remaining after game over

      if (p.y > _screenSize.height + PowerUp.height) return true; // missed

      final bool overlapX = p.x + PowerUp.width / 2  >= paddle.leftEdge &&
                            p.x - PowerUp.width / 2  <= paddle.leftEdge + paddle.width;
      final bool overlapY = p.y + PowerUp.height / 2 >= paddle.topEdge &&
                            p.y - PowerUp.height / 2 <= paddle.topEdge + paddle.height;

      if (overlapX && overlapY) {
        if (p.type == PowerUpType.danger) {
          dangerHit = true;
        } else {
          spawnParticles(p.x, p.y, p.color, 10);
          _paddlePulse     = 1.0;
          _lastPowerUpColor = p.color;
          _applyPowerUp(p.type);
        }
        return true;
      }
      return false;
    });

    if (dangerHit) {
      _triggerShake(9.0);
      lives = 0;
      _checkHighScore();
      gameState = GameState.gameOver;
      balls.clear();
      ballTrails.clear();
      activePowerUps.clear();
      laserBolts.clear();
      explosions.clear();
      particles.clear();
      floatingTexts.clear();
    }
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
        if (!_slowBallActive) {
          for (final Ball b in balls) {
            b.dx *= _slowBallFactor;
            b.dy *= _slowBallFactor;
          }
        }
        _slowBallActive = true;
        _slowBallTimer  = _slowBallDuration;

      case PowerUpType.growBall:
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

      case PowerUpType.laser:
        _laserArmed = true;
        _laserTimer = _laserArmedDuration;

      case PowerUpType.fireball:
        _fireballActive = true;
        _fireballTimer  = _fireballDuration;

      case PowerUpType.bombBall:
        _bombBallActive = true;
        _bombBallTimer  = _bombBallDuration;

      case PowerUpType.danger:
        break; // handled in _collectPowerUps before reaching here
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
      balls.clear();
      ballTrails.clear();
      activePowerUps.clear();
      laserBolts.clear();
      explosions.clear();
      particles.clear();
      floatingTexts.clear();
    }
  }

  // ── Ball out of bounds ─────────────────────────────────────────────────────

  void _handleBallsOutOfBounds() {
    if (gameState != GameState.playing) return;

    for (int i = balls.length - 1; i >= 0; i--) {
      if (balls[i].y >= _screenSize.height + balls[i].radius) {
        balls.removeAt(i);
        ballTrails.removeAt(i);
      }
    }

    if (balls.isNotEmpty) return;

    lives--;
    _triggerShake(5.5);
    activePowerUps.clear();
    laserBolts.clear();
    explosions.clear();
    particles.clear();
    floatingTexts.clear();

    if (lives > 0) {
      _clearTemporaryEffects();
      _resetToBall();
      _applyLevelSpeed();
      gameState = GameState.ready;
    } else {
      _checkHighScore();
      gameState = GameState.gameOver;
    }
  }

  // ── Particles ──────────────────────────────────────────────────────────────

  // Maps each power-up type to its particle burst colour.
  static Color _powerUpParticleColor(PowerUpType t) => switch (t) {
    PowerUpType.growPaddle   => const Color(0xFF3BFF8E),
    PowerUpType.shrinkPaddle => const Color(0xFFFF3B6B),
    PowerUpType.multiBall    => const Color(0xFF7B6BFF),
    PowerUpType.slowBall     => const Color(0xFF3BD1FF),
    PowerUpType.growBall     => const Color(0xFF3BFF8E),
    PowerUpType.shrinkBall   => const Color(0xFFFF8E3B),
    PowerUpType.extraLife    => const Color(0xFFFF3B6B),
    PowerUpType.laser        => const Color(0xFF3BD1FF),
    PowerUpType.fireball     => const Color(0xFFFF8E3B),
    PowerUpType.bombBall     => const Color(0xFFFFD23B),
    PowerUpType.danger       => const Color(0xFFFF3B6B),
  };

  void spawnParticles(double x, double y, Color color, int count) {
    if (particles.length >= _maxParticles) return;

    // Clamp count so we never push past the cap in one burst.
    final int actual = count.clamp(0, _maxParticles - particles.length);

    for (int i = 0; i < actual; i++) {
      final double angle = _rng.nextDouble() * 2 * pi;
      final double speed = 60 + _rng.nextDouble() * 220;
      particles.add(Particle(
        x:     x,
        y:     y,
        dx:    cos(angle) * speed,
        dy:    sin(angle) * speed,
        color: color,
        size:  3 + _rng.nextDouble() * 3,
      ));
    }
  }

  void _updateParticles(double dt) {
    particles.removeWhere((Particle p) {
      p.x  += p.dx * dt;
      p.y  += p.dy * dt;
      p.dy += _particleGravity * dt; // gravity pulls down
      p.life -= _particleDecay * dt;
      return p.life <= 0;
    });
  }

  // ── Trail ──────────────────────────────────────────────────────────────────

  void _updateTrails() {
    for (int i = 0; i < balls.length; i++) {
      if (i >= ballTrails.length) break;
      final List<Offset> trail = ballTrails[i];
      trail.add(Offset(balls[i].x, balls[i].y));
      if (trail.length > _maxTrailLength) trail.removeAt(0);
    }
  }
}
