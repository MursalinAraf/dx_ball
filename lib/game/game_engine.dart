import 'dart:math';
import 'dart:ui';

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

  /// Top-left corner of the brick on the canvas (pixels).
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

  // Brick grid layout.
  // Width is computed from the game area width in buildBrickGrid() so the
  // grid scales naturally on any phone while staying proportional on web
  // (where the game area is already capped at 450 px by GameScreen).
  static const int _brickColumns = 7;
  static const int _brickRows = 5;
  static const double _brickHeight = 14;
  static const double _brickGap = 5;
  static const double _brickGridTopMargin = 80; // from top of game area

  // Row colours, top → bottom
  static const List<Color> _rowColors = [
    Color(0xFFFF3B6B), // row 0 — red-pink
    Color(0xFFFF8E3B), // row 1 — orange
    Color(0xFFFFD23B), // row 2 — yellow
    Color(0xFF3BFF8E), // row 3 — green
    Color(0xFF3BD1FF), // row 4 — cyan
  ];

  // ── State ──────────────────────────────────────────────────────────────────

  final Paddle paddle = Paddle(width: _paddleWidth, height: _paddleHeight);
  final Ball ball = Ball(radius: _ballRadius);

  /// Ball positions from previous frames, oldest first (for motion trail).
  final List<Offset> ballTrail = [];

  /// All bricks in the grid. Dead bricks stay in the list; painter skips them.
  final List<Brick> bricks = [];

  /// Player score — increases by 10 per brick broken.
  int score = 0;

  bool isLaunched = false;

  Size _screenSize = Size.zero;
  bool _isInitialized = false;

  int frameCount = 0;

  // ── Screen size ────────────────────────────────────────────────────────────

  /// Called every build from [GameScreen].
  ///
  /// Object positions are initialised only on the first real size.
  /// The brick grid is rebuilt whenever the size changes so the layout
  /// stays correct after rotation or a web-window resize.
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

  void _parkBallAbovePaddle() {
    ball.x = paddle.centerX;
    ball.y = paddle.topEdge - ball.radius - 4;
  }

  // ── Brick grid ─────────────────────────────────────────────────────────────

  /// Builds (or rebuilds) the brick grid, horizontally centred in the game area.
  ///
  /// Brick width = (gameWidth × 0.92 − (cols − 1) × gap) / cols
  /// The 0.92 factor leaves ~4 % breathing room on each side.
  /// Total grid width = cols × brickWidth + (cols − 1) × gap.
  /// startX = (gameWidth − totalGridWidth) / 2  → equal margins.
  void buildBrickGrid() {
    bricks.clear();

    final double gameWidth = _screenSize.width;

    // Brick width proportional to game area — consistent look on all devices.
    final double brickWidth =
        (gameWidth * 0.92 - (_brickColumns - 1) * _brickGap) / _brickColumns;

    final double totalGridWidth =
        _brickColumns * brickWidth + (_brickColumns - 1) * _brickGap;

    final double gridLeftEdge = (gameWidth - totalGridWidth) / 2;

    for (int row = 0; row < _brickRows; row++) {
      for (int col = 0; col < _brickColumns; col++) {
        final double brickX = gridLeftEdge + col * (brickWidth + _brickGap);
        final double brickY =
            _brickGridTopMargin + row * (_brickHeight + _brickGap);

        bricks.add(Brick(
          x: brickX,
          y: brickY,
          width: brickWidth,
          height: _brickHeight,
          color: _rowColors[row],
        ));
      }
    }
  }

  // ── Input ──────────────────────────────────────────────────────────────────

  void updatePaddlePosition(double fingerX) {
    final double desiredLeftEdge = fingerX - paddle.width / 2;
    final double maxLeftEdge = _screenSize.width - paddle.width;
    paddle.leftEdge = desiredLeftEdge.clamp(0.0, maxLeftEdge);
  }

  void launch() {
    if (!isLaunched) isLaunched = true;
  }

  // ── Game loop ──────────────────────────────────────────────────────────────

  void update(Duration deltaTime) {
    frameCount++;

    if (!isLaunched) {
      _parkBallAbovePaddle();
      return;
    }

    final double dtSeconds = deltaTime.inMicroseconds / 1e6;

    _moveBall(dtSeconds);
    _bounceOffWalls();
    _handlePaddleCollision();
    _handleBrickCollisions();
    _handleBallOutOfBounds();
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

  /// AABB brick collision — stops after the first brick hit per frame.
  void _handleBrickCollisions() {
    final double r = ball.radius;

    for (final Brick brick in bricks) {
      if (!brick.isAlive) continue;

      // Expanded AABB: treat the brick as if it were inflated by the ball radius
      // so we can do a simple point-in-rect test against the ball's center.
      final bool withinExpandedX =
          ball.x >= brick.x - r && ball.x <= brick.x + brick.width + r;
      final bool withinExpandedY =
          ball.y >= brick.y - r && ball.y <= brick.y + brick.height + r;

      if (!withinExpandedX || !withinExpandedY) continue;

      // Determine which face was hit by comparing how far the ball center
      // overlaps each edge. Shallowest overlap = the face we came through.
      final double overlapLeft = (ball.x - (brick.x - r)).abs();
      final double overlapRight = ((brick.x + brick.width + r) - ball.x).abs();
      final double overlapTop = (ball.y - (brick.y - r)).abs();
      final double overlapBottom = ((brick.y + brick.height + r) - ball.y).abs();

      final double minHorizontalOverlap = min(overlapLeft, overlapRight);
      final double minVerticalOverlap = min(overlapTop, overlapBottom);

      if (minVerticalOverlap < minHorizontalOverlap) {
        // Ball came through the top or bottom face.
        ball.dy = -ball.dy;
      } else {
        // Ball came through the left or right face.
        ball.dx = -ball.dx;
      }

      brick.isAlive = false;
      score += 10;

      // Only one brick collision per frame prevents the ball from
      // tunnelling through adjacent bricks in a single step.
      break;
    }
  }

  void _handleBallOutOfBounds() {
    if (ball.y - ball.radius > _screenSize.height) {
      isLaunched = false;
      ballTrail.clear();
      _parkBallAbovePaddle();
      ball.dx = _initialBallDx;
      ball.dy = _initialBallDy;
    }
  }

  void _updateTrail() {
    ballTrail.add(Offset(ball.x, ball.y));
    if (ballTrail.length > _maxTrailLength) {
      ballTrail.removeAt(0);
    }
  }
}
