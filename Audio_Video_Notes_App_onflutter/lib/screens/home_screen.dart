import 'package:flutter/material.dart';

import '../models/recording.dart';
import '../services/recording_store.dart';
import 'detail_screen.dart';
import 'record_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _store = RecordingStore();
  List<Recording> _items = [];
  bool _loading = true;
  List<Folder> _folders = [];
  Folder? _currentFolder; // null = main list

  @override
  void initState() {
    super.initState();
    _load();
  }

    Future<void> _load() async {
    final items = await _store.load();
    final folders = await _store.loadFolders();
    items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    if (!mounted) return;
    setState(() {
      _items = items;
      _folders = folders;
      _loading = false;
    });
  }

  Future<void> _record({required bool video}) async {
    final rec = await Navigator.push<Recording>(
      context,
      MaterialPageRoute(builder: (_) => RecordScreen(isVideo: video)),
    );
    if (rec == null || !mounted) return;
    rec.folderId = _currentFolder?.id;
    setState(() => _items.insert(0, rec));
    await _store.save(_items);
  }

  Future<void> _open(Recording r) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DetailScreen(
          recording: r,
          store: _store,
          onChanged: () => _store.save(_items),
        ),
      ),
    );
    if (mounted) setState(() {});
  }
  Future<String?> _askName(String title, {String initial = ''}) async {
    final controller = TextEditingController(text: initial);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    return (name == null || name.isEmpty) ? null : name;
  }

  Future<void> _rename(Recording r) async {
    final name = await _askName('Rename', initial: r.title);
    if (name == null || !mounted) return;
    setState(() => r.title = name);
    await _store.save(_items);
  }

  Future<void> _newFolder() async {
    final name = await _askName('New folder');
    if (name == null || !mounted) return;
    setState(() => _folders.add(
          Folder(id: DateTime.now().millisecondsSinceEpoch.toString(), name: name),
        ));
    await _store.saveFolders(_folders);
  }

  Future<void> _renameFolder(Folder f) async {
    final name = await _askName('Rename folder', initial: f.name);
    if (name == null || !mounted) return;
    setState(() => f.name = name);
    await _store.saveFolders(_folders);
  }

  Future<void> _deleteFolder(Folder f) async {
    // Recordings inside go back to the main list; nothing is deleted.
    setState(() {
      for (final r in _items) {
        if (r.folderId == f.id) r.folderId = null;
      }
      _folders.remove(f);
      if (_currentFolder == f) _currentFolder = null;
    });
    await _store.save(_items);
    await _store.saveFolders(_folders);
  }

  Future<void> _moveTo(Recording r) async {
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Move to'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, ''),
            child: const Text('Main list (no folder)'),
          ),
          for (final f in _folders)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, f.id),
              child: Text(f.name),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => r.folderId = picked.isEmpty ? null : picked);
    await _store.save(_items);
  }

  Widget _folderTile(Folder f) {
    final n = _items.where((r) => r.folderId == f.id).length;
    return ListTile(
      leading: const Icon(Icons.folder),
      title: Text(f.name),
      subtitle: Text('$n recording${n == 1 ? '' : 's'}'),
      trailing: PopupMenuButton<String>(
        onSelected: (v) => v == 'rename' ? _renameFolder(f) : _deleteFolder(f),
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'rename', child: Text('Rename')),
          PopupMenuItem(value: 'delete', child: Text('Delete folder')),
        ],
      ),
      onTap: () => setState(() => _currentFolder = f),
    );
  }

  Widget _recordingTile(Recording r) {
    return ListTile(
      leading: Icon(r.isVideo ? Icons.videocam : Icons.mic),
      title: Text(r.title),
      subtitle: Text(
        '${formatDateTime(r.createdAt)} · ${formatDuration(r.durationMs)}'
        '${r.transcribed ? ' · transcribed' : ''}',
      ),
      trailing: PopupMenuButton<String>(
        onSelected: (v) {
          if (v == 'rename') _rename(r);
          if (v == 'move') _moveTo(r);
          if (v == 'delete') _delete(r);
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'rename', child: Text('Rename')),
          if (_folders.isNotEmpty)
            const PopupMenuItem(value: 'move', child: Text('Move to folder')),
          const PopupMenuItem(value: 'delete', child: Text('Delete')),
        ],
      ),
      onTap: () => _open(r),
    );
  }
  Future<void> _delete(Recording r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete recording?'),
        content: Text('"${r.title}" and its notes will be removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _store.deleteMedia(r);
    if (!mounted) return;
    setState(() => _items.remove(r));
    await _store.save(_items);
  }

    @override
  Widget build(BuildContext context) {
    final folder = _currentFolder;
    final shown = _items.where((r) => r.folderId == folder?.id).toList();
    final count = (folder == null ? _folders.length : 0) + shown.length;

    return PopScope(
      canPop: folder == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _currentFolder = null);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(folder?.name ?? 'AV Notes'),
          leading: folder == null
              ? null
              : IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => setState(() => _currentFolder = null),
                ),
          actions: [
            if (folder == null)
              IconButton(
                tooltip: 'New folder',
                icon: const Icon(Icons.create_new_folder_outlined),
                onPressed: _newFolder,
              ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : count == 0
                ? const Center(child: Text('Nothing here yet'))
                : ListView(
                    children: [
                      if (folder == null)
                        for (final f in _folders) _folderTile(f),
                      for (final r in shown) _recordingTile(r),
                    ],
                  ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _record(video: true),
                    icon: const Icon(Icons.videocam),
                    label: const Text('Record video'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => _record(video: false),
                    icon: const Icon(Icons.mic),
                    label: const Text('Record audio'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
