import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../models/recording.dart';
import '../services/ai_summary_service.dart';
import '../services/recording_store.dart';
import '../services/summary_service.dart';
import '../services/transcription_service.dart';

/// Playback + timestamped notes. Tap a note to jump to that moment.
class DetailScreen extends StatefulWidget {
  final Recording recording;
  final RecordingStore store;
  final Future<void> Function() onChanged; // persist after transcription

  const DetailScreen({
    super.key,
    required this.recording,
    required this.store,
    required this.onChanged,
  });

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  final _transcriber = TranscriptionService();
  final _summarizer = SummaryService();
  final _aiSummarizer = AiSummaryService();
  VideoPlayerController? _player;
  String? _mediaPath;
  String? _playerError;
  String? _error;
  bool _transcribing = false;
  double _progress = 0; // 0..1
  bool _showSummary = false; // Transcript / Summary switch
  bool _summaryTried = false;
  bool _writingSummary = false; // AI overview in progress
  String _aiStatus = '';
  double? _aiProgress; // null = unknown
  String? _aiError;

  Recording get _rec => widget.recording;

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    final path = await widget.store.pathFor(_rec.fileName);
    if (!mounted) return;
    setState(() => _mediaPath = path);

    final controller = VideoPlayerController.file(File(path));
    try {
      await controller.initialize();
    } catch (e) {
      await controller.dispose();
      if (mounted) setState(() => _playerError = 'Could not open media: $e');
      return;
    }
    if (!mounted) {
      await controller.dispose();
      return;
    }
    controller.addListener(() {
      if (mounted) setState(() {});
    });
    setState(() => _player = controller);
  }

  Future<void> _transcribe() async {
    final path = _mediaPath;
    if (path == null) return;
    setState(() {
      _transcribing = true;
      _progress = 0;
      _error = null;
    });
    try {
      final segments = await _transcriber.transcribe(
        path,
        onProgress: (percent) {
          if (mounted) setState(() => _progress = percent / 100);
        },
      );
      _rec.segments = segments;
      _rec.keyPoints = []; // old summary no longer matches the new transcript
      _rec.summaryText = null;
      _summaryTried = false;
      _rec.transcribed = true;
      await widget.onChanged();
    } catch (e) {
      _error = 'Transcription failed: $e';
    } finally {
      if (mounted) setState(() => _transcribing = false);
    }
  }

  Future<void> _writeSummary() async {
    setState(() {
      _writingSummary = true;
      _aiStatus = 'Starting…';
      _aiProgress = null;
      _aiError = null;
    });
    try {
      final text = await _aiSummarizer.summarize(
        _rec.segments,
        onStatus: (message, progress) {
          if (mounted) {
            setState(() {
              _aiStatus = message;
              _aiProgress = progress;
            });
          }
        },
      );
      _rec.summaryText = text;
      await widget.onChanged();
    } catch (e) {
      _aiError = '$e';
    } finally {
      if (mounted) setState(() => _writingSummary = false);
    }
  }

  Future<void> _summarize() async {
    final points = _summarizer.keyPoints(_rec.segments);
    setState(() {
      _rec.keyPoints = points;
      _summaryTried = true;
    });
    await widget.onChanged();
  }

  Future<void> _copyNotes() async {
    String lines(List<Segment> items) => items
        .map((s) => '[${formatDuration(s.startMs)}] ${s.text}')
        .join('\n');
    final String text;
    if (_showSummary) {
      final points = lines(_rec.keyPoints);
      text = [
        if (_rec.summaryText != null) _rec.summaryText!,
        if (points.isNotEmpty) 'Key points:\n$points',
      ].join('\n\n');
    } else {
      text = lines(_rec.segments);
    }
    if (text.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nothing to copy yet')),
      );
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Notes copied')));
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  Widget _buildPlayer() {
    final player = _player;
    if (player == null) {
      return SizedBox(
        height: 160,
        child: Center(
          child: _playerError == null
              ? const CircularProgressIndicator()
              : Text(_playerError!, textAlign: TextAlign.center),
        ),
      );
    }
    final pos = player.value.position.inMilliseconds;
    final dur = player.value.duration.inMilliseconds;
    return Column(
      children: [
        if (_rec.isVideo)
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: AspectRatio(
                aspectRatio: player.value.aspectRatio,
                child: VideoPlayer(player),
              ),
            ),
          )
        else
          const SizedBox(
            height: 120,
            child: Center(child: Icon(Icons.graphic_eq, size: 64)),
          ),
        VideoProgressIndicator(
          player,
          allowScrubbing: true,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('${formatDuration(pos)} / ${formatDuration(dur)}'),
            IconButton(
              iconSize: 36,
              icon: Icon(
                player.value.isPlaying
                    ? Icons.pause_circle
                    : Icons.play_circle,
              ),
              onPressed: () =>
                  player.value.isPlaying ? player.pause() : player.play(),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildNotes() {
    if (_transcribing) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            LinearProgressIndicator(value: _progress > 0 ? _progress : null),
            const SizedBox(height: 16),
            Text(
              _progress > 0
                  ? 'Transcribing… ${(_progress * 100).round()}%'
                  : 'Preparing… (the first run downloads the model once)',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    if (_rec.segments.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error != null) ...[
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                const SizedBox(height: 12),
              ],
              FilledButton.icon(
                onPressed: _mediaPath == null ? null : _transcribe,
                icon: const Icon(Icons.subtitles),
                label: Text(
                  _rec.transcribed ? 'No speech found – retry' : 'Transcribe offline',
                ),
              ),
            ],
          ),
        ),
      );
    }

    return _noteList(_rec.segments);
  }

  /// Summary tab: an AI-written overview on top, key points underneath.
  Widget _buildSummary() {
    final theme = Theme.of(context);
    final posMs = _player?.value.position.inMilliseconds ?? 0;
    return ListView(
      children: [
        _buildOverview(theme),
        const Divider(height: 24),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text('Key points', style: theme.textTheme.titleSmall),
        ),
        if (_rec.keyPoints.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_summaryTried)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text('Not enough English text to pick key points.'),
                  ),
                OutlinedButton.icon(
                  onPressed: _summarize,
                  icon: const Icon(Icons.list),
                  label: const Text('Pick key points'),
                ),
              ],
            ),
          )
        else
          for (final s in _rec.keyPoints) _noteTile(s, posMs),
      ],
    );
  }

  Widget _buildOverview(ThemeData theme) {
    if (_writingSummary) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LinearProgressIndicator(value: _aiProgress),
            const SizedBox(height: 12),
            Text(_aiStatus),
          ],
        ),
      );
    }
    final text = _rec.summaryText;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Overview', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          if (text != null) SelectableText(text),
          if (_aiError != null) ...[
            const SizedBox(height: 8),
            Text(_aiError!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _writeSummary,
            icon: const Icon(Icons.auto_awesome),
            label: Text(
              text == null ? 'Write summary with AI' : 'Rewrite summary',
            ),
          ),
        ],
      ),
    );
  }

  Widget _noteTile(Segment s, int posMs) {
    final active = posMs >= s.startMs && posMs < s.endMs;
    return ListTile(
      selected: active,
      selectedTileColor: Theme.of(context).colorScheme.primaryContainer,
      leading: Text(
        formatDuration(s.startMs),
        style: const TextStyle(fontFamily: 'monospace'),
      ),
      title: Text(s.text),
      onTap: () {
        _player?.seekTo(Duration(milliseconds: s.startMs));
        _player?.play();
      },
    );
  }

  /// A tappable list of timestamped lines (the Transcript tab).
  Widget _noteList(List<Segment> items) {
    final posMs = _player?.value.position.inMilliseconds ?? 0;
    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (context, i) => _noteTile(items[i], posMs),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showTabs = _rec.segments.isNotEmpty && !_transcribing;
    return Scaffold(
      appBar: AppBar(
        title: Text(_rec.title),
        actions: [
          if (_rec.segments.isNotEmpty) ...[
            IconButton(
              tooltip: 'Re-transcribe',
              icon: const Icon(Icons.refresh),
              onPressed: _transcribing ? null : _transcribe,
            ),
            IconButton(
              tooltip: 'Copy notes',
              icon: const Icon(Icons.copy),
              onPressed: _copyNotes,
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          _buildPlayer(),
          const Divider(height: 1),
          if (showTabs)
            Padding(
              padding: const EdgeInsets.all(8),
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    label: Text('Transcript'),
                    icon: Icon(Icons.notes),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text('Summary'),
                    icon: Icon(Icons.auto_awesome),
                  ),
                ],
                selected: {_showSummary},
                onSelectionChanged: (s) =>
                    setState(() => _showSummary = s.first),
              ),
            ),
          Expanded(
            child: (showTabs && _showSummary) ? _buildSummary() : _buildNotes(),
          ),
        ],
      ),
    );
  }
}