import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku/services/settings_service.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('settings_service_'));
  tearDown(() => dir.deleteSync(recursive: true));

  File settingsFile() => File('${dir.path}/${SettingsService.fileName}');

  Future<SettingsService> open() async {
    final service = SettingsService();
    await service.init(directory: dir);
    return service;
  }

  test('changes persist and carry a version', () async {
    final settings = await open();
    settings.setThemeMode(AppThemeMode.amoled);
    settings.setBoardLayout(BoardLayout.classic);
    settings.setShowTimer(false);
    await settings.flush();

    final json =
        jsonDecode(settingsFile().readAsStringSync()) as Map<String, dynamic>;
    expect(json['version'], SettingsService.schemaVersion);

    final reopened = await open();
    expect(reopened.appThemeMode, AppThemeMode.amoled);
    expect(reopened.boardLayout, BoardLayout.classic);
    expect(reopened.showTimer, isFalse);
  });

  test('unknown or mistyped values fall back individually', () async {
    settingsFile().writeAsStringSync(
      jsonEncode({
        'themeMode': 'sepia',
        'appColor': 'teal',
        'showTimer': 'no',
        'hintLimit': 'nudgeOnly',
        'assistToggles': {'showConflicts': false, 'highlightRelated': 1},
      }),
    );
    final settings = await open();

    expect(settings.appThemeMode, AppThemeMode.system);
    expect(settings.appColor, AppColor.teal);
    expect(settings.showTimer, isTrue);
    expect(settings.hintLimit, HintLimit.nudgeOnly);
    expect(settings.assistToggles.showConflicts, isFalse);
    expect(settings.assistToggles.highlightRelated, isTrue);
    expect(settings.quarantinedFiles, isEmpty);
  });

  test('highlight strength persists, clamps and survives bad values', () async {
    final settings = await open();
    expect(
      settings.highlightStrength,
      SettingsService.defaultHighlightStrength,
    );
    settings.setHighlightStrength(0.8);
    await settings.flush();
    expect((await open()).highlightStrength, 0.8);

    settings.setHighlightStrength(7);
    expect(settings.highlightStrength, 1.0);
    // Let the pending save land before the file is overwritten below.
    await settings.flush();

    for (final bad in ['strong', null, double.nan]) {
      settingsFile().writeAsStringSync(
        jsonEncode({'highlightStrength': bad is double ? 'NaN' : bad}),
      );
      expect(
        (await open()).highlightStrength,
        SettingsService.defaultHighlightStrength,
      );
    }
  });

  test('a corrupt file is set aside and defaults are used', () async {
    settingsFile().writeAsStringSync('{"themeMode": "da');
    final settings = await open();

    expect(settings.appThemeMode, AppThemeMode.system);
    expect(settings.quarantinedFiles, hasLength(1));
  });

  test('applyJson replaces every value and saves', () async {
    final settings = await open();
    settings.setQuotesEnabled(false);
    var notified = 0;
    settings.addListener(() => notified++);

    await settings.applyJson({'appColor': 'rose'});

    expect(settings.appColor, AppColor.rose);
    // Missing keys reset to defaults rather than keeping local values.
    expect(settings.quotesEnabled, isTrue);
    expect(notified, 1);
    expect((await open()).appColor, AppColor.rose);
  });
}
