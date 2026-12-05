/// One transcribed line with its start/end time in milliseconds.
class Segment {
  final int startMs;
  final int endMs;
  final String text;

  const Segment({
    required this.startMs,
    required this.endMs,
    required this.text,
  });

  Map<String, dynamic> toJson() =>
      {'startMs': startMs, 'endMs': endMs, 'text': text};

  factory Segment.fromJson(Map<String, dynamic> json) => Segment(
        startMs: json['startMs'] as int,
        endMs: json['endMs'] as int,
        text: json['text'] as String,
      );
}

/// A saved video/audio recording plus its timestamped notes.
class Recording {
  final String id;
  String title;
  final String fileName; // stored inside the app documents directory
  final bool isVideo;
  final DateTime createdAt;
  final int durationMs;
  List<Segment> segments;
  List<Segment> keyPoints; // summary: the most important transcript lines
  String? summaryText; // summary: AI-written overview of the whole recording
  String? folderId; // null = main list
  bool transcribed;

  Recording({
    required this.id,
    required this.title,
    required this.fileName,
    required this.isVideo,
    required this.createdAt,
    required this.durationMs,
    List<Segment>? segments,
    List<Segment>? keyPoints,
    this.summaryText,
    this.folderId,
    this.transcribed = false,
  })  : segments = segments ?? [],
        keyPoints = keyPoints ?? [];

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'fileName': fileName,
        'isVideo': isVideo,
        'createdAt': createdAt.toIso8601String(),
        'durationMs': durationMs,
        'transcribed': transcribed,
        'summaryText': summaryText,
        'folderId': folderId,
        'segments': segments.map((s) => s.toJson()).toList(),
        'keyPoints': keyPoints.map((s) => s.toJson()).toList(),
      };

  factory Recording.fromJson(Map<String, dynamic> json) => Recording(
        id: json['id'] as String,
        title: json['title'] as String,
        fileName: json['fileName'] as String,
        isVideo: json['isVideo'] as bool,
        createdAt: DateTime.parse(json['createdAt'] as String),
        durationMs: json['durationMs'] as int,
        transcribed: (json['transcribed'] as bool?) ?? false,
        summaryText: json['summaryText'] as String?,
        folderId: json['folderId'] as String?,
        segments: ((json['segments'] as List<dynamic>?) ?? [])
            .map((e) => Segment.fromJson(e as Map<String, dynamic>))
            .toList(),
        keyPoints: ((json['keyPoints'] as List<dynamic>?) ?? [])
            .map((e) => Segment.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

String _two(int n) => n.toString().padLeft(2, '0');

/// 75000 -> "01:15", 3725000 -> "1:02:05"
String formatDuration(int ms) {
  final total = ms ~/ 1000;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  return h > 0 ? '$h:${_two(m)}:${_two(s)}' : '${_two(m)}:${_two(s)}';
}

String formatDateTime(DateTime d) =>
    '${d.year}-${_two(d.month)}-${_two(d.day)} ${_two(d.hour)}:${_two(d.minute)}';
class Folder {
  final String id;
  String name;
  Folder({required this.id, required this.name});

  Map<String, dynamic> toJson() => {'id': id, 'name': name};

  factory Folder.fromJson(Map<String, dynamic> json) =>
      Folder(id: json['id'] as String, name: json['name'] as String);
}