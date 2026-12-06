import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'local_rag_engine.dart';

class RagSource {
  final int number;
  final String title;
  final String pmid;
  final String url;

  const RagSource({
    required this.number,
    required this.title,
    required this.pmid,
    required this.url,
  });

  factory RagSource.fromJson(Map<String, dynamic> json) {
    return RagSource(
      number: json['number'] is int
          ? json['number'] as int
          : int.tryParse(json['number']?.toString() ?? '0') ?? 0,
      title: json['title']?.toString() ?? 'Research Paper',
      pmid: json['pmid']?.toString() ?? '',
      url: json['url']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'number': number,
        'title': title,
        'pmid': pmid,
        'url': url,
      };
}

class RagResponse {
  final bool isSuccess;
  final String answer;
  final List<RagSource> sources;
  final String? errorMessage;
  final int? statusCode;
  final bool isNetworkError;
  final bool isOnDeviceFallback;

  const RagResponse({
    required this.isSuccess,
    required this.answer,
    this.sources = const [],
    this.errorMessage,
    this.statusCode,
    this.isNetworkError = false,
    this.isOnDeviceFallback = false,
  });

  factory RagResponse.success({
    required String answer,
    required List<RagSource> sources,
  }) {
    return RagResponse(
      isSuccess: true,
      answer: answer,
      sources: sources,
      isNetworkError: false,
      isOnDeviceFallback: false,
    );
  }

  factory RagResponse.failure({
    required String message,
    int? statusCode,
    bool isNetworkError = false,
  }) {
    return RagResponse(
      isSuccess: false,
      answer: '',
      sources: const [],
      errorMessage: message,
      statusCode: statusCode,
      isNetworkError: isNetworkError,
    );
  }
}

class RagService {
  static const String _prefKeyBaseUrl = 'cogni_backend_base_url';
  static const String defaultLanUrl = 'http://10.96.155.113:8001';
  static String? _cachedBaseUrl;

  @visibleForTesting
  static http.Client? clientOverride;

  static http.Client _getClient() => clientOverride ?? http.Client();

  static void _disposeClient(http.Client client) {
    if (clientOverride == null) {
      client.close();
    }
  }

  /// Returns the appropriate default URL depending on the platform.
  /// Android tries Emulator host (10.0.2.2) then LAN Wi-Fi host; Web & desktop use 127.0.0.1.
  static String getDefaultBaseUrl() {
    if (kIsWeb) {
      return 'http://127.0.0.1:8001';
    }
    try {
      if (Platform.isAndroid) {
        return 'http://10.0.2.2:8001';
      }
    } catch (_) {}
    return 'http://127.0.0.1:8001';
  }

  static Future<String> getBaseUrl() async {
    if (_cachedBaseUrl != null) return _cachedBaseUrl!;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKeyBaseUrl);
      if (saved != null && saved.trim().isNotEmpty) {
        _cachedBaseUrl = saved.trim();
        return _cachedBaseUrl!;
      }
    } catch (_) {}
    _cachedBaseUrl = getDefaultBaseUrl();
    return _cachedBaseUrl!;
  }

  static Future<void> setBaseUrl(String url) async {
    final clean = url.trim().replaceAll(RegExp(r'/+$'), '');
    _cachedBaseUrl = clean;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKeyBaseUrl, clean);
    } catch (_) {}
  }

  static Future<void> resetBaseUrl() async {
    _cachedBaseUrl = getDefaultBaseUrl();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefKeyBaseUrl);
    } catch (_) {}
  }

  static List<String> _candidateUrls(String base) {
    final candidates = <String>[base];
    if (base.contains('127.0.0.1')) {
      candidates.add(base.replaceFirst('127.0.0.1', 'localhost'));
    } else if (base.contains('localhost')) {
      candidates.add(base.replaceFirst('localhost', '127.0.0.1'));
    }
    try {
      if (!kIsWeb && Platform.isAndroid && !candidates.contains(defaultLanUrl)) {
        candidates.add(defaultLanUrl);
      }
    } catch (_) {}

    final def = getDefaultBaseUrl();
    if (!candidates.contains(def)) {
      candidates.add(def);
    }
    if (!candidates.contains('http://127.0.0.1:8001')) {
      candidates.add('http://127.0.0.1:8001');
    }
    return candidates;
  }

  static Future<bool> _probeHealth(String base) async {
    final client = _getClient();
    try {
      final uri = Uri.parse('$base/');
      final res = await client.get(uri).timeout(const Duration(seconds: 2));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      _disposeClient(client);
    }
  }

  /// Check whether the live FastAPI backend is reachable.
  static Future<bool> checkHealth() async {
    final base = await getBaseUrl();
    for (final candidate in _candidateUrls(base)) {
      if (await _probeHealth(candidate)) {
        _cachedBaseUrl = candidate;
        return true;
      }
    }
    return false;
  }

  static Future<RagResponse> _performQuery(
    String base,
    String trimmed, {
    List<Map<String, String>>? history,
  }) async {
    final client = _getClient();
    try {
      final uri = Uri.parse('$base/rag/query');
      final payload = <String, dynamic>{'question': trimmed};
      if (history != null && history.isNotEmpty) {
        payload['history'] = history;
      }

      final response = await client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 40));

      if (response.statusCode == 200) {
        final decoded =
            jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        final answer =
            decoded['answer']?.toString() ?? 'No response received.';
        final rawSources = decoded['sources'] as List<dynamic>? ?? [];
        final sources = rawSources
            .map((s) => RagSource.fromJson(s as Map<String, dynamic>))
            .toList();

        return RagResponse.success(answer: answer, sources: sources);
      } else if (response.statusCode == 400) {
        final decoded = _tryDecode(response.body);
        final detail = decoded?['detail']?.toString() ?? 'Bad request.';
        return RagResponse.failure(message: detail, statusCode: 400);
      } else if (response.statusCode == 503) {
        final decoded = _tryDecode(response.body);
        final detail = decoded?['detail']?.toString() ??
            'Research assistant temporarily unavailable. Ensure GEMINI_API_KEY is configured on the backend server.';
        return RagResponse.failure(
          message: '$detail\n\n(Tip: Check backend/.env contains a valid GEMINI_API_KEY)',
          statusCode: 503,
        );
      } else {
        return RagResponse.failure(
          message: 'Server error (status ${response.statusCode}): ${response.body}',
          statusCode: response.statusCode,
        );
      }
    } finally {
      _disposeClient(client);
    }
  }

  /// Query Live FastAPI RAG, automatically falling back to the bundled 314-study on-device index
  /// when running standalone in an APK without a reachable backend server.
  static Future<RagResponse> queryResearch(
    String question, {
    List<Map<String, String>>? history,
  }) async {
    final trimmed = question.trim();
    if (trimmed.isEmpty) {
      return RagResponse.failure(message: 'Question cannot be empty.');
    }

    final base = await getBaseUrl();
    final candidates = _candidateUrls(base);

    for (final candidate in candidates) {
      try {
        final res = await _performQuery(candidate, trimmed, history: history);
        _cachedBaseUrl = candidate;
        return res;
      } on TimeoutException {
        return RagResponse.failure(
          message:
              'The request timed out. Generating scientific responses with Gemini may take a moment.',
          isNetworkError: true,
        );
      } catch (_) {}
    }

    // Live backend unreachable -> seamlessly answer via bundled 314-study On-Device PubMed Index
    if (clientOverride == null) {
      final localRes = await LocalRagEngine.query(trimmed);
      if (localRes.isSuccess) {
        return localRes;
      }
    }

    return RagResponse.failure(
      message: 'Could not reach live Cogni backend at $base.\n'
          'If using APK on Wi-Fi/Hotspot, open Settings and enter http://<Laptop-IP>:8001.',
      isNetworkError: true,
    );
  }

  static Map<String, dynamic>? _tryDecode(String raw) {
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  static const List<String> starterPrompts = [
    'Why does the Stroop effect cause cognitive interference?',
    'How does adaptive ML difficulty improve neuroplasticity?',
    'What do recent 2024–2026 studies show on cognitive training transfer?',
    'What are the neural mechanisms of rapid response inhibition?',
    'How does visual multi-object tracking engage spatial attention?',
    'Why are non-linear learning curves observed in reaction time tasks?',
  ];
}
