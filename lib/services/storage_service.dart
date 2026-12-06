import 'dart:convert';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';
import '../models/session_model.dart';
import '../models/trial_model.dart';
import '../theme/stroop_colors.dart';

class StorageService {
  static const String _userKey = 'cogni_user_data';
  static const String _sessionsKey = 'cogni_sessions_data';
  static const String _isOfflineModeKey = 'cogni_offline_mode';
  static const String _unlockedLevelKey = 'cogni_highest_unlocked_level';

  // Memory Matrix Keys
  static const String _matrixUnlockedLevelKey = 'cogni_matrix_highest_unlocked_level';
  static const String _matrixSessionsKey = 'cogni_matrix_sessions_data';

  // Speed Tap Keys
  static const String _speedTapUnlockedLevelKey = 'cogni_speed_tap_highest_unlocked_level';
  static const String _speedTapSessionsKey = 'cogni_speed_tap_sessions_data';

  // Focus Radar Keys
  static const String _radarUnlockedLevelKey = 'cogni_radar_highest_unlocked_level';
  static const String _radarSessionsKey = 'cogni_radar_sessions_data';

  // Logic Flow Keys
  static const String _logicUnlockedLevelKey = 'cogni_logic_highest_unlocked_level';
  static const String _logicSessionsKey = 'cogni_logic_sessions_data';

  static SharedPreferences? _prefs;

  static Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  static SharedPreferences get prefs {
    if (_prefs == null) {
      throw StateError('StorageService must be initialized before use.');
    }
    return _prefs!;
  }

  // --- User Operations ---
  static UserModel? getUser() {
    final raw = prefs.getString(_userKey);
    if (raw == null) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return UserModel.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveUser(UserModel user) async {
    await prefs.setString(_userKey, jsonEncode(user.toJson()));
  }

  static Future<void> clearUser() async {
    await prefs.remove(_userKey);
  }

  // --- Stroop: 15 Levels & Progression Operations ---
  static int getHighestUnlockedLevel() {
    final saved = prefs.getInt(_unlockedLevelKey);
    if (saved != null) return saved.clamp(1, 15);
    final user = getUser();
    return (user?.level ?? 1).clamp(1, 15);
  }

  static Future<void> unlockLevel(int level) async {
    final current = getHighestUnlockedLevel();
    final newLevel = max(current, level).clamp(1, 15);
    await prefs.setInt(_unlockedLevelKey, newLevel);

    final user = getUser();
    if (user != null && user.level < newLevel) {
      await saveUser(user.copyWith(level: newLevel));
    }
  }

  static int getBestScoreForLevel(int level) {
    final sessions = getSessions();
    final levelSessions = sessions.where((s) => s.levelBefore == level).toList();
    if (levelSessions.isEmpty) return 0;
    return levelSessions.map((s) => s.score).reduce(max);
  }

  static bool isLevelCompleted(int level) {
    if (level < getHighestUnlockedLevel()) return true;
    return getBestScoreForLevel(level) >= 60;
  }

  // --- Memory Matrix: 15 Levels & Progression Operations ---
  static int getMatrixHighestUnlockedLevel() {
    final saved = prefs.getInt(_matrixUnlockedLevelKey);
    if (saved != null) return saved.clamp(1, 15);
    return 1;
  }

  static Future<void> unlockMatrixLevel(int level) async {
    final current = getMatrixHighestUnlockedLevel();
    final newLevel = max(current, level).clamp(1, 15);
    await prefs.setInt(_matrixUnlockedLevelKey, newLevel);
  }

  static int getMatrixBestScoreForLevel(int level) {
    final sessions = getMatrixSessions();
    final levelSessions = sessions.where((s) => s.levelBefore == level).toList();
    if (levelSessions.isEmpty) return 0;
    return levelSessions.map((s) => s.score).reduce(max);
  }

  static bool isMatrixLevelCompleted(int level) {
    if (level < getMatrixHighestUnlockedLevel()) return true;
    return getMatrixBestScoreForLevel(level) >= 60;
  }

  static List<SessionModel> getMatrixSessions() {
    final raw = prefs.getString(_matrixSessionsKey);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final sessions = list
          .map((item) => SessionModel.fromJson(item as Map<String, dynamic>))
          .toList();
      sessions.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return sessions;
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveMatrixSession(SessionModel session) async {
    final sessions = getMatrixSessions();
    sessions.insert(0, session);
    final capped = sessions.take(50).toList();
    final jsonList = capped.map((s) => s.toJson()).toList();
    await prefs.setString(_matrixSessionsKey, jsonEncode(jsonList));

    if (session.levelChange > 0) {
      await unlockMatrixLevel(session.levelAfter);
    }
  }

  // --- Speed Tap Operations ---
  static int getSpeedTapHighestUnlockedLevel() {
    return prefs.getInt(_speedTapUnlockedLevelKey) ?? 1;
  }

  static Future<void> unlockSpeedTapLevel(int level) async {
    final current = getSpeedTapHighestUnlockedLevel();
    if (level > current) {
      await prefs.setInt(_speedTapUnlockedLevelKey, level.clamp(1, 15));
    }
  }

  static int getSpeedTapBestScoreForLevel(int level) {
    final sessions = getSpeedTapSessions();
    final matching = sessions.where((s) => s.levelBefore == level).toList();
    if (matching.isEmpty) return 0;
    return matching.map((s) => s.score).reduce(max);
  }

  static bool isSpeedTapLevelCompleted(int level) {
    if (level < getSpeedTapHighestUnlockedLevel()) return true;
    return getSpeedTapBestScoreForLevel(level) >= 60;
  }

  static List<SessionModel> getSpeedTapSessions() {
    final raw = prefs.getString(_speedTapSessionsKey);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final sessions = list
          .map((item) => SessionModel.fromJson(item as Map<String, dynamic>))
          .toList();
      sessions.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return sessions;
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveSpeedTapSession(SessionModel session) async {
    final sessions = getSpeedTapSessions();
    sessions.insert(0, session);
    final capped = sessions.take(50).toList();
    final jsonList = capped.map((s) => s.toJson()).toList();
    await prefs.setString(_speedTapSessionsKey, jsonEncode(jsonList));

    if (session.levelChange > 0) {
      await unlockSpeedTapLevel(session.levelAfter);
    }
  }

  // --- Focus Radar Operations ---
  static int getRadarHighestUnlockedLevel() {
    return prefs.getInt(_radarUnlockedLevelKey) ?? 1;
  }

  static Future<void> unlockRadarLevel(int level) async {
    final current = getRadarHighestUnlockedLevel();
    if (level > current) {
      await prefs.setInt(_radarUnlockedLevelKey, level.clamp(1, 15));
    }
  }

  static int getRadarBestScoreForLevel(int level) {
    final sessions = getRadarSessions();
    final matching = sessions.where((s) => s.levelBefore == level).toList();
    if (matching.isEmpty) return 0;
    return matching.map((s) => s.score).reduce(max);
  }

  static bool isRadarLevelCompleted(int level) {
    if (level < getRadarHighestUnlockedLevel()) return true;
    return getRadarBestScoreForLevel(level) >= 60;
  }

  static List<SessionModel> getRadarSessions() {
    final raw = prefs.getString(_radarSessionsKey);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final sessions = list
          .map((item) => SessionModel.fromJson(item as Map<String, dynamic>))
          .toList();
      sessions.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return sessions;
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveRadarSession(SessionModel session) async {
    final sessions = getRadarSessions();
    sessions.insert(0, session);
    final capped = sessions.take(50).toList();
    final jsonList = capped.map((s) => s.toJson()).toList();
    await prefs.setString(_radarSessionsKey, jsonEncode(jsonList));

    if (session.levelChange > 0) {
      await unlockRadarLevel(session.levelAfter);
    }
  }

  // --- Logic Flow: 15 Levels & Progression Operations ---
  static int getLogicHighestUnlockedLevel() {
    final saved = prefs.getInt(_logicUnlockedLevelKey);
    return (saved != null && saved >= 1) ? saved : 1;
  }

  static Future<void> unlockLogicLevel(int level) async {
    final current = getLogicHighestUnlockedLevel();
    if (level > current) {
      await prefs.setInt(_logicUnlockedLevelKey, level.clamp(1, 15));
    }
  }

  static int getLogicBestScoreForLevel(int level) {
    final sessions = getLogicSessions();
    final matching = sessions.where((s) => s.levelBefore == level).toList();
    if (matching.isEmpty) return 0;
    return matching.map((s) => s.score).reduce(max);
  }

  static bool isLogicLevelCompleted(int level) {
    if (level < getLogicHighestUnlockedLevel()) return true;
    return getLogicBestScoreForLevel(level) >= 60;
  }

  static List<SessionModel> getLogicSessions() {
    final raw = prefs.getString(_logicSessionsKey);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final sessions = list
          .map((item) => SessionModel.fromJson(item as Map<String, dynamic>))
          .toList();
      sessions.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return sessions;
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveLogicSession(SessionModel session) async {
    final sessions = getLogicSessions();
    sessions.insert(0, session);
    final capped = sessions.take(50).toList();
    final jsonList = capped.map((s) => s.toJson()).toList();
    await prefs.setString(_logicSessionsKey, jsonEncode(jsonList));

    if (session.levelChange > 0) {
      await unlockLogicLevel(session.levelAfter);
    }
  }

  // --- Stroop Sessions Operations ---
  static List<SessionModel> getSessions() {
    final raw = prefs.getString(_sessionsKey);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final sessions = list
          .map((item) => SessionModel.fromJson(item as Map<String, dynamic>))
          .toList();
      // Sorted by createdAt descending (most recent first)
      sessions.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return sessions;
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveSession(SessionModel session) async {
    final sessions = getSessions();
    // Add to beginning
    sessions.insert(0, session);
    // Limit to 50 sessions per spec
    final capped = sessions.take(50).toList();
    final jsonList = capped.map((s) => s.toJson()).toList();
    await prefs.setString(_sessionsKey, jsonEncode(jsonList));

    // Also update user's lastSessionAt and level
    final user = getUser();
    if (user != null) {
      final updatedUser = user.copyWith(
        level: session.levelAfter,
        lastSessionAt: session.createdAt,
      );
      await saveUser(updatedUser);
    }
  }

  // --- Export Data ---
  static String exportAllData() {
    final user = getUser();
    final sessions = getSessions();
    final matrixSessions = getMatrixSessions();
    final speedTapSessions = getSpeedTapSessions();
    final radarSessions = getRadarSessions();
    final logicSessions = getLogicSessions();
    final exportMap = {
      'exportedAt': DateTime.now().toIso8601String(),
      'app': 'Cogni - Short focus games',
      'version': '1.0.0',
      'user': user?.toJson(),
      'highestUnlockedLevel': getHighestUnlockedLevel(),
      'matrixHighestUnlockedLevel': getMatrixHighestUnlockedLevel(),
      'speedTapHighestUnlockedLevel': getSpeedTapHighestUnlockedLevel(),
      'radarHighestUnlockedLevel': getRadarHighestUnlockedLevel(),
      'logicHighestUnlockedLevel': getLogicHighestUnlockedLevel(),
      'sessionsCount': sessions.length,
      'matrixSessionsCount': matrixSessions.length,
      'speedTapSessionsCount': speedTapSessions.length,
      'radarSessionsCount': radarSessions.length,
      'logicSessionsCount': logicSessions.length,
      'sessions': sessions.map((s) => s.toJson()).toList(),
      'matrixSessions': matrixSessions.map((s) => s.toJson()).toList(),
      'speedTapSessions': speedTapSessions.map((s) => s.toJson()).toList(),
      'radarSessions': radarSessions.map((s) => s.toJson()).toList(),
      'logicSessions': logicSessions.map((s) => s.toJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(exportMap);
  }

  // --- Delete Account & All Data ---
  static Future<void> deleteAllData() async {
    await prefs.remove(_userKey);
    await prefs.remove(_sessionsKey);
    await prefs.remove(_matrixSessionsKey);
    await prefs.remove(_speedTapSessionsKey);
    await prefs.remove(_radarSessionsKey);
    await prefs.remove(_logicSessionsKey);
    await prefs.remove(_isOfflineModeKey);
    await prefs.remove(_unlockedLevelKey);
    await prefs.remove(_matrixUnlockedLevelKey);
    await prefs.remove(_speedTapUnlockedLevelKey);
    await prefs.remove(_radarUnlockedLevelKey);
    await prefs.remove(_logicUnlockedLevelKey);
  }

  // --- Offline Flag Simulation ---
  static bool isOfflineMode() {
    return prefs.getBool(_isOfflineModeKey) ?? false;
  }

  static Future<void> setOfflineMode(bool offline) async {
    await prefs.setBool(_isOfflineModeKey, offline);
  }

  /// Populates realistic progressive psychometric sessions across all 5 cognitive games
  /// reflecting non-linear exponential RT decay and adaptive mastery growth for analytics demo/testing.
  static Future<void> seedVivaDemoSessions() async {
    final now = DateTime.now();
    final rng = Random(42);
    final items = StroopItem.values;

    List<TrialModel> buildDemoTrials(int baseRt, int accuracyPct) {
      return List.generate(20, (idx) {
        final tNum = idx + 1;
        final w = items[idx % items.length];
        final ink = items[(idx + (idx % 3 == 0 ? 0 : 1)) % items.length];
        final isCorrect = ((idx * 17 + accuracyPct) % 100) < accuracyPct;
        // Intra-session non-linear warmup dip then mild late-trial fatigue rise
        final uCurve = 45 * pow((idx - 8) / 10.0, 2);
        final rt = (baseRt + uCurve + rng.nextInt(55) - 25).round().clamp(260, 1450);
        return TrialModel(
          trialNumber: tNum,
          isPractice: false,
          word: w,
          inkColor: ink,
          selectedColor: isCorrect ? ink : items[(ink.index + 1) % items.length],
          reactionTimeMs: rt,
          isCorrect: isCorrect,
          isTimeout: false,
        );
      });
    }

    Future<void> seedGame(
      String key,
      String unlockKey,
      String gameName,
      int count,
      int startRt,
      int asymptoteRt,
      double startScore,
    ) async {
      final list = <SessionModel>[];
      int lvl = 1;
      for (int i = 0; i < count; i++) {
        // Exponential RT decay: RT(i) = asym + (start - asym) * exp(-0.28 * i)
        final rt = (asymptoteRt + (startRt - asymptoteRt) * exp(-0.28 * i) + (rng.nextDouble() * 18 - 9))
            .round()
            .clamp(280, 1250);
        // Sigmoidal / saturating learning curve for score & accuracy
        final progress = 1.0 - exp(-0.24 * i);
        final score = (startScore + (93.0 - startScore) * progress + (rng.nextDouble() * 4 - 2))
            .round()
            .clamp(40, 99);
        final acc = (64 + 31 * progress + (rng.nextDouble() * 4 - 2)).round().clamp(50, 100);
        final spd = (100.0 * 750.0 / rt).round().clamp(35, 99);
        final lvlBefore = lvl;
        final lvlChange = (score >= 78 && lvl < 15 && i % 2 == 1) ? 1 : 0;
        final lvlAfter = (lvlBefore + lvlChange).clamp(1, 15);
        lvl = lvlAfter;

        // Spread demo sessions cleanly across all 7 recent days (6 days ago -> Today)
        final dayOffset = count <= 1 ? 0 : (((count - 1 - i) * 6) / (count - 1)).round();
        final sessionTime = now.subtract(Duration(days: dayOffset, hours: (i % 2) * 3));

        list.add(
          SessionModel(
            id: 'demo_${gameName.toLowerCase().replaceAll(' ', '_')}_$i',
            userId: getUser()?.uid ?? 'demo_user',
            gameName: gameName,
            score: score,
            speed: spd,
            accuracy: acc,
            medianRT: rt,
            levelBefore: lvlBefore,
            levelAfter: lvlAfter,
            levelChange: lvlChange,
            totalTrials: 20,
            scoredTrials: 20,
            correctTrials: (20 * acc / 100).round().clamp(1, 20),
            timeouts: acc < 70 ? 2 : 0,
            createdAt: sessionTime,
            trials: gameName == 'Colour Stroop' ? buildDemoTrials(rt, acc) : const [],
          ),
        );
      }
      final sorted = list.reversed.toList();
      await prefs.setString(key, jsonEncode(sorted.map((s) => s.toJson()).toList()));
      await prefs.setInt(unlockKey, lvl);
    }

    await seedGame(_sessionsKey, _unlockedLevelKey, 'Colour Stroop', 10, 820, 420, 52);
    await seedGame(_matrixSessionsKey, _matrixUnlockedLevelKey, 'Memory Matrix', 7, 890, 480, 56);
    await seedGame(_speedTapSessionsKey, _speedTapUnlockedLevelKey, 'Speed Tap', 8, 690, 390, 58);
    await seedGame(_radarSessionsKey, _radarUnlockedLevelKey, 'Focus Radar', 6, 860, 510, 54);
    await seedGame(_logicSessionsKey, _logicUnlockedLevelKey, 'Logic Flow', 7, 940, 530, 50);
  }
}
