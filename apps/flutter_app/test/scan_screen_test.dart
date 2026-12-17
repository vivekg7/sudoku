import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku/screens/game_screen.dart';
import 'package:sudoku/screens/scan_screen.dart';
import 'package:sudoku/services/settings_service.dart';
import 'package:sudoku/services/storage_service.dart';
import 'package:sudoku/state/game_state.dart';
import 'package:sudoku/theme/app_theme.dart';
import 'package:sudoku/widgets/number_pad.dart';
import 'package:sudoku_core/sudoku_core.dart';

// The classic puzzle from Wikipedia's Sudoku article: one solution.
const _unique =
    '530070000600195000098000060800060003400803001700020006060000280000419005000080079';
const _uniqueSolution =
    '534678912672195348198342567859761423426853791713924856961537284287419635345286179';

void main() {
  group('parsePuzzleCode', () {
    test('reads the S<difficulty><81 cells> format printed in PDFs', () {
      final code = parsePuzzleCode('S3$_unique');
      expect(code.difficulty, Difficulty.values[3]);
      expect(code.board.toFlatString(), _unique);
    });

    test('accepts a bare 81-cell string without a difficulty', () {
      final code = parsePuzzleCode(_unique.replaceAll('0', '.'));
      expect(code.difficulty, isNull);
      expect(code.board.toFlatString(), _unique);
    });

    test('ignores whitespace and line breaks in pasted codes', () {
      final spaced =
          ' S1${_unique.substring(0, 40)}\n${_unique.substring(40)} ';
      expect(parsePuzzleCode(spaced).board.toFlatString(), _unique);
    });

    test('rejects empty input', () {
      expect(() => parsePuzzleCode('  '), throwsA(isA<PuzzleCodeException>()));
    });

    test('rejects codes of the wrong length', () {
      expect(
        () => parsePuzzleCode('S1123'),
        throwsA(
          isA<PuzzleCodeException>().having(
            (e) => e.message,
            'message',
            contains('got 5 characters'),
          ),
        ),
      );
    });

    test('rejects an unknown difficulty digit', () {
      expect(
        () => parsePuzzleCode('S9$_unique'),
        throwsA(isA<PuzzleCodeException>()),
      );
      expect(
        () => parsePuzzleCode('SX$_unique'),
        throwsA(isA<PuzzleCodeException>()),
      );
    });

    test('rejects letters in the grid instead of crashing', () {
      final bad = 'S1x${_unique.substring(1)}';
      expect(() => parsePuzzleCode(bad), throwsA(isA<PuzzleCodeException>()));
    });

    test('rejects URLs and other QR codes', () {
      expect(
        () => parsePuzzleCode('https://example.com/'),
        throwsA(isA<PuzzleCodeException>()),
      );
    });
  });

  group('puzzleFromCode', () {
    test('solves a uniquely solvable puzzle', () {
      final puzzle = puzzleFromCode('S2$_unique');
      expect(puzzle.difficulty, Difficulty.values[2]);
      expect(puzzle.initialBoard.toFlatString(), _unique);
      expect(puzzle.board.toFlatString(), _unique);
      expect(puzzle.solution.toFlatString(), _uniqueSolution);
      expect(puzzle.solveResult, isNotNull);
    });

    test('grades a bare puzzle string with the solver', () {
      final puzzle = puzzleFromCode(_unique);
      expect(
        puzzle.difficulty,
        Solver().solve(Board.fromString(_unique)).difficulty,
      );
    });

    test('round-trips the QR code of a generated PDF puzzle', () {
      final generated = PuzzleGenerator(random: Random(7))
          .generate(Difficulty.easy)!;
      // Same expression as PdfService builds its qrData from.
      final qr =
          'S${Difficulty.easy.index}${generated.initialBoard.toFlatString()}';

      final puzzle = puzzleFromCode(qr);
      expect(puzzle.difficulty, Difficulty.easy);
      expect(puzzle.solution.toFlatString(), generated.solution.toFlatString());
    });

    test('rejects a puzzle with more than one solution', () {
      final sparse = '1${'0' * 80}';
      expect(
        () => puzzleFromCode(sparse),
        throwsA(
          isA<PuzzleCodeException>().having(
            (e) => e.message,
            'message',
            contains('more than one solution'),
          ),
        ),
      );
    });

    test('rejects a puzzle with no solution', () {
      // No rule is broken, but R1C9 has no candidate left: 1-8 are in its
      // row and 9 is in its column.
      final cells = '123456780${'0' * 36}000000009${'0' * 27}';
      expect(Board.fromString(cells).isValid, isTrue);
      expect(
        () => puzzleFromCode(cells),
        throwsA(
          isA<PuzzleCodeException>().having(
            (e) => e.message,
            'message',
            contains('no solution'),
          ),
        ),
      );
    });

    test('rejects a grid that breaks the rules', () {
      final clash = '55${_unique.substring(2)}';
      expect(
        () => puzzleFromCode(clash),
        throwsA(
          isA<PuzzleCodeException>().having(
            (e) => e.message,
            'message',
            contains('appears twice'),
          ),
        ),
      );
    });
  });

  group('ScanScreen without a live camera', () {
    final desktop = TargetPlatformVariant.only(TargetPlatform.macOS);

    Widget app() => MaterialApp(
      home: ScanScreen(storage: StorageService(), settings: SettingsService()),
    );

    testWidgets('offers image, paste and manual entry, not the camera', (
      tester,
    ) async {
      await tester.pumpWidget(app());

      expect(find.text('Enter puzzle code'), findsOneWidget);
      expect(find.text('Open image…'), findsOneWidget);
      expect(find.byTooltip('Paste'), findsOneWidget);
      expect(find.text('Camera'), findsNothing);
      expect(find.text('Manual'), findsNothing);
    }, variant: desktop);

    testWidgets('pastes the clipboard into the code field', (tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => call.method == 'Clipboard.getData'
            ? <String, dynamic>{'text': '  S1$_unique\n'}
            : null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      await tester.pumpWidget(app());
      await tester.tap(find.byTooltip('Paste'));
      await tester.pump();

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'S1$_unique');
    }, variant: desktop);

    testWidgets('shows why a code is rejected', (tester) async {
      await tester.pumpWidget(app());
      await tester.enterText(find.byType(TextField), 'not a puzzle');
      await tester.runAsync(() async {
        await tester.tap(find.text('Play'));
        // Let the compute() isolate finish.
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await tester.pump();

      expect(find.textContaining('Not a puzzle code'), findsOneWidget);
    }, variant: desktop);
  });

  group('Grid mode', () {
    final desktop = TargetPlatformVariant.only(TargetPlatform.macOS);

    Widget app() => MaterialApp(
      theme: buildAppTheme(Colors.blue, Brightness.light),
      home: ScanScreen(storage: StorageService(), settings: SettingsService()),
    );

    /// Switches to Grid and types [givens] into the board through the
    /// entry state, as the number pad would.
    Future<GameState> typeIn(WidgetTester tester, String givens) async {
      await tester.pumpWidget(app());
      await tester.tap(find.text('Grid'));
      await tester.pump();
      final state = tester.widget<NumberPad>(find.byType(NumberPad)).gameState;
      for (var i = 0; i < 81; i++) {
        final digit = int.parse(givens[i]);
        if (digit == 0) continue;
        state.selectCell(i ~/ 9, i % 9);
        state.enterValue(digit);
      }
      state.deselect();
      await tester.pump();
      return state;
    }

    Future<void> check(WidgetTester tester) async {
      await tester.runAsync(() async {
        await tester.tap(find.text('Check and play'));
        await Future<void>.delayed(const Duration(milliseconds: 800));
      });
      await tester.pumpAndSettle();
    }

    testWidgets('the grid takes no notes, colors or hints', (tester) async {
      await typeIn(tester, '0' * 81);
      expect(find.text('Notes'), findsNothing);
      expect(find.text('Color'), findsNothing);
      expect(find.text('Hint'), findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.ancestor(
                of: find.text('Check and play'),
                matching: find.byWidgetPredicate((w) => w is FilledButton),
              ),
            )
            .onPressed,
        isNull,
      );
    }, variant: desktop);

    testWidgets('rates a sound puzzle before playing it', (tester) async {
      await typeIn(tester, _unique);
      expect(find.text('30 digits entered'), findsOneWidget);
      await check(tester);

      expect(find.text('Beginner puzzle'), findsOneWidget);
      expect(find.textContaining('30 givens, one solution.'), findsOneWidget);
      // The check finished outside the fake clock, so the code awaiting
      // the sheet resumes on the real event loop.
      await tester.runAsync(() async {
        await tester.tap(find.text('Play'));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(find.byType(GameScreen), findsOneWidget);
    }, variant: desktop);

    testWidgets('says why a mistyped puzzle cannot be played', (tester) async {
      // Only the first nine givens: far too few for one solution.
      await typeIn(tester, _unique.substring(0, 9) + '0' * 72);
      await check(tester);
      expect(find.textContaining('more than one solution'), findsOneWidget);
    }, variant: desktop);

    testWidgets('asks before throwing typed digits away', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(Colors.blue, Brightness.light),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ScanScreen(
                    storage: StorageService(),
                    settings: SettingsService(),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grid'));
      await tester.pump();
      tester.widget<NumberPad>(find.byType(NumberPad)).gameState
        ..selectCell(0, 0)
        ..enterValue(5);
      await tester.pump();

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Discard this puzzle?'), findsOneWidget);
      await tester.tap(find.text('Keep typing'));
      await tester.pumpAndSettle();
      expect(find.byType(ScanScreen), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(ScanScreen), findsNothing);
    }, variant: desktop);
  });

  group('describeImportedPuzzle', () {
    test('names the hardest step with the right article', () {
      final puzzle = puzzleFromCode(_unique);
      expect(
        describeImportedPuzzle(puzzle),
        '30 givens, one solution. The hardest step it needs is a Hidden '
        'Single.',
      );
    });
  });
}
