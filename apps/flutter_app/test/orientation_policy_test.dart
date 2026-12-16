import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku/main.dart';

void main() {
  /// Pumps an [OrientationPolicy] on a display of [physicalSize] pixels at
  /// [dpr], and returns every orientation list it asked the platform for.
  Future<List<Object?>> requestedOrientations(
    WidgetTester tester, {
    required Size physicalSize,
    required double dpr,
  }) async {
    final calls = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          calls.add(call.arguments);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    tester.view.display.size = physicalSize;
    tester.view.display.devicePixelRatio = dpr;
    addTearDown(tester.view.display.reset);

    await tester.pumpWidget(const OrientationPolicy(child: SizedBox.shrink()));
    return calls;
  }

  testWidgets('phones are locked to portrait', (tester) async {
    final calls = await requestedOrientations(
      tester,
      physicalSize: const Size(1080, 2400),
      dpr: 3,
    );
    expect(calls, [
      ['DeviceOrientation.portraitUp'],
    ]);
  });

  testWidgets('tablets may rotate', (tester) async {
    final calls = await requestedOrientations(
      tester,
      physicalSize: const Size(2560, 1600),
      dpr: 2,
    );
    expect(calls, [<String>[]]);
  });
}
