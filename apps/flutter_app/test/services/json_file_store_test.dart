import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku/services/json_file_store.dart';

Map<String, dynamic> _identity(Map<String, dynamic> json) => json;

void main() {
  late Directory dir;
  late JsonFileStore store;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('json_file_store_');
    store = JsonFileStore(dir, 'data.json');
  });

  tearDown(() => dir.deleteSync(recursive: true));

  List<String> names() =>
      dir.listSync().map((e) => e.uri.pathSegments.last).toList()..sort();

  test('missing file loads as null without quarantine', () async {
    expect(await store.load(_identity), isNull);
    expect(store.quarantinedPath, isNull);
  });

  test('write then load round-trips and leaves no temp file', () async {
    expect(await store.write({'a': 1}), isTrue);
    expect(await store.load(_identity), {'a': 1});
    expect(names(), ['data.json']);
  });

  test('writes are serialized and the last one wins', () async {
    final futures = [
      for (var i = 0; i < 20; i++) store.write({'n': i}),
    ];
    final results = await Future.wait(futures);

    expect(results, everyElement(isTrue));
    expect(jsonDecode(store.file.readAsStringSync()), {'n': 19});
  });

  test('a write overwrites the previous file atomically', () async {
    await store.write({'v': 1});
    await store.write({'v': 2});
    expect(await store.load(_identity), {'v': 2});
    expect(names(), ['data.json']);
  });

  test('unparseable file is moved aside, not lost', () async {
    store.file.writeAsStringSync('{"truncated": [1, 2');

    expect(await store.load(_identity), isNull);

    final path = store.quarantinedPath;
    expect(path, isNotNull);
    expect(path, contains('data.json.corrupt-'));
    expect(File(path!).readAsStringSync(), '{"truncated": [1, 2');
    expect(store.file.existsSync(), isFalse);

    // The next save cannot clobber the quarantined copy.
    await store.write({'fresh': true});
    expect(File(path).existsSync(), isTrue);
  });

  test('a top level that is not an object is quarantined', () async {
    store.file.writeAsStringSync('[1, 2, 3]');
    expect(await store.load(_identity), isNull);
    expect(store.quarantinedPath, isNotNull);
  });

  test('a parse function that throws quarantines the file', () async {
    store.file.writeAsStringSync('{"x": 1}');
    final value = await store.load<int>((json) => throw StateError('bad'));
    expect(value, isNull);
    expect(store.quarantinedPath, isNotNull);
  });

  test('a partial read copies the original aside and keeps it', () async {
    store.file.writeAsStringSync('{"items": [1, "x", 3]}');

    final value = await store.load(
      (json) => (json['items'] as List).whereType<int>().toList(),
      isPartial: (items) => items.length < 3,
    );

    expect(value, [1, 3]);
    expect(store.quarantinedPath, isNotNull);
    expect(store.file.existsSync(), isTrue);
    expect(
      File(store.quarantinedPath!).readAsStringSync(),
      '{"items": [1, "x", 3]}',
    );
  });

  test('large files are decoded in a background isolate', () async {
    final big = {
      'items': [
        for (var i = 0; i < 20000; i++) {'i': i, 'pad': 'xxxxxxxx'},
      ],
    };
    store.file.writeAsStringSync(jsonEncode(big));
    expect(
      store.file.lengthSync(),
      greaterThan(JsonFileStore.isolateThresholdBytes),
    );

    final count = await store.load((json) => (json['items'] as List).length);
    expect(count, 20000);
  });

  test('write reports failure instead of throwing', () async {
    // A directory where the file should be makes the rename fail.
    Directory('${dir.path}/blocked.json').createSync();
    final blocked = JsonFileStore(dir, 'blocked.json');
    expect(await blocked.write({'a': 1}), isFalse);
    // The queue keeps working after a failure.
    expect(await store.write({'a': 1}), isTrue);
  });
}
