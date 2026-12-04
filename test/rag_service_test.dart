import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cogni_app/services/rag_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await RagService.resetBaseUrl();
  });

  tearDown(() {
    RagService.clientOverride = null;
  });

  group('RagService Connectivity, Fallback & Error Handling', () {
    test('checkHealth succeeds when backend responds 200', () async {
      RagService.clientOverride = MockClient((request) async {
        return http.Response('{"message": "Cogni Backend is running successfully!"}', 200);
      });

      final online = await RagService.checkHealth();
      expect(online, isTrue);
    });

    test('checkHealth recovers by falling back from 127.0.0.1 to localhost', () async {
      RagService.clientOverride = MockClient((request) async {
        if (request.url.host == '127.0.0.1') {
          throw Exception('Simulated loopback block');
        }
        return http.Response('{"message": "ok"}', 200);
      });

      final online = await RagService.checkHealth();
      expect(online, isTrue);
      final activeBase = await RagService.getBaseUrl();
      expect(activeBase, contains('localhost'));
    });

    test('queryResearch rejects empty input immediately', () async {
      final res = await RagService.queryResearch('   ');
      expect(res.isSuccess, isFalse);
      expect(res.errorMessage, contains('empty'));
    });

    test('queryResearch parses grounded answer, sources, and transmits history', () async {
      Map<String, dynamic>? sentBody;
      RagService.clientOverride = MockClient((request) async {
        sentBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'answer': 'Stroop interference recruits the DLPFC and ACC [1].',
            'sources': [
              {
                'number': 1,
                'title': 'Neural Mechanisms of Stroop Control (2025)',
                'pmid': '39001234',
                'url': 'https://pubmed.ncbi.nlm.nih.gov/39001234/',
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final res = await RagService.queryResearch(
        'Why does Stroop slow reaction time?',
        history: [
          {'role': 'user', 'content': 'Hi'},
          {'role': 'assistant', 'content': 'Hello!'},
        ],
      );

      expect(res.isSuccess, isTrue);
      expect(res.answer, contains('[1]'));
      expect(res.sources.length, 1);
      expect(res.sources.first.pmid, '39001234');
      expect(sentBody?['history'], isNotNull);
    });

    test('queryResearch surfaces clean 503 missing API key error', () async {
      RagService.clientOverride = MockClient((request) async {
        return http.Response(
          jsonEncode({'detail': 'GEMINI_API_KEY is missing'}),
          503,
        );
      });

      final res = await RagService.queryResearch('What is working memory?');
      expect(res.isSuccess, isFalse);
      expect(res.statusCode, 503);
      expect(res.errorMessage, contains('GEMINI_API_KEY'));
    });
  });
}
