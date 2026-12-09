import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../models/inbox_item.dart';
import 'db.dart';

/// The Smart Inbox: quick capture first, filing later. Everything is local;
/// files are copied into the app's own folder so they survive the original
/// being moved or deleted.
class InboxStore extends ChangeNotifier {
  InboxStore._();
  static final InboxStore instance = InboxStore._();

  final List<InboxItem> _items = [];
  int _nextId = 1;

  /// Newest first.
  List<InboxItem> get all {
    final l = List<InboxItem>.from(_items);
    l.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return l;
  }

  List<InboxItem> get fresh =>
      all.where((i) => i.status == InboxStatus.fresh).toList();

  int get freshCount => _items.where((i) => i.status == InboxStatus.fresh).length;

  int newId() => _nextId++;

  InboxItem? byId(int id) {
    for (final i in _items) {
      if (i.id == id) return i;
    }
    return null;
  }

  Future<void> load() async {
    try {
      _nextId = await Db.instance.getInt('inbox_next', 1);
      _items
        ..clear()
        ..addAll((await Db.instance.all('inbox')).map(InboxItem.fromJson));
      final maxId = _items.fold<int>(0, (m, e) => e.id > m ? e.id : m);
      if (_nextId <= maxId) _nextId = maxId + 1;
    } catch (e) {
      debugPrint('Could not read inbox: $e');
    }
    notifyListeners();
  }

  Future<void> _save(InboxItem i) async {
    final idx = _items.indexWhere((x) => x.id == i.id);
    if (idx < 0) {
      _items.add(i);
    } else {
      _items[idx] = i;
    }
    notifyListeners();
    await Db.instance.put('inbox', i.id, i.toJson());
    await Db.instance.setInt('inbox_next', _nextId);
  }

  Future<InboxItem> addText(String text, {InboxKind kind = InboxKind.text}) async {
    final item = InboxItem(
      id: newId(),
      kind: kind,
      text: text.trim(),
      createdAt: DateTime.now(),
    );
    await _save(item);
    return item;
  }

  /// Copies [bytes] into the app folder and captures it.
  Future<InboxItem> addFile({
    required Uint8List bytes,
    required String name,
    required String mime,
    required InboxKind kind,
    String text = '',
  }) async {
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory(p.join(dir.path, 'inbox'));
    await folder.create(recursive: true);
    final id = newId();
    final safe = name.replaceAll(RegExp(r'[^\w.\-]'), '_');
    final file = File(p.join(folder.path, '${id}_$safe'));
    await file.writeAsBytes(bytes, flush: true);
    final item = InboxItem(
      id: id,
      kind: kind,
      text: text.trim(),
      filePath: file.path,
      mime: mime,
      createdAt: DateTime.now(),
    );
    await _save(item);
    return item;
  }

  Future<void> update(InboxItem i) => _save(i);

  Future<void> dismiss(int id) async {
    final i = byId(id);
    if (i != null) await _save(i.copyWith(status: InboxStatus.dismissed));
  }

  Future<void> markProcessed(int id) async {
    final i = byId(id);
    if (i != null) await _save(i.copyWith(status: InboxStatus.processed));
  }

  /// Deletes the item and its local file copy.
  Future<void> remove(int id) async {
    final i = byId(id);
    _items.removeWhere((x) => x.id == id);
    notifyListeners();
    await Db.instance.delete('inbox', id);
    final path = i?.filePath;
    if (path != null) {
      try {
        final f = File(path);
        if (await f.exists()) await f.delete();
      } catch (e) {
        debugPrint('Could not delete inbox file: $e');
      }
    }
  }
}
