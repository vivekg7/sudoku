import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

/// One JSON file in the app's data directory, read and written safely.
///
/// - **Atomic writes**: data goes to `<name>.tmp`, is flushed to disk, then
///   renamed over the real file, so a crash or a full disk mid-write leaves
///   the previous version intact instead of a truncated file.
/// - **Serialized writes**: writes run one at a time in call order, and a
///   write queued behind another only stores the newest data, so bursts
///   (several lifecycle events in a row) cost one or two disk writes.
/// - **No silent data loss on read**: a file that cannot be parsed is moved
///   aside as `<name>.corrupt-<timestamp>` before the app starts over, and
///   one that only partly parsed is copied aside, so the next save never
///   destroys the only copy. [quarantinedPath] tells the UI to say so.
/// - **Off the UI isolate**: large files are decoded in a background
///   isolate so startup does not stall on a long history.
class JsonFileStore {
  JsonFileStore(this.directory, this.fileName);

  /// Directory holding the file; injectable so tests can use a temp dir.
  final Directory directory;

  /// File name within [directory].
  final String fileName;

  /// Files at least this large are decoded in a background isolate. Below
  /// it, spawning the isolate costs more than the decode.
  static const isolateThresholdBytes = 64 * 1024;

  /// Where the file was moved or copied because it could not be fully read
  /// by [load], or null when it read cleanly.
  String? quarantinedPath;

  Future<bool> _tail = Future.value(true);
  String? _pending;
  bool _lastWriteOk = true;

  File get file => File('${directory.path}${Platform.pathSeparator}$fileName');

  /// Reads and parses the file.
  ///
  /// Returns null when the file does not exist or could not be parsed at
  /// all; in the latter case it is moved aside first (see
  /// [quarantinedPath]). When [isPartial] reports that [parse] had to skip
  /// some of the data, the original is copied aside before it can be
  /// overwritten.
  ///
  /// [parse] may run in another isolate, so it must not capture anything
  /// that cannot be sent between isolates: pass a static function or a
  /// closure without captures, and apply the result on the caller's side.
  Future<T?> load<T>(
    T Function(Map<String, dynamic> json) parse, {
    bool Function(T value)? isPartial,
  }) async {
    final source = file;
    if (!await source.exists()) return null;
    try {
      final text = await source.readAsString();
      final T value = text.length < isolateThresholdBytes
          ? _decode(text, parse)
          : await _decodeInBackground(text, parse);
      if (isPartial?.call(value) ?? false) await _setAside(move: false);
      return value;
    } catch (e) {
      debugPrint('Could not read $fileName, setting it aside: $e');
      await _setAside(move: true);
      return null;
    }
  }

  // Static so the isolate closure cannot capture `this`, which holds
  // futures and so cannot be sent.
  static Future<T> _decodeInBackground<T>(
    String text,
    T Function(Map<String, dynamic>) parse,
  ) => Isolate.run(() => _decode(text, parse));

  static T _decode<T>(String text, T Function(Map<String, dynamic>) parse) {
    final json = jsonDecode(text);
    if (json is! Map<String, dynamic>) {
      throw const FormatException('Top level is not a JSON object');
    }
    return parse(json);
  }

  Future<void> _setAside({required bool move}) async {
    // Colons are not allowed in Windows file names.
    final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(':', '-');
    final target = '${file.path}.corrupt-$stamp';
    try {
      if (move) {
        await file.rename(target);
      } else {
        await file.copy(target);
      }
      quarantinedPath = target;
    } catch (e) {
      debugPrint('Could not set $fileName aside: $e');
    }
  }

  /// Encodes [json] now and writes it after any writes already queued.
  ///
  /// The returned future completes once this data (or newer data from a
  /// later call) is on disk, with false if that write failed. It never
  /// throws, so callers may fire and forget.
  Future<bool> write(Object? json) {
    _pending = jsonEncode(json);
    return _tail = _tail.then((_) => _writePending());
  }

  /// Completes when every queued write has finished.
  Future<void> flush() => _tail;

  Future<bool> _writePending() async {
    final data = _pending;
    // A later write already stored newer data on this one's turn.
    if (data == null) return _lastWriteOk;
    _pending = null;
    final temp = File('${file.path}.tmp');
    try {
      await directory.create(recursive: true);
      await temp.writeAsString(data, flush: true);
      await temp.rename(file.path);
      return _lastWriteOk = true;
    } catch (e) {
      debugPrint('Could not write $fileName: $e');
      return _lastWriteOk = false;
    }
  }
}
