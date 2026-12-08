# audio_visual_notes_app

# AV Notes (Audio/Video Notes App)

A Flutter app (Android) that records video or audio and turns the speech into timestamped notes, running fully on the phone with no cloud APIs.


<i> Ever felt too bored to sit through a long lecture? Ever wished someone else would summarise it for you and spare you hours of monotony??
<br>
Well I did. That's why I made an app just for us "quickly-bored-yet-curious-to-learn" students.

That too it's completely offline (I hate to pay for APIs :)</i>

## Features

- Record video, or audio only (saved as 16 kHz mono WAV, which is what speech recognition wants)
- Offline transcription with Whisper (whisper.cpp through the `whisper_ggml` package), with a timestamp on every line
- Tap any line to jump to that moment in the recording
- Key-points summary: picks the most important transcript lines (no AI model needed)
- AI overview: a written summary of the whole recording, produced by Gemma 4 E2B running on the phone (`flutter_edge_ai`)
- Rename recordings and organise them into folders
- Everything is stored locally on the device

  {heads up though, the first AI summary will take some time as it downloads the language model. There won't be any issue with subsequent summaries. Also the summary feature is aimed at really large videos.}

## Concepts covered

- **Flutter basics:** screens and navigation, state with `setState`, dialogs, popup menus, tabs with `SegmentedButton`
- **Media:** `camera` for video, `record` for audio, `video_player` for playback and seeking
- **Local storage:** recordings and notes saved as JSON files in the app folder (`path_provider`)
- **On-device speech-to-text:** Whisper `base` model, downloaded once on first use, returning segments with start and end times
- **Extractive summarisation:** word-frequency scoring picks the top lines and keeps their timestamps
- **On-device LLM summarisation:** a long transcript is split into chunks, each chunk is summarised, then the summaries are summarised again (map-reduce) to fit the model's small context window
- **Resumable download:** the ~2.6 GB AI model downloads with HTTP range requests and continues after a dropped connection

## Project structure

```
lib/
  main.dart
  models/
    recording.dart               # Recording, Segment, Folder
  services/
    recording_store.dart         # save/load JSON
    transcription_service.dart   # Whisper transcription
    summary_service.dart         # key-points summary
    ai_summary_service.dart      # Gemma overview + model download
  screens/
    home_screen.dart             # list, folders, rename
    record_screen.dart           # video/audio recording
    detail_screen.dart           # playback, transcript, summary
```

## Requirements

- Android 11 or newer (minSdk 30) on a 64-bit phone
- Internet for the first-time model downloads (Whisper base is about 140 MB, Gemma about 2.6 GB); offline afterwards
- A phone with enough RAM for the Gemma model (several GB)

## Build

```
flutter pub get
flutter build apk --release --target-platform android-arm64
```

The APK is created at `build/app/outputs/flutter-apk/app-release.apk`.

## Notes and limitations

- Transcription language defaults to English (`TranscriptionService.language`).
- Summaries describe what is said; the visuals in a video are not analysed.
- Small on-device models can make mistakes, so treat summaries as drafts.
