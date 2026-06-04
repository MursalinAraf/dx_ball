/// Holds all game state and advances it each frame.
///
/// Right now the only state is [frameCount], which proves the loop is running.
/// Ball, paddle, bricks, score, and lives will be added here in PR #2+.
class GameEngine {
  /// Total number of frames rendered since the game started.
  int frameCount = 0;

  /// Advance game state by [dt] (time since the last frame).
  ///
  /// Called once per vsync tick from GameScreen.
  void update(Duration dt) {
    frameCount++;
  }
}
