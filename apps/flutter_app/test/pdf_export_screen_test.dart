import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku/screens/pdf_export_screen.dart';
import 'package:sudoku/services/settings_service.dart';

void main() {
  testWidgets('fits a landscape phone screen without overflowing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(780, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(home: PdfExportScreen(settings: SettingsService())),
    );

    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('Generate PDF'),
      100,
      scrollable: find
          .ancestor(
            of: find.text('Generate Puzzles'),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Generate PDF'), findsOneWidget);
  });
}
