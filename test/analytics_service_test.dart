import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cogni_app/services/analytics_service.dart';
import 'package:cogni_app/services/storage_service.dart';
import 'package:cogni_app/models/session_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Non-Linear Cognitive Analytics Tests', () {
    test('Quadratic learning curve accurately fits non-linear progress with forecast', () {
      // Non-linear decelerating mastery gain
      final scores = [48.0, 60.0, 70.0, 77.5, 83.0, 87.0, 89.5, 91.0];
      final fit = AnalyticsService.fitQuadraticLearningCurve(scores);

      expect(fit.rSquared, greaterThan(0.96));
      expect(fit.curveSpots.length, 26);
      expect(fit.forecastSpots.length, 3);
      expect(fit.equation, contains('n²'));
    });

    test('Exponential RT decay curve converges on power-law speed improvements', () {
      // RT(n) = 410 + 360 * exp(-0.28 * n)
      final rts = List.generate(9, (i) => 410.0 + 360.0 * math.exp(-0.28 * i));
      final fit = AnalyticsService.fitExponentialRtDecay(rts);

      expect(fit.rSquared, greaterThan(0.95));
      expect(fit.curveSpots.length, 26);
      expect(fit.equation, startsWith('RT(n) ='));
      expect(fit.curveSpots.last.y, lessThan(fit.curveSpots.first.y));
    });

    test('Speed-Accuracy Pareto envelope computes Flow Zone ratio correctly', () {
      final now = DateTime.now();
      final sessions = [
        SessionModel(
          id: '1', userId: 'u1', score: 88, speed: 85, accuracy: 92, medianRT: 480,
          levelBefore: 1, levelAfter: 2, levelChange: 1, correctTrials: 18, timeouts: 0,
          createdAt: now, trials: const [],
        ),
        SessionModel(
          id: '2', userId: 'u1', score: 85, speed: 80, accuracy: 86, medianRT: 550,
          levelBefore: 2, levelAfter: 2, levelChange: 0, correctTrials: 17, timeouts: 0,
          createdAt: now, trials: const [],
        ),
        SessionModel(
          id: '3', userId: 'u1', score: 50, speed: 40, accuracy: 55, medianRT: 1120,
          levelBefore: 2, levelAfter: 1, levelChange: -1, correctTrials: 11, timeouts: 3,
          createdAt: now, trials: const [],
        ),
      ];

      final env = AnalyticsService.computeSpeedAccuracyEnvelope(sessions);
      expect(env.scatterSpots.length, 3);
      expect(env.curveSpots.length, 25);
      expect(env.flowRatio, closeTo(2 / 3, 0.01));
    });

    test('5-Domain Radar scores normalize safely across populated and empty games', () {
      final s = SessionModel(
        id: '1', userId: 'u1', score: 84, speed: 80, accuracy: 88, medianRT: 500,
        levelBefore: 1, levelAfter: 2, levelChange: 1, correctTrials: 18, timeouts: 0,
        createdAt: DateTime.now(), trials: const [],
      );
      final radar = AnalyticsService.computeDomainRadarScores(
        stroop: [s],
        matrix: const [],
        speedTap: [s],
        radar: const [],
        logic: const [],
      );
      expect(radar.length, 5);
      expect(radar[0], 84.0);
      expect(radar[1], 22.0); // Minimum polygon baseline
      expect(radar[2], 84.0);
    });
  });

  group('StorageService Demo Seeding & Persistence', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await StorageService.init();
    });

    test('seedVivaDemoSessions populates progressive sessions across all 5 games', () async {
      await StorageService.seedVivaDemoSessions();

      expect(StorageService.getSessions().length, 10);
      expect(StorageService.getMatrixSessions().length, 7);
      expect(StorageService.getSpeedTapSessions().length, 8);
      expect(StorageService.getRadarSessions().length, 6);
      expect(StorageService.getLogicSessions().length, 7);
      // Stroop demo sessions include intra-session TrialModel curves
      expect(StorageService.getSessions().first.trials.length, 20);
    });
  });
}
