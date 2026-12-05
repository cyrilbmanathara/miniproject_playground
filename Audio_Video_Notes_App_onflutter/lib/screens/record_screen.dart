import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart'
    show AudioRecorder, RecordConfig, AudioEncoder;

import '../models/recording.dart';

/// Records either video (camera + mic) or audio only (16 kHz mono WAV,
/// which is exactly what Whisper wants). Pops with a [Recording] when stopped.
class RecordScreen extends StatefulWidget {
  final bool isVideo;
  const RecordScreen({super.key, required this.isVideo});

  @override
  State<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<RecordScreen> {
  CameraController? _camera;
  final AudioRecorder _recorder = AudioRecorder();
  final Stopwatch _clock = Stopwatch();
  Timer? _ticker;
  bool _recording = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.isVideo) _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw 'No camera found';
      final cam = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller =
          CameraController(cam, ResolutionPreset.medium, enableAudio: true);
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _camera = controller);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not start camera: $e');
    }
  }

  Future<void> _toggle() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_recording) {
        await _stop();
      } else {
        await _start();
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start() async {
    if (widget.isVideo) {
      final cam = _camera;
      if (cam == null) return;
      await cam.startVideoRecording();
    } else {
      if (!await _recorder.hasPermission()) {
        throw 'Microphone permission denied';
      }
      final tmp = await getTemporaryDirectory();
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 16000,
          numChannels: 1,
        ),
        path: '${tmp.path}/rec_${DateTime.now().millisecondsSinceEpoch}.wav',
      );
    }
    _clock
      ..reset()
      ..start();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
    setState(() => _recording = true);
  }

  Future<void> _stop() async {
    _ticker?.cancel();
    _clock.stop();
    final durationMs = _clock.elapsedMilliseconds;

    final String? tempPath;
    if (widget.isVideo) {
      final file = await _camera!.stopVideoRecording();
      tempPath = file.path;
    } else {
      tempPath = await _recorder.stop();
    }
    if (tempPath == null) throw 'Recording failed';

    // Move the file from the temp/cache folder into permanent app storage.
    final docs = await getApplicationDocumentsDirectory();
    final now = DateTime.now();
    final id = now.millisecondsSinceEpoch.toString();
    final fileName = '$id.${widget.isVideo ? 'mp4' : 'wav'}';
    await File(tempPath).copy('${docs.path}/$fileName');
    await File(tempPath).delete();

    final rec = Recording(
      id: id,
      title: '${widget.isVideo ? 'Video' : 'Audio'} ${formatDateTime(now)}',
      fileName: fileName,
      isVideo: widget.isVideo,
      createdAt: now,
      durationMs: durationMs,
    );
    if (!mounted) return;
    setState(() => _recording = false);
    Navigator.pop(context, rec);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _camera?.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Widget _buildPreview() {
    if (!widget.isVideo) {
      return Center(
        child: Icon(
          _recording ? Icons.mic : Icons.mic_none,
          size: 120,
          color: _recording ? Colors.red : null,
        ),
      );
    }
    final cam = _camera;
    if (cam == null) {
      return Center(
        child: _error == null
            ? const CircularProgressIndicator()
            : const SizedBox.shrink(),
      );
    }
    return Center(child: CameraPreview(cam));
  }

  @override
  Widget build(BuildContext context) {
    final ready = !widget.isVideo || _camera != null;
    return PopScope(
      canPop: !_recording, // don't lose a recording to an accidental back press
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.isVideo ? 'Record video' : 'Record audio'),
        ),
        body: Column(
          children: [
            Expanded(child: _buildPreview()),
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                formatDuration(_clock.elapsedMilliseconds),
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: FloatingActionButton.large(
                backgroundColor: _recording ? Colors.red : null,
                onPressed: (ready && !_busy) ? _toggle : null,
                child: Icon(
                  _recording ? Icons.stop : Icons.fiber_manual_record,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
