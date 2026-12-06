import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/services.dart' show rootBundle;
import 'rag_service.dart';

class _CorpusDoc {
  final String pmid;
  final String title;
  final int year;
  final String topics;
  final String url;
  final String abstractText;
  final Map<String, int> tf;
  final int docLen;

  _CorpusDoc({
    required this.pmid,
    required this.title,
    required this.year,
    required this.topics,
    required this.url,
    required this.abstractText,
    required this.tf,
    required this.docLen,
  });
}

/// On-device BM25 + recency-weighted PubMed retrieval engine bundled inside the APK.
/// Ensures the RAG Research Assistant works offline or on any phone network even without a laptop server.
class LocalRagEngine {
  static List<_CorpusDoc>? _docs;
  static Map<String, int> _df = {};
  static double _avgDocLen = 100.0;

  static const Set<String> _stopwords = {
    'what', 'why', 'how', 'when', 'where', 'which', 'does', 'do', 'is', 'are',
    'the', 'and', 'for', 'with', 'that', 'this', 'from', 'into', 'about',
    'can', 'will', 'could', 'would', 'should', 'have', 'has', 'been', 'being',
    'your', 'our', 'you', 'they', 'their', 'them', 'than', 'more', 'most',
    'between', 'using', 'during', 'after', 'before', 'study', 'studies',
  };

  static List<String> _tokenize(String text) {
    final matches = RegExp(r'[a-z0-9]{3,}').allMatches(text.toLowerCase());
    final out = <String>[];
    for (final m in matches) {
      final w = m.group(0)!;
      if (!_stopwords.contains(w)) out.add(w);
    }
    return out;
  }

  static Future<bool> ensureLoaded() async {
    if (_docs != null) return _docs!.isNotEmpty;
    try {
      final raw = await rootBundle.loadString('assets/rag_lite_corpus.json');
      final list = jsonDecode(raw) as List<dynamic>;
      final docs = <_CorpusDoc>[];
      final df = <String, int>{};
      int totalLen = 0;

      for (final item in list) {
        final m = item as Map<String, dynamic>;
        final title = m['title']?.toString() ?? '';
        final abstractText = m['abstract']?.toString() ?? '';
        final topics = (m['topics'] as List<dynamic>? ?? []).join(' ');
        final yearStr = m['year']?.toString() ?? '2020';
        final year = int.tryParse(RegExp(r'\d{4}').firstMatch(yearStr)?.group(0) ?? '2020') ?? 2020;

        // Weight title & topic keywords 2x for stronger topical alignment
        final tokens = _tokenize('$title $title $topics $topics $abstractText');
        final tf = <String, int>{};
        final seen = <String>{};
        for (final t in tokens) {
          tf[t] = (tf[t] ?? 0) + 1;
          seen.add(t);
        }
        for (final t in seen) {
          df[t] = (df[t] ?? 0) + 1;
        }
        totalLen += tokens.length;

        docs.add(
          _CorpusDoc(
            pmid: m['pmid']?.toString() ?? '',
            title: title,
            year: year,
            topics: topics,
            url: m['url']?.toString() ?? '',
            abstractText: abstractText,
            tf: tf,
            docLen: math.max(1, tokens.length),
          ),
        );
      }

      _docs = docs;
      _df = df;
      _avgDocLen = docs.isNotEmpty ? totalLen / docs.length : 100.0;
      return docs.isNotEmpty;
    } catch (_) {
      _docs = const [];
      return false;
    }
  }

  static int get corpusCount => _docs?.length ?? 314;

  static Future<RagResponse> query(String question, {int topK = 4}) async {
    final loaded = await ensureLoaded();
    if (!loaded || _docs == null || _docs!.isEmpty) {
      return RagResponse.failure(
        message: 'Bundled research corpus could not be loaded.',
        isNetworkError: true,
      );
    }

    final qTokens = _tokenize(question);
    final n = _docs!.length;
    const k1 = 1.5;
    const b = 0.75;

    final scored = <({double score, _CorpusDoc doc})>[];

    for (final doc in _docs!) {
      double bm25 = 0.0;
      for (final term in qTokens) {
        final tf = doc.tf[term] ?? 0;
        if (tf == 0) continue;
        final docFreq = _df[term] ?? 1;
        final idf = math.log(1.0 + (n - docFreq + 0.5) / (docFreq + 0.5));
        final norm = tf + k1 * (1.0 - b + b * (doc.docLen / _avgDocLen));
        bm25 += idf * ((tf * (k1 + 1.0)) / norm);
      }

      // Apply recency boost for 2023-2026 literature when query matches
      double recency = 0.0;
      if (bm25 > 0) {
        if (doc.year >= 2025) {
          recency = 1.4;
        } else if (doc.year >= 2023) {
          recency = 0.9;
        }
      }

      scored.add((score: bm25 + recency, doc: doc));
    }

    scored.sort((a, b) => b.score.compareTo(a.score));

    // Take top relevant matches (or Cogni core specs if query uses unmatched wording)
    final top = scored.where((e) => e.score > 0).take(topK).toList();
    final selected = top.isNotEmpty
        ? top.map((e) => e.doc).toList()
        : _docs!.where((d) => d.pmid.startsWith('COGNI-')).take(3).toList();

    final sources = <RagSource>[];
    final buffer = StringBuffer();
    buffer.writeln(
      '*(Answered via On-Device PubMed RAG Index · ${selected.length} matched studies out of $n)*\n',
    );

    for (int i = 0; i < selected.length; i++) {
      final d = selected[i];
      final numIdx = i + 1;
      sources.add(
        RagSource(
          number: numIdx,
          title: '${d.title} (${d.year})',
          pmid: d.pmid,
          url: d.url,
        ),
      );

      final snippet = _extractBestSentences(d.abstractText, qTokens);
      buffer.writeln('• **[$numIdx] ${d.title} (${d.year})**');
      buffer.writeln('  $snippet\n');
    }

    buffer.writeln(
      '**Clinical Note:** Cogni tracks self-relative focus metrics for education and cognitive training—not medical diagnosis or IQ measurement.',
    );

    return RagResponse(
      isSuccess: true,
      answer: buffer.toString().trim(),
      sources: sources,
      isOnDeviceFallback: true,
    );
  }

  static String _extractBestSentences(String abstractText, List<String> qTokens) {
    final sentences = abstractText
        .split(RegExp(r'(?<=[.!?])\s+'))
        .where((s) => s.trim().length > 20)
        .toList();
    if (sentences.isEmpty) return abstractText;

    final ranked = <({int hits, String sentence})>[];
    for (final s in sentences) {
      final low = s.toLowerCase();
      int hits = 0;
      for (final t in qTokens) {
        if (low.contains(t)) hits++;
      }
      ranked.add((hits: hits, sentence: s.trim()));
    }
    ranked.sort((a, b) => b.hits.compareTo(a.hits));
    return ranked.take(2).map((e) => e.sentence).join(' ');
  }
}
