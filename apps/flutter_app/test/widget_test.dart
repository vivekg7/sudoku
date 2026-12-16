import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sudoku/main.dart';
import 'package:sudoku/services/settings_service.dart';
import 'package:sudoku/services/storage_service.dart';
import 'package:sudoku/services/training_storage_service.dart';
import 'package:sudoku/widgets/app_logo.dart';
import 'package:sudoku_core/sudoku_core.dart';

void main() {
  late Directory docsDir;

  setUp(() {
    // No platform plugins run under `flutter test`, so answer path_provider's
    // channel with a throwaway directory instead of the real documents folder.
    docsDir = Directory.systemTemp.createTempSync('sudoku_test_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => docsDir.path,
        );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    docsDir.deleteSync(recursive: true);
  });

  testWidgets('App renders home screen', (WidgetTester tester) async {
    final storage = StorageService();
    final settings = SettingsService();
    final trainingStorage = TrainingStorageService();
    // init() does real file I/O, which never completes inside testWidgets'
    // fake-async zone unless run under runAsync.
    await tester.runAsync(
      () => Future.wait([
        storage.init(),
        settings.init(),
        trainingStorage.init(),
      ]),
    );
    await tester.pumpWidget(
      SudokuApp(
        storage: storage,
        settings: settings,
        trainingStorage: trainingStorage,
      ),
    );
    expect(find.byType(AppLogo), findsOneWidget);
    expect(find.text('Select a difficulty'), findsOneWidget);
    for (final difficulty in Difficulty.values) {
      expect(find.text(difficulty.label), findsOneWidget);
    }
  });
}
