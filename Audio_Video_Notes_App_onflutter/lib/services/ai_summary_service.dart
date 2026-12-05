import 'dart:io';

import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:path_provider/path_provider.dart';

import '../models/recording.dart';

/// Writes a flowing, human-style summary of a transcript using an AI model
/// that runs entirely on the phone (Gemma 4 E2B, a 2.6 GB file that the app
/// downloads once). After that download nothing leaves the phone.
///
/// Small on-device models can only read a few thousand words at a time, so a
/// long transcript is summarised in pieces, and the pieces are then
/// summarised again into the final overview.
class AiSummaryService {
  static const int _contextTokens = 4096; // model's working memory
  static const int _maxWordsPerPiece = 900;

  /// The model file (kept in the app's own folder on the phone).
  static const String _modelFileName = 'gemma-4-E2B-it.litertlm';
  static const String _modelUrl =
      'https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm/resolve/main/$_modelFileName';

  /// A complete model is about 2.5 GB; anything smaller is a broken copy.
  static const int _minModelBytes = 1900 * 1024 * 1024;

  /// [onStatus] receives a message and a 0..1 progress (null = unknown).
  Future<String> summarize(
    List<Segment> segments, {
    void Function(String message, double? progress)? onStatus,
  }) async {
    final lines = segments
        .map((s) => s.text.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    if (_wordCount(lines.join(' ')) < 40) {
      throw 'The transcript is too short to summarise.';
    }

    final model = await _loadModel(onStatus);
    try {
      // 1) Split the transcript into pieces the model can read at once.
      var pieces = _group(lines);
      var fromParts = false;

      // 2) If there is more than one piece, summarise each, then regroup
      //    those summaries. Repeats until everything fits in one piece.
      var rounds = 0;
      while (pieces.length > 1 && rounds < 6) {
        final summaries = <String>[];
        for (var i = 0; i < pieces.length; i++) {
          onStatus?.call(
            'Reading part ${i + 1} of ${pieces.length}…',
            i / pieces.length,
          );
          summaries.add(await _ask(model, _partPrompt(pieces[i]), 300));
        }
        pieces = _group(summaries);
        fromParts = true;
        rounds++;
      }

      // 3) Write the final overview.
      onStatus?.call('Writing the overview…', null);
      final overview =
          await _ask(model, _finalPrompt(pieces.first, fromParts), 600);
      if (overview.isEmpty) throw 'The AI model returned an empty summary.';
      return overview;
    } finally {
      await model.close();
    }
  }

  Future<InferenceModel> _loadModel(
    void Function(String message, double? progress)? onStatus,
  ) async {
    onStatus?.call('Loading the AI model…', null);
    try {
      return await FlutterEdgeAi.getActiveModel(maxTokens: _contextTokens);
    } on StateError {
      // Not set up yet: get the model file (below), then set it up.
    }

    final dir = await getExternalStorageDirectory();
    if (dir == null) {
      throw 'The app storage folder is not available on this phone.';
    }
    final file = File('${dir.path}/$_modelFileName');

    // Already on the phone (downloaded earlier, or copied there by hand)?
    if (await file.exists() && await file.length() < _minModelBytes) {
      await file.delete(); // broken copy: start again
    }
    if (!await file.exists()) {
      onStatus?.call('Downloading the AI model (about 2.6 GB, one time)…', 0);
      await _downloadModel(file, onStatus);
    }
    final sizeMb = (await file.length()) ~/ (1024 * 1024);
    if (sizeMb < _minModelBytes ~/ (1024 * 1024)) {
      await file.delete();
      throw 'The downloaded model file is incomplete ($sizeMb MB). '
          'Please try again.';
    }

    onStatus?.call('Setting up the AI model (first time only)…', null);
    try {
      await FlutterEdgeAi.installModel(
        modelType: ModelType.gemma4,
        fileType: ModelFileType.litertlm,
      ).fromFile(file.path).install();
    } catch (e) {
      throw 'Could not set up the model file. Details: $e';
    }

    onStatus?.call('Loading the AI model…', null);
    return FlutterEdgeAi.getActiveModel(maxTokens: _contextTokens);
  }

  /// Downloads the model into [target]. The download is saved as a ".part"
  /// file and resumed from where it stopped, so a dropped connection, a
  /// closed app or a phone that went to sleep just continues next time.
  Future<void> _downloadModel(
    File target,
    void Function(String message, double? progress)? onStatus,
  ) async {
    final part = File('${target.path}.part');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30)
      ..autoUncompress = false;
    try {
      var failures = 0;
      while (true) {
        final before = await part.exists() ? await part.length() : 0;
        try {
          await _downloadAttempt(client, part, onStatus);
          break; // finished
        } on _DownloadFailure {
          rethrow; // no point retrying (refused, not found, ...)
        } on FileSystemException catch (e) {
          throw _DownloadFailure(
            'The phone could not save the file. Is there about 3 GB of free '
            'space? Details: ${e.message}',
          );
        } catch (e) {
          // Network trouble: wait a moment and continue from the partial file.
          final after = await part.exists() ? await part.length() : 0;
          failures = after > before ? 1 : failures + 1; // progress resets it
          if (failures > 40) {
            throw _DownloadFailure(
              'The connection kept dropping. Last error: $e',
            );
          }
          onStatus?.call('Connection problem, retrying…', null);
          await Future<void>.delayed(const Duration(seconds: 3));
        }
      }
    } finally {
      client.close();
    }
    await part.rename(target.path);
  }

  /// One go at downloading (or continuing) the file. Returns normally when
  /// the whole file is on the phone; throws if the connection drops.
  Future<void> _downloadAttempt(
    HttpClient client,
    File part,
    void Function(String message, double? progress)? onStatus,
  ) async {
    final have = await part.exists() ? await part.length() : 0;

    // Follow redirects by hand so the "continue from byte N" request is
    // repeated on every hop.
    var uri = Uri.parse(_modelUrl);
    HttpClientResponse? response;
    for (var hop = 0; hop < 6; hop++) {
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      if (have > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$have-');
      }
      final r = await request.close().timeout(const Duration(seconds: 60));
      if (r.isRedirect) {
        final location = r.headers.value(HttpHeaders.locationHeader);
        await r.drain<void>();
        if (location == null) {
          throw const _DownloadFailure('The server sent a bad redirect.');
        }
        uri = uri.resolve(location);
        continue;
      }
      response = r;
      break;
    }
    if (response == null) {
      throw const _DownloadFailure('Too many redirects while downloading.');
    }

    final status = response.statusCode;
    if (status == 416) {
      // We asked for bytes past the end: the partial file is already whole.
      await response.drain<void>();
      return;
    }
    if (status != 200 && status != 206) {
      await response.drain<void>();
      if (status == 401 || status == 403) {
        throw _DownloadFailure(
          'The download was refused (HTTP $status). The model may need a '
          'free Hugging Face login.',
        );
      }
      if (status >= 500 || status == 429) {
        throw HttpException('The server is busy (HTTP $status).');
      }
      throw _DownloadFailure('The download failed (HTTP $status).');
    }

    var received = have;
    if (status == 200 && have > 0) {
      // The server ignored the "continue" request and is sending everything.
      received = 0;
      await part.writeAsBytes(const <int>[]);
    }

    int? total;
    final range = response.headers.value(HttpHeaders.contentRangeHeader);
    if (range != null && range.contains('/')) {
      total = int.tryParse(range.split('/').last);
    }
    if (total == null && response.contentLength > 0) {
      total = received + response.contentLength;
    }

    final sink = part.openWrite(mode: FileMode.append);
    var lastReport = DateTime.now();
    var sinceFlush = 0;
    try {
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        sink.add(chunk);
        received += chunk.length;
        sinceFlush += chunk.length;
        if (sinceFlush > 8 * 1024 * 1024) {
          await sink.flush();
          sinceFlush = 0;
        }
        final now = DateTime.now();
        if (now.difference(lastReport).inMilliseconds > 500) {
          lastReport = now;
          final fraction = total == null ? null : received / total;
          final percent = fraction == null ? '' : '${(fraction * 100).round()}%  ';
          onStatus?.call(
            'Downloading the AI model… $percent(${received ~/ (1024 * 1024)} MB)',
            fraction,
          );
        }
      }
    } finally {
      await sink.close();
    }

    if (total != null && received < total) {
      throw const HttpException('The connection dropped before the end.');
    }
  }

  /// Sends one prompt in a fresh chat and returns the full reply.
  Future<String> _ask(InferenceModel model, String prompt, int maxOut) async {
    final chat = await model.openChat(maxOutputTokens: maxOut);
    try {
      await chat.addQueryChunk(Message.text(text: prompt, isUser: true));
      final reply = StringBuffer();
      await for (final response in chat.generateChatResponseAsync()) {
        if (response is TextResponse) reply.write(response.token);
      }
      return reply.toString().trim();
    } finally {
      await chat.close();
    }
  }

  String _partPrompt(String text) =>
      'Below is one part of a transcript of a recording.\n'
      'Summarise what is said in this part in 3 to 4 sentences of plain '
      'English. Only use information from the text.\n\n'
      '$text';

  String _finalPrompt(String text, bool fromParts) {
    final intro = fromParts
        ? 'Below are notes summarising consecutive parts of one recording, '
            'in order.'
        : 'Below is the transcript of a recording (for example a lesson, '
            'a talk or a meeting).';
    return '$intro\n'
        'Write a summary of the whole recording in 1 or 2 short paragraphs. '
        'Describe what happened: what the speaker talked about, the main '
        'points in the order they came up, and how it ended. Begin with a '
        'phrase like "This was a ..." that names the kind of recording '
        '(lesson, talk, meeting, discussion). Use plain English and only '
        'information from the text. Do not add anything that is not there.\n\n'
        '$text';
  }

  /// Packs consecutive items into pieces of at most ~[_maxWordsPerPiece] words.
  List<String> _group(List<String> items) {
    final groups = <String>[];
    final current = StringBuffer();
    var words = 0;
    for (final item in items) {
      final w = _wordCount(item);
      if (words > 0 && words + w > _maxWordsPerPiece) {
        groups.add(current.toString().trim());
        current.clear();
        words = 0;
      }
      current.write('$item\n');
      words += w;
    }
    if (words > 0) groups.add(current.toString().trim());
    return groups;
  }

  int _wordCount(String text) {
    final t = text.trim();
    return t.isEmpty ? 0 : t.split(RegExp(r'\s+')).length;
  }
}

/// A download problem that retrying will not fix.
class _DownloadFailure implements Exception {
  final String message;
  const _DownloadFailure(this.message);

  @override
  String toString() => message;
}