import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cogni_app/screens/progress_screen.dart';
import 'package:cogni_app/screens/research_assistant_screen.dart';
import 'package:cogni_app/screens/session_detail_screen.dart';
import 'package:cogni_app/services/rag_service.dart';
import 'package:cogni_app/services/storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageService.init();
    await RagService.resetBaseUrl();
  });

  tearDown(() {
    RagService.clientOverride = null;
  });

  testWidgets('ProgressScreen loads demo curves and renders non-linear & radar charts',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1400));

    await tester.pumpWidget(
      const MaterialApp(home: ProgressScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('No sessions recorded yet'), findsOneWidget);
    expect(find.text('Load Demo Non-Linear Analytics'), findsOneWidget);

    await tester.tap(find.text('Load Demo Non-Linear Analytics'));
    await tester.pumpAndSettle();

    expect(find.text('NON-LINEAR LEARNING & FORECAST CURVE'), findsOneWidget);
    expect(find.text('EXPONENTIAL RT DECAY (POWER-LAW)'), findsOneWidget);
    expect(find.text('NON-LINEAR SPEED-ACCURACY TRADEOFF'), findsOneWidget);
    expect(find.text('5-DOMAIN COGNITIVE RADAR'), findsOneWidget);
    expect(find.text('ML ADAPTIVE ENGINE (5-FOLD CV)'), findsOneWidget);

    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('SessionDetailScreen renders intra-session trial latency drift chart',
      (WidgetTester tester) async {
    await StorageService.seedVivaDemoSessions();
    final session = StorageService.getSessions().first;

    await tester.pumpWidget(
      MaterialApp(home: SessionDetailScreen(session: session)),
    );
    await tester.pumpAndSettle();

    expect(find.text('TRIAL-BY-TRIAL LATENCY DRIFT'), findsOneWidget);
    expect(find.textContaining('Intra-session adaptation'), findsOneWidget);
  });

  testWidgets('ResearchAssistantScreen displays Online status and answers mocked query',
      (WidgetTester tester) async {
    RagService.clientOverride = MockClient((request) async {
      if (request.method == 'GET') {
        return http.Response('{"message": "ok"}', 200);
      }
      return http.Response(
        jsonEncode({
          'answer': 'Adaptive ML improves executive control [1].',
          'sources': [
            {
              'number': 1,
              'title': 'Adaptive Difficulty Study (2026)',
              'pmid': '40001234',
              'url': 'https://pubmed.ncbi.nlm.nih.gov/40001234/',
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    await tester.pumpWidget(
      const MaterialApp(home: ResearchAssistantScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Online (RAG Active)'), findsOneWidget);

    // Tap first starter prompt chip
    await tester.tap(find.text(RagService.starterPrompts.first));
    await tester.pumpAndSettle();

    expect(find.text('Adaptive ML improves executive control [1].'), findsOneWidget);
    expect(find.text('Adaptive Difficulty Study (2026)'), findsOneWidget);
  });
}
