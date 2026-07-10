import 'package:shared_preferences/shared_preferences.dart';

/// Persists and retrieves the player's best scores using SharedPreferences.
///
/// Isolated from game logic — no game types imported here.
class HighScoreService {
  static const String _keyHighScore = 'high_score';
  static const String _keyHighLevel = 'high_level';

  /// Returns the saved high score, or 0 if none exists yet.
  Future<int> getHighScore() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      return prefs.getInt(_keyHighScore) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Writes [score] only when it beats the current saved value.
  Future<void> saveHighScore(int score) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if (score > (prefs.getInt(_keyHighScore) ?? 0)) {
        await prefs.setInt(_keyHighScore, score);
      }
    } catch (_) {
      // Plugin unavailable on this platform — scores are session-only.
    }
  }

  /// Returns the saved highest level reached, or 1 if none exists yet.
  Future<int> getHighLevel() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      return prefs.getInt(_keyHighLevel) ?? 1;
    } catch (_) {
      return 1;
    }
  }

  /// Writes [level] only when it beats the current saved value.
  Future<void> saveHighLevel(int level) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if (level > (prefs.getInt(_keyHighLevel) ?? 1)) {
        await prefs.setInt(_keyHighLevel, level);
      }
    } catch (_) {
      // Plugin unavailable on this platform — level is session-only.
    }
  }
}
