import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku/app_version.dart';

void main() {
  test('appVersion matches the pubspec version name', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final name = RegExp(
      r'^version:\s*([0-9.]+)\+',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1);
    expect(appVersion, name);
  });
}
