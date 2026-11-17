import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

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

  const RagResponse({
    required this.isSuccess,
    required this.answer,
    this.sources = const [],
    this.errorMessage,
    this.statusCode,
    this.isNetworkError = false,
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
  static String? _cachedBaseUrl;

  /// Returns the appropriate default URL depending on the platform.
  /// Android emulator uses 10.0.2.2; Web, desktop, and iOS simulator use 127.0.0.1.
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

  /// Get the configured or default base URL.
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

  /// Save a custom base URL (e.g. for testing on physical devices via Wi-Fi IP).
  static Future<void> setBaseUrl(String url) async {
    final clean = url.trim().replaceAll(RegExp(r'/+$'), '');
    _cachedBaseUrl = clean;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKeyBaseUrl, clean);
    } catch (_) {}
  }

  /// Reset to default platform URL.
  static Future<void> resetBaseUrl() async {
    _cachedBaseUrl = getDefaultBaseUrl();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefKeyBaseUrl);
    } catch (_) {}
  }

  /// Probes an individual base URL to see if it responds with HTTP 200.
  static Future<bool> _probeHealth(String base) async {
    try {
      final uri = Uri.parse('$base/');
      final res = await http.get(uri).timeout(const Duration(seconds: 3));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Check whether the Cogni FastAPI backend is online, with automatic loopback fallback.
  static Future<bool> checkHealth() async {
    final base = await getBaseUrl();
    if (await _probeHealth(base)) return true;

    // Auto-fallback between 127.0.0.1 and localhost for browser origin compatibility
    if (base.contains('127.0.0.1')) {
      final alt = base.replaceFirst('127.0.0.1', 'localhost');
      if (await _probeHealth(alt)) {
        _cachedBaseUrl = alt;
        return true;
      }
    } else if (base.contains('localhost')) {
      final alt = base.replaceFirst('localhost', '127.0.0.1');
      if (await _probeHealth(alt)) {
        _cachedBaseUrl = alt;
        return true;
      }
    }
    return false;
  }

  /// Internal HTTP query execution
  static Future<RagResponse> _performQuery(String base, String trimmed) async {
    final uri = Uri.parse('$base/rag/query');

    final response = await http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode({'question': trimmed}),
        )
        .timeout(const Duration(seconds: 45));

    if (response.statusCode == 200) {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final answer = decoded['answer']?.toString() ?? 'No response received.';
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
        message: '$detail\n\n(Tip: In PowerShell, run \$env:GEMINI_API_KEY="your-key" before launching uvicorn)',
        statusCode: 503,
      );
    } else {
      return RagResponse.failure(
        message: 'Server error (status ${response.statusCode}): ${response.body}',
        statusCode: response.statusCode,
      );
    }
  }

  /// Query the PubMed RAG cognitive assistant.
  static Future<RagResponse> queryResearch(String question) async {
    final trimmed = question.trim();
    if (trimmed.isEmpty) {
      return RagResponse.failure(message: 'Question cannot be empty.');
    }

    final base = await getBaseUrl();
    try {
      return await _performQuery(base, trimmed);
    } on TimeoutException {
      return RagResponse.failure(
        message: 'The request timed out. Generating scientific responses with Gemini may take a moment. Please verify your internet connection and backend status.',
        isNetworkError: true,
      );
    } catch (e) {
      // Auto-fallback check between 127.0.0.1 and localhost
      String? alt;
      if (base.contains('127.0.0.1')) {
        alt = base.replaceFirst('127.0.0.1', 'localhost');
      } else if (base.contains('localhost')) {
        alt = base.replaceFirst('localhost', '127.0.0.1');
      }

      if (alt != null) {
        try {
          final res = await _performQuery(alt, trimmed);
          _cachedBaseUrl = alt;
          return res;
        } catch (_) {}
      }

      return RagResponse.failure(
        message: 'Could not connect to Cogni backend at $base.\n\n'
            'Ensure the FastAPI server is running:\n'
            '1. Double-click "start_backend.bat" in backend/, OR\n'
            '2. Run: .\\rag_venv\\Scripts\\python.exe -m uvicorn main:app --port 8001',
        isNetworkError: true,
      );
    }
  }

  static Map<String, dynamic>? _tryDecode(String raw) {
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// Preset scientific prompts curated for the 5 cognitive training protocols.
  static const List<String> starterPrompts = [
    'Why does the Stroop effect cause cognitive interference?',
    'How does working memory training transfer to everyday tasks?',
    'What are the neural mechanisms of rapid response inhibition?',
    'How does visual multi-object tracking engage spatial attention?',
    'What is task-switching cost and cognitive flexibility in logic tasks?',
    'Does regular cognitive training improve fluid intelligence?',
  ];
}
