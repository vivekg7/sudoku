import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku/screens/analysis_screen.dart';
import 'package:sudoku/screens/difficulty_reference_screen.dart';
import 'package:sudoku/screens/how_to_solve_screen.dart';
import 'package:sudoku/screens/strategy_guide_screen.dart';
import 'package:sudoku/screens/strategy_walkthrough_screen.dart';
import 'package:sudoku/theme/app_theme.dart';
import 'package:sudoku_core/sudoku_core.dart';

import '../helpers/fixtures.dart';

void main() {
  Future<void> pumpScreen(WidgetTester tester, Widget screen, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Colors.blue, Brightness.light),
        home: screen,
      ),
    );
    await tester.pump();
  }

  const phone = Size(400, 800);
  const desktop = Size(1400, 800);

  group('reading screens fit phones and wide windows', () {
    final screens = <String, Widget Function()>{
      'how to solve': () => const HowToSolveScreen(),
      'strategy guide': () => const StrategyGuideScreen(),
      'difficulty reference': () => const DifficultyReferenceScreen(),
      'walkthrough': () =>
          const StrategyWalkthroughScreen(strategy: StrategyType.xWing),
    };
    for (final MapEntry(key: name, value: build) in screens.entries) {
      for (final size in [phone, desktop]) {
        testWidgets('$name at $size', (tester) async {
          await pumpScreen(tester, build(), size);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('lists keep a readable width on wide windows', (tester) async {
      await pumpScreen(tester, const StrategyGuideScreen(), desktop);
      final tile = tester.getRect(find.byType(ListTile).first);
      expect(tile.width, lessThanOrEqualTo(720));
      expect(tile.center.dx, closeTo(desktop.width / 2, 1));
    });

    testWidgets('the walkthrough caption sits beside the board in landscape', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        const StrategyWalkthroughScreen(strategy: StrategyType.xWing),
        desktop,
      );
      final guide = strategyGuides[StrategyType.xWing]!;
      final caption = tester.getRect(find.text(guide.intro));
      expect(caption.left, greaterThan(desktop.width / 2));
    });
  });

  group('analysis', () {
    final puzzle = testPuzzle(withSolve: true);
    final analysis = PuzzleAnalyzer.analyze(puzzle);

    testWidgets('Show all builds boards lazily', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpScreen(
        tester,
        AnalysisScreen(analysis: analysis, puzzle: puzzle),
        phone,
      );
      await tester.tap(find.text('Show all'));
      await tester.pump();
      expect(find.text('Hide all'), findsOneWidget);
      // Only the steps near the screen are built, not all of them.
      final built = find.bySemanticsLabel(RegExp(r'^Hide board for step'));
      expect(built, findsWidgets);
      expect(built.evaluate().length, lessThan(analysis.steps.length));
      expect(tester.takeException(), isNull);
      handle.dispose();
    });

    testWidgets('tapping a bottleneck expands and scrolls to its step', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      // Singles never count as bottlenecks, so the beginner fixture has
      // none: use the first seeded Hard puzzle whose solve has some.
      final (bottleneckPuzzle, withBottlenecks) = _puzzleWithBottlenecks();
      await pumpScreen(
        tester,
        AnalysisScreen(analysis: withBottlenecks, puzzle: bottleneckPuzzle),
        phone,
      );
      final target = withBottlenecks.bottlenecks.last;
      final chip = find.text(
        'R${target.row + 1}C${target.col + 1} = ${target.value}',
      );
      await tester.scrollUntilVisible(
        chip,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();

      final step = find.bySemanticsLabel(
        'Hide board for step ${target.stepIndex + 1}',
      );
      expect(step, findsOneWidget, reason: 'expanded and built');
      final rect = tester.getRect(step);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(phone.height));
      handle.dispose();
    });
  });
}

/// The first seeded Hard puzzle whose analysis has bottlenecks.
(Puzzle, PuzzleAnalysis) _puzzleWithBottlenecks() {
  for (var seed = 1; seed <= 200; seed++) {
    final puzzle = PuzzleGenerator(random: Random(seed))
        .generate(Difficulty.hard);
    if (puzzle == null) continue;
    final analysis = PuzzleAnalyzer.analyze(puzzle);
    if (analysis.bottlenecks.isNotEmpty) return (puzzle, analysis);
  }
  throw StateError('no seeded Hard puzzle with bottlenecks');
}
