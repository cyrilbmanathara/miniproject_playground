import 'dart:math';

import '../models/recording.dart';

/// Picks the most important lines of a transcript (no AI model needed).
///
/// How it works: words that come up often (ignoring filler words like "the")
/// are treated as important. Every transcript line is scored by how important
/// its words are, and the best-scoring lines are kept in their original
/// order, each with its timestamp. Works on English text.
///
/// Later you can replace the body of [keyPoints] with an on-device AI model
/// and leave the button, screen and saving code unchanged.
class SummaryService {
  static final RegExp _wordPattern = RegExp(r"[a-z']+");

  static const Set<String> _stopwords = {
    'the', 'and', 'for', 'are', 'but', 'not', 'you', 'all', 'any', 'can',
    'had', 'her', 'was', 'one', 'our', 'out', 'has', 'have', 'his', 'how',
    'its', 'may', 'now', 'who', 'did', 'she', 'him', 'let', 'say', 'too',
    'that', 'with', 'this', 'from', 'they', 'will', 'would', 'there',
    'their', 'what', 'about', 'which', 'when', 'were', 'been', 'than',
    'then', 'them', 'these', 'those', 'into', 'some', 'could', 'should',
    'also', 'just', 'like', 'very', 'more', 'most', 'other', 'over', 'such',
    'only', 'your', 'here', 'where', 'while', 'because', 'does', 'doing',
    'done', 'being', 'each', 'much', 'many', 'well', 'going', 'got', 'get',
    'gonna', 'okay', 'yeah', 'actually', 'basically', 'really', 'thing',
    'things', 'know', 'think', 'want', 'need', 'right', 'something',
    'anything', 'everything', "don't", "it's", "that's", "i'm", "we're",
    "you're", "i've", "we've", "i'll", "we'll", "isn't", "can't", "won't",
  };

  bool _isMeaningful(String w) => w.length > 2 && !_stopwords.contains(w);

  /// Returns the key lines (with their timestamps), in time order.
  List<Segment> keyPoints(List<Segment> segments) {
    // 1) Keep only real speech lines (skip "[MUSIC]" style tags and fragments).
    final lines = <Segment>[];
    final tokens = <List<String>>[];
    for (final s in segments) {
      final text = s.text.trim();
      if (text.startsWith('[') || text.startsWith('(')) continue;
      final words = _wordPattern
          .allMatches(text.toLowerCase())
          .map((m) => m.group(0)!)
          .toList();
      if (words.length < 4) continue;
      lines.add(s);
      tokens.add(words);
    }
    if (lines.isEmpty) return [];

    // 2) How often does each meaningful word appear in the whole transcript?
    final freq = <String, int>{};
    for (final words in tokens) {
      for (final w in words) {
        if (_isMeaningful(w)) freq[w] = (freq[w] ?? 0) + 1;
      }
    }
    if (freq.isEmpty) return [];
    final maxFreq = freq.values.reduce(max);

    // 3) Score each line by how important its words are.
    final scores = <double>[];
    for (final words in tokens) {
      final meaningful = words.where(_isMeaningful).toList();
      if (meaningful.isEmpty) {
        scores.add(0);
        continue;
      }
      final sum = meaningful.fold<double>(0, (a, w) => a + freq[w]! / maxFreq);
      var score = sum / meaningful.length; // average importance of its words
      score *= min(1.0, words.length / 8); // don't favour tiny fragments
      scores.add(score);
    }

    // 4) Keep the best ~20% of lines (at least 3, at most 10), in time order.
    final target = ((lines.length * 0.2).round().clamp(3, 10)).toInt();
    final count = min(target, lines.length);
    final ranked = List<int>.generate(lines.length, (i) => i)
      ..sort((a, b) => scores[b].compareTo(scores[a]));
    final chosen = ranked.take(count).toList()..sort();
    return chosen.map((i) => lines[i]).toList();
  }
}