import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Abstraction for local binary media caching (product photos & store logo).
abstract class MediaCacheStore {
  /// Synchronously returns cached bytes from the in-memory layer, if loaded.
  Uint8List? peek(String key);

  /// Reads cached bytes from memory or persistent disk storage.
  Future<Uint8List?> read(String key);

  /// Persists bytes into both memory and disk cache under [key].
  Future<void> write(String key, Uint8List bytes);

  /// Moves a cached entry from [oldKey] to [newKey] (used after offline R2 upload).
  Future<void> rename(String oldKey, String newKey);

  /// Removes a cached entry from memory and disk storage.
  Future<void> delete(String key);
}

class _BoundedMemoryCache {
  _BoundedMemoryCache({this.maxEntries = 120});

  final int maxEntries;
  final LinkedHashMap<String, Uint8List> _entries =
      LinkedHashMap<String, Uint8List>();

  Uint8List? get(String key) {
    final existing = _entries.remove(key);
    if (existing != null) {
      _entries[key] = existing;
    }
    return existing;
  }

  void put(String key, Uint8List bytes) {
    _entries.remove(key);
    _entries[key] = bytes;
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }

  Uint8List? remove(String key) => _entries.remove(key);
}

/// In-memory LRU media cache used on Web and lightweight tests.
class MemoryMediaCacheStore implements MediaCacheStore {
  MemoryMediaCacheStore({int maxEntries = 120})
    : _memory = _BoundedMemoryCache(maxEntries: maxEntries);

  final _BoundedMemoryCache _memory;

  @override
  Uint8List? peek(String key) => _memory.get(key);

  @override
  Future<Uint8List?> read(String key) async => _memory.get(key);

  @override
  Future<void> write(String key, Uint8List bytes) async {
    _memory.put(key, Uint8List.fromList(bytes));
  }

  @override
  Future<void> rename(String oldKey, String newKey) async {
    if (oldKey == newKey) return;
    final bytes = _memory.remove(oldKey);
    if (bytes != null) {
      _memory.put(newKey, bytes);
    }
  }

  @override
  Future<void> delete(String key) async {
    _memory.remove(key);
  }
}

/// Persistent file-backed media cache (`<appDocs>/eco_media/<key>`) with a
/// bounded in-memory LRU layer for flicker-free scrolling.
class FileMediaCacheStore implements MediaCacheStore {
  FileMediaCacheStore({
    this._directoryProvider,
    int maxMemoryEntries = 120,
  }) : _memory = _BoundedMemoryCache(maxEntries: maxMemoryEntries);

  final Future<Directory> Function()? _directoryProvider;
  final _BoundedMemoryCache _memory;
  Directory? _cacheDir;

  static String _sanitizeKey(String key) {
    return key.trim().replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  }

  Future<Directory> _resolveDir() async {
    final existing = _cacheDir;
    if (existing != null) return existing;
    final base = _directoryProvider != null
        ? await _directoryProvider()
        : await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'eco_media'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _cacheDir = dir;
    return dir;
  }

  Future<File> _fileFor(String key) async {
    final dir = await _resolveDir();
    return File(p.join(dir.path, _sanitizeKey(key)));
  }

  @override
  Uint8List? peek(String key) => _memory.get(key);

  @override
  Future<Uint8List?> read(String key) async {
    final inMemory = _memory.get(key);
    if (inMemory != null) return inMemory;
    try {
      final file = await _fileFor(key);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return null;
      _memory.put(key, bytes);
      return bytes;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String key, Uint8List bytes) async {
    final copy = Uint8List.fromList(bytes);
    _memory.put(key, copy);
    try {
      final file = await _fileFor(key);
      await file.writeAsBytes(copy, flush: true);
    } catch (_) {
      // Keep memory cache warm even if disk write fails.
    }
  }

  @override
  Future<void> rename(String oldKey, String newKey) async {
    if (oldKey == newKey) return;
    final bytes = _memory.remove(oldKey);
    if (bytes != null) {
      _memory.put(newKey, bytes);
    }
    try {
      final oldFile = await _fileFor(oldKey);
      final newFile = await _fileFor(newKey);
      if (await oldFile.exists()) {
        if (await newFile.exists()) {
          await newFile.delete();
        }
        await oldFile.rename(newFile.path);
      } else if (bytes != null) {
        await newFile.writeAsBytes(bytes, flush: true);
      }
    } catch (_) {
      if (bytes != null) {
        await write(newKey, bytes);
      }
    }
  }

  @override
  Future<void> delete(String key) async {
    _memory.remove(key);
    try {
      final file = await _fileFor(key);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Ignore missing/locked cache files.
    }
  }
}
