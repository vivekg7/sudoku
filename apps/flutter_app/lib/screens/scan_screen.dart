import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_zxing/scanner.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku_core/sudoku_core.dart';

import '../services/settings_service.dart';
import '../services/storage_service.dart';
import 'game_screen.dart';

/// Why a scanned, pasted or typed puzzle code could not be played. The
/// [message] is shown to the player as is.
class PuzzleCodeException implements Exception {
  const PuzzleCodeException(this.message);

  final String message;

  @override
  String toString() => 'PuzzleCodeException: $message';
}

/// A puzzle code split into its board and, if the code carried one, the
/// difficulty it was printed with.
typedef PuzzleCode = ({Board board, Difficulty? difficulty});

/// Parses a puzzle code without solving it.
///
/// Two forms are accepted:
/// - `S<d><81 cells>`: what the QR codes in exported PDFs hold, where `d` is
///   the [Difficulty] index. Every PDF printed since the format was
///   introduced uses it, so it must keep parsing.
/// - `<81 cells>`: a bare puzzle string, as other Sudoku sites and apps
///   share them. Its difficulty is graded by the solver.
///
/// Cells are `1`-`9` for givens and `0` or `.` for empty. Whitespace
/// anywhere is ignored, so a code pasted with line breaks still works.
///
/// Throws [PuzzleCodeException] if [raw] is neither form.
PuzzleCode parsePuzzleCode(String raw) {
  final code = raw.replaceAll(RegExp(r'\s'), '');
  if (code.isEmpty) {
    throw const PuzzleCodeException('Enter a puzzle code first.');
  }

  if (code.length == 83 && code.startsWith('S')) {
    final diffIndex = int.tryParse(code[1]);
    if (diffIndex == null || diffIndex >= Difficulty.values.length) {
      throw const PuzzleCodeException(
        'This puzzle code has an unknown difficulty. '
        'It may be from a newer version of the app.',
      );
    }
    final board = Board.tryParse(code.substring(2));
    if (board == null) {
      throw const PuzzleCodeException(
        'This puzzle code is damaged: the grid may only contain digits '
        'and dots.',
      );
    }
    return (board: board, difficulty: Difficulty.values[diffIndex]);
  }

  final board = Board.tryParse(code);
  if (board != null) return (board: board, difficulty: null);

  throw PuzzleCodeException(
    'Not a puzzle code. Expected "S", a difficulty digit and 81 cells '
    '(83 characters), or just the 81 cells — got ${code.length} '
    'character${code.length == 1 ? '' : 's'}.',
  );
}

/// Parses [raw], checks the puzzle has exactly one solution, solves it and
/// returns a fresh [Puzzle] ready to play.
///
/// This does the solver work synchronously; run it through [compute] so the
/// UI stays responsive (a puzzle with many solutions or a Master-level one
/// can take a noticeable moment).
///
/// Throws [PuzzleCodeException] with a message for the player if the code
/// is malformed or the puzzle is not a proper Sudoku.
Puzzle puzzleFromCode(String raw) {
  final (:board, :difficulty) = parsePuzzleCode(raw);

  if (!board.isValid) {
    throw const PuzzleCodeException(
      'This puzzle breaks the rules: a digit appears twice in the same row, '
      'column or box.',
    );
  }

  final work = board.clone();
  computeCandidates(work);
  switch (Backtracking.countSolutions(work, limit: 2)) {
    case 0:
      throw const PuzzleCodeException('This puzzle has no solution.');
    case 1:
      break;
    default:
      throw const PuzzleCodeException(
        'This puzzle has more than one solution, so it cannot be solved by '
        'logic alone. Check that every given digit was entered.',
      );
  }

  final result = Solver().solve(board);
  final solution = board.clone();
  for (final step in result.steps) {
    for (final p in step.placements) {
      solution.getCell(p.row, p.col).setValue(p.value);
    }
  }
  if (!solution.isSolved) {
    // Unreachable for a puzzle with one solution: the solver falls back to
    // backtracking. Guard anyway rather than start an unwinnable game.
    throw const PuzzleCodeException('Could not solve this puzzle.');
  }

  return Puzzle(
    initialBoard: board,
    solution: solution,
    board: board.clone(),
    difficulty: difficulty ?? result.difficulty,
    solveResult: result,
  );
}

/// Whether this platform can scan with a live camera. flutter_zxing's
/// camera scanner needs the `camera` plugin, which implements Android and
/// iOS only (desktop would need the extra `camera_desktop` package). On
/// other platforms the screen offers reading a QR code from an image file,
/// pasting a code, and typing one.
bool get _liveCameraSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

class ScanScreen extends StatefulWidget {
  final StorageService storage;
  final SettingsService settings;

  const ScanScreen({super.key, required this.storage, required this.settings});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  static const _qrReader = BarcodeReader(formats: {BarcodeFormat.qrCode});

  final _textController = TextEditingController();
  final bool _cameraSupported = _liveCameraSupported;
  late bool _showCamera = _cameraSupported;

  /// Created once and kept for the screen's lifetime: building a controller
  /// in [build] leaked a camera session on every rebuild.
  ScannerController? _scanner;

  /// Set while a code is being checked, so a QR code held in view is not
  /// reported again and buttons can't start a second check.
  bool _busy = false;

  ScannerController get _controller => _scanner ??= ScannerController(
    formats: {BarcodeFormat.qrCode},
    detection: DetectionMode.once,
  );

  @override
  void dispose() {
    _scanner?.dispose();
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan Puzzle'),
        actions: [
          if (_cameraSupported)
            TextButton.icon(
              icon: Icon(_showCamera ? Icons.keyboard : Icons.camera_alt),
              label: Text(_showCamera ? 'Manual' : 'Camera'),
              onPressed: _busy
                  ? null
                  : () => setState(() => _showCamera = !_showCamera),
            ),
        ],
      ),
      body: Stack(
        children: [
          _showCamera ? _cameraView() : _manualView(),
          if (_busy)
            const Positioned.fill(
              child: ColoredBox(
                color: Color(0x66000000),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
        ],
      ),
    );
  }

  Widget _cameraView() {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    // The buttons sit at the bottom edge: keep them clear of the system
    // navigation bar, which the app draws behind (edge-to-edge).
    return SafeArea(
      top: false,
      child: Column(
        children: [
          Expanded(
            child: BarcodeScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: (context, error) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.camera_alt, size: 48, color: muted),
                      const SizedBox(height: 16),
                      Text(
                        _cameraErrorText(error),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted),
                      ),
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: () => setState(() => _showCamera = false),
                        child: const Text('Enter the code instead'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'Point at the QR code on a printed puzzle',
              style: TextStyle(fontSize: 14, color: muted),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: TextButton.icon(
              onPressed: _busy ? null : _openImage,
              icon: const Icon(Icons.image_outlined),
              label: const Text('Open image…'),
            ),
          ),
        ],
      ),
    );
  }

  String _cameraErrorText(ScannerException error) => switch (error) {
    CameraPermissionException() =>
      'Camera access is off. Allow it in system settings, or enter the '
          'code instead.',
    CameraNotFoundException() => 'No camera found on this device.',
    _ => 'Camera unavailable: ${error.message}',
  };

  Widget _manualView() {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Enter puzzle code',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w300),
              ),
              const SizedBox(height: 8),
              Text(
                _cameraSupported
                    ? 'Type or paste the code printed under a puzzle, or an '
                          '81-digit puzzle string.'
                    : 'Open a photo or screenshot of the QR code on a '
                          'printed puzzle, or type or paste its code or an '
                          '81-digit puzzle string.',
                style: TextStyle(fontSize: 13, color: muted),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _textController,
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  hintText: 'S2000050030...',
                  labelText: 'Puzzle code',
                  suffixIcon: IconButton(
                    tooltip: 'Paste',
                    icon: const Icon(Icons.content_paste),
                    onPressed: _busy ? null : _paste,
                  ),
                ),
                maxLines: 3,
                minLines: 2,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                onSubmitted: (_) => _play(_textController.text),
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _openImage,
                    icon: const Icon(Icons.image_outlined),
                    label: const Text('Open image…'),
                  ),
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _play(_textController.text),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Play'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _onDetect(BarcodeCapture capture) {
    // DetectionMode.once has paused decoding; _play resumes it on failure.
    _play(capture.barcode.text, fromCamera: true);
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      _showError('The clipboard has no text to paste.');
      return;
    }
    _textController.text = text;
  }

  /// Reads a QR code from an image file the player picks: a photo of a
  /// printed page or a screenshot of a PDF. Decoding runs off the UI thread
  /// inside flutter_zxing, entirely on the device.
  Future<void> _openImage() async {
    final PlatformFile? file;
    try {
      file = await FilePicker.pickFile(
        dialogTitle: 'Open an image of a puzzle QR code',
        type: FileType.image,
      );
    } catch (e) {
      _showError('Could not open the file picker: $e');
      return;
    }
    if (file == null || !mounted) return;

    setState(() => _busy = true);
    final String? text;
    try {
      final barcode = await _qrReader.read(await file.readAsBytes());
      text = barcode?.text;
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _showError(
        e is ImageDecodeException
            ? 'That file is not an image this app can read.'
            : 'Could not read the image: $e',
      );
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);

    if (text == null) {
      _showError('No QR code found in that image.');
      return;
    }
    await _play(text);
  }

  Future<void> _play(String code, {bool fromCamera = false}) async {
    if (_busy) return;
    setState(() => _busy = true);

    Puzzle puzzle;
    try {
      puzzle = await compute(puzzleFromCode, code);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _showError(
        e is PuzzleCodeException ? e.message : 'Could not load puzzle: $e',
      );
      if (fromCamera) await _scanner?.resume();
      return;
    }
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => GameScreen(
          difficulty: puzzle.difficulty,
          storage: widget.storage,
          settings: widget.settings,
          resumeEntry: PuzzleEntry(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            puzzle: puzzle,
          ),
        ),
      ),
    );
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
