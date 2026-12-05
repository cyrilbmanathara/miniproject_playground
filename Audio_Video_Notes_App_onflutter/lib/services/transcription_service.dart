import 'dart:io';

import 'package:whisper_ggml/whisper_ggml.dart';

import '../models/recording.dart';

/// Offline speech-to-text using Whisper (whisper.cpp) running on the phone.
///
/// Tweak these two constants to experiment:
///  - model: tiny (fastest) < base < small (most accurate, slowest)
///  - language: 'en', 'hi', ... or 'auto' to let Whisper detect it
class TranscriptionService {
  static const WhisperModel model = WhisperModel.base;
  static const String language = 'en';

  // Any real model file is bigger than this; a smaller one is a broken download.
  static const int _minModelBytes = 60 * 1024 * 1024;

  final WhisperController _whisper = WhisperController();

  Future<List<Segment>> transcribe(
    String audioPath, {
    void Function(double percent)? onProgress,
  }) async {
    final audio = File(audioPath);
    if (!await audio.exists() || await audio.length() < 1000) {
      throw 'Audio file is missing or empty: $audioPath';
    }

    // Make sure the model is really on the phone (and not a partial download).
    final modelPath = await _whisper.getPath(model);
    final modelFile = File(modelPath);
    if (await modelFile.exists() && await modelFile.length() < _minModelBytes) {
      await modelFile.delete();
    }
    if (!await modelFile.exists()) {
      try {
        await _whisper.downloadModel(model);
      } catch (e) {
        throw 'Model download failed: $e (is the phone online?)';
      }
    }
    if (!await modelFile.exists() ||
        await modelFile.length() < _minModelBytes) {
      throw 'Model file is missing or incomplete at $modelPath. '
          'Check the internet connection and the INTERNET permission.';
    }

    final result = await _whisper.transcribe(
      model: model,
      audioPath: audioPath,
      lang: language,
      withSegments: true,
      onProgress: (p) => onProgress?.call(p.toDouble()),
    );

    final modelMb = (await modelFile.length()) ~/ (1024 * 1024);
    final audioKb = (await audio.length()) ~/ 1024;
    if (result == null) {
      throw 'Whisper returned no result. Model file: $modelMb MB, '
          'audio: $audioKb KB (${audioPath.split('.').last}).';
    }

    final raw = result.transcription.segments ?? [];
    if (raw.isEmpty) {
      throw 'Whisper found no speech segments. Model: $modelMb MB, '
          'audio: $audioKb KB.';
    }

    return raw
        .map((s) => Segment(
              startMs: s.fromTs.inMilliseconds,
              endMs: s.toTs.inMilliseconds,
              text: s.text.trim(),
            ))
        .where((s) => s.text.isNotEmpty)
        .toList();
  }
}