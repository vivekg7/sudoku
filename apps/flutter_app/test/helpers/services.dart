import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku/services/settings_service.dart';
import 'package:sudoku/services/storage_service.dart';

const _pathProvider = MethodChannel('plugins.flutter.io/path_provider');

/// Points path_provider at a throwaway directory for each test, since no
/// platform plugins run under `flutter test`. Call from `main()`.
void usePathProviderSandbox() {
  late Directory docsDir;
  setUp(() {
    docsDir = Directory.systemTemp.createTempSync('sudoku_test_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_pathProvider, (_) async => docsDir.path);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_pathProvider, null);
    docsDir.deleteSync(recursive: true);
  });
}

/// Initialised storage and settings, backed by the sandbox directory.
///
/// init() does real file I/O, which never completes inside testWidgets'
/// fake-async zone unless run under runAsync.
Future<(StorageService, SettingsService)> initServices(
  WidgetTester tester,
) async {
  final storage = StorageService();
  final settings = SettingsService();
  await tester.runAsync(() => Future.wait([storage.init(), settings.init()]));
  return (storage, settings);
}
