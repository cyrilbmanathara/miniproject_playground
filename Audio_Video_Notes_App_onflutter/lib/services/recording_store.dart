import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/recording.dart';

/// Keeps recordings (media files + a JSON index) in the app documents folder.
class RecordingStore {
  Future<Directory> get _dir => getApplicationDocumentsDirectory();

  Future<File> get _indexFile async =>
      File('${(await _dir).path}/recordings.json');

  Future<String> pathFor(String fileName) async =>
      '${(await _dir).path}/$fileName';

  Future<List<Recording>> load() async {
    final file = await _indexFile;
    if (!await file.exists()) return [];
    try {
      final data = jsonDecode(await file.readAsString()) as List<dynamic>;
      return data
          .map((e) => Recording.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> save(List<Recording> items) async {
    final file = await _indexFile;
    await file.writeAsString(
      jsonEncode(items.map((r) => r.toJson()).toList()),
    );
  }
  Future<File> get _foldersFile async =>
      File('${(await _dir).path}/folders.json');

  Future<List<Folder>> loadFolders() async {
    final file = await _foldersFile;
    if (!await file.exists()) return [];
    try {
      final data = jsonDecode(await file.readAsString()) as List<dynamic>;
      return data
          .map((e) => Folder.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveFolders(List<Folder> folders) async {
    final file = await _foldersFile;
    await file.writeAsString(
      jsonEncode(folders.map((f) => f.toJson()).toList()),
    );
  }
  Future<void> deleteMedia(Recording r) async {
    final f = File(await pathFor(r.fileName));
    if (await f.exists()) await f.delete();
  }
}
