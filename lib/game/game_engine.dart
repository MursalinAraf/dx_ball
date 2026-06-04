import 'dart:ui';

// ─── Paddle ──────────────────────────────────────────────────────────────────

/// A rectangular bar the player slides left and right to deflect the ball.
class Paddle {
  Paddle({required this.width, required this.height});

  /// Left edge of the paddle on the canvas (pixels).
  double leftEdge = 0;

  /// Top edge of the paddle on the canvas (pixels).
  double topEdge = 0;

  final double width;
  final double height;
}

// ─── GameEngine ───────────────────────────────────────────────────────────────

/// Holds all game state and advances it one frame at a time.
///
/// The engine is intentionally unaware of Flutter widgets — it only deals with
/// raw numbers and [Size]. [GameScreen] feeds it time and input; [GamePainter]
/// reads its state to draw.
class GameEngine {
  // Paddle dimensions (pixels). Tweak here to change the feel.
  static const double _paddleWidth = 100;
  static const double _paddleHeight = 14;

  // How far the paddle sits above the bottom of the screen.
  static const double _paddleBottomMargin = 60;

  final Paddle paddle = Paddle(width: _paddleWidth, height: _paddleHeight);

  /// Canvas dimensions — set once by [setScreenSize] before the first frame.
  Size _screenSize = Size.zero;

  /// Guard so we only place the paddle at its starting position once.
  bool _isInitialized = false;

  /// Total frames rendered — used for the debug overlay in [GamePainter].
  int frameCount = 0;

  // ── Screen size ────────────────────────────────────────────────────────────

  /// Must be called from [GameScreen] before the first update.
  ///
  /// Placing this in [GameScreen.build] (via MediaQuery) is the cleanest spot:
  /// the size is guaranteed to be available and the call is cheap to repeat.
  void setScreenSize(Size screenSize) {
    _screenSize = screenSize;

    if (!_isInitialized && screenSize != Size.zero) {
      _isInitialized = true;
      _placePaddleAtStartPosition();
    }
  }

  /// Centers the paddle horizontally and parks it near the bottom.
  void _placePaddleAtStartPosition() {
    paddle.leftEdge = (_screenSize.width - paddle.width) / 2;
    paddle.topEdge = _screenSize.height - paddle.height - _paddleBottomMargin;
  }

  // ── Input ──────────────────────────────────────────────────────────────────

  /// Slides the paddle so its center follows [fingerX].
  ///
  /// The result is clamped so the paddle never pokes outside the screen edges.
  void updatePaddlePosition(double fingerX) {
    final double desiredLeftEdge = fingerX - paddle.width / 2;
    final double maxLeftEdge = _screenSize.width - paddle.width;
    paddle.leftEdge = desiredLeftEdge.clamp(0.0, maxLeftEdge);
  }

  // ── Game loop ──────────────────────────────────────────────────────────────

  /// Advance all game state by [deltaTime].
  ///
  /// Called once per vsync tick from [GameScreen._onTick].
  void update(Duration deltaTime) {
    frameCount++;
    // Ball movement, collision detection, etc. will go here in PR #3+.
  }
}
