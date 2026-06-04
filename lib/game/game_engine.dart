import 'dart:math';
import 'dart:ui';

// ─── Paddle ───────────────────────────────────────────────────────────────────

/// A rectangular bar the player slides left and right to deflect the ball.
class Paddle {
  Paddle({required this.width, required this.height});

  /// Left edge of the paddle on the canvas (pixels).
  double leftEdge = 0;

  /// Top edge of the paddle on the canvas (pixels).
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

  /// Velocity in pixels per second. Negative dy means moving upward.
  double dx = 0;
  double dy = 0;
}

// ─── GameEngine ───────────────────────────────────────────────────────────────

/// Holds all game state and advances it one frame at a time.
///
/// Intentionally widget-unaware — only raw numbers and [Size].
/// [GameScreen] feeds it time and input; [GamePainter] reads its state.
class GameEngine {
  // ── Constants ──────────────────────────────────────────────────────────────

  static const double _paddleWidth = 100;
  static const double _paddleHeight = 14;
  static const double _paddleBottomMargin = 60;

  static const double _ballRadius = 7;

  // Initial launch velocity (pixels / second).
  static const double _initialBallDx = 180.0;
  static const double _initialBallDy = -320.0;

  // Maximum number of historical positions kept for the motion trail.
  static const int _maxTrailLength = 6;

  // ── State ──────────────────────────────────────────────────────────────────

  final Paddle paddle = Paddle(width: _paddleWidth, height: _paddleHeight);
  final Ball ball = Ball(radius: _ballRadius);

  /// Positions of the ball from previous frames, oldest first.
  /// [GamePainter] reads this to draw the motion trail.
  final List<Offset> ballTrail = [];

  /// Whether the ball is moving. Starts false; set to true by [launch].
  bool isLaunched = false;

  Size _screenSize = Size.zero;
  bool _isInitialized = false;

  int frameCount = 0;

  // ── Screen size ────────────────────────────────────────────────────────────

  /// Called every build from [GameScreen] via MediaQuery.
  /// Initialises object positions the first time a real size is available.
  void setScreenSize(Size screenSize) {
    _screenSize = screenSize;

    if (!_isInitialized && screenSize != Size.zero) {
      _isInitialized = true;
      _placeObjectsAtStartPositions();
    }
  }

  void _placeObjectsAtStartPositions() {
    // Paddle: centered horizontally, near the bottom.
    paddle.leftEdge = (_screenSize.width - paddle.width) / 2;
    paddle.topEdge =
        _screenSize.height - paddle.height - _paddleBottomMargin;

    // Ball: just above the paddle center, ready to launch.
    _parkBallAbovePaddle();
    ball.dx = _initialBallDx;
    ball.dy = _initialBallDy;
  }

  /// Snaps the ball to its resting spot above the paddle center.
  void _parkBallAbovePaddle() {
    ball.x = paddle.centerX;
    ball.y = paddle.topEdge - ball.radius - 4; // 4 px breathing gap
  }

  // ── Input ──────────────────────────────────────────────────────────────────

  /// Slides the paddle so its center follows [fingerX], clamped to screen.
  void updatePaddlePosition(double fingerX) {
    final double desiredLeftEdge = fingerX - paddle.width / 2;
    final double maxLeftEdge = _screenSize.width - paddle.width;
    paddle.leftEdge = desiredLeftEdge.clamp(0.0, maxLeftEdge);
  }

  /// Starts the ball moving on the first tap or drag.
  void launch() {
    if (!isLaunched) {
      isLaunched = true;
    }
  }

  // ── Game loop ──────────────────────────────────────────────────────────────

  /// Advance all game state by [deltaTime].
  /// Called once per vsync tick from [GameScreen._onTick].
  void update(Duration deltaTime) {
    frameCount++;

    if (!isLaunched) {
      // Keep the ball glued above the paddle until the player taps.
      _parkBallAbovePaddle();
      return;
    }

    // Convert microseconds to a seconds scalar for velocity math.
    final double dtSeconds = deltaTime.inMicroseconds / 1e6;

    _moveBall(dtSeconds);
    _bounceOffWalls();
    _handlePaddleCollision();
    _handleBallOutOfBounds();
    _updateTrail();
  }

  // ── Physics helpers ────────────────────────────────────────────────────────

  void _moveBall(double dtSeconds) {
    ball.x += ball.dx * dtSeconds;
    ball.y += ball.dy * dtSeconds;
  }

  void _bounceOffWalls() {
    // Left wall
    if (ball.x - ball.radius <= 0) {
      ball.x = ball.radius; // prevent sticking inside the wall
      ball.dx = ball.dx.abs(); // always send rightward
    }

    // Right wall
    if (ball.x + ball.radius >= _screenSize.width) {
      ball.x = _screenSize.width - ball.radius;
      ball.dx = -ball.dx.abs(); // always send leftward
    }

    // Top wall
    if (ball.y - ball.radius <= 0) {
      ball.y = ball.radius;
      ball.dy = ball.dy.abs(); // always send downward
    }
  }

  void _handlePaddleCollision() {
    // Only check when the ball is heading downward toward the paddle.
    if (ball.dy <= 0) return;

    final bool ballIsAbovePaddleTop =
        ball.y + ball.radius >= paddle.topEdge;
    final bool ballIsWithinPaddleWidth =
        ball.x >= paddle.leftEdge && ball.x <= paddle.leftEdge + paddle.width;
    final bool ballHasNotPassedPaddle =
        ball.y - ball.radius <= paddle.topEdge + paddle.height;

    if (ballIsAbovePaddleTop && ballIsWithinPaddleWidth && ballHasNotPassedPaddle) {
      // Snap the ball just above the paddle to prevent tunnelling.
      ball.y = paddle.topEdge - ball.radius;

      // Angle variation: -1.0 (far left hit) → 0.0 (center) → +1.0 (far right).
      final double hitOffset =
          ((ball.x - paddle.leftEdge) / paddle.width) * 2 - 1;

      // Keep the same overall speed but redistribute between dx and dy.
      final double currentSpeed = sqrt(ball.dx * ball.dx + ball.dy * ball.dy);

      // Horizontal component scales with hit offset (max 75% of total speed).
      ball.dx = currentSpeed * hitOffset * 0.75;

      // Vertical is whatever is left, always upward (negative).
      ball.dy = -sqrt(max(0, currentSpeed * currentSpeed - ball.dx * ball.dx));
    }
  }

  /// Resets the ball to its start position when it falls below the screen.
  void _handleBallOutOfBounds() {
    if (ball.y - ball.radius > _screenSize.height) {
      isLaunched = false;
      ballTrail.clear();
      _parkBallAbovePaddle();
      ball.dx = _initialBallDx;
      ball.dy = _initialBallDy;
    }
  }

  /// Appends the current ball center to the trail; trims to [_maxTrailLength].
  void _updateTrail() {
    ballTrail.add(Offset(ball.x, ball.y));
    if (ballTrail.length > _maxTrailLength) {
      ballTrail.removeAt(0); // drop the oldest position
    }
  }
}
