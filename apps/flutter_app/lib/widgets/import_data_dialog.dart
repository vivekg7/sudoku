import 'package:material_ui/material_ui.dart';

import '../services/data_transfer_service.dart';

/// Shows what an export file contains and asks how to import it.
///
/// Returns the chosen mode, or null when the player cancels. Merge is the
/// default because it cannot lose anything already on the device.
Future<ImportMode?> showImportDataDialog(
  BuildContext context,
  ImportPreview preview,
) {
  return showDialog<ImportMode>(
    context: context,
    builder: (_) => _ImportDataDialog(preview: preview),
  );
}

class _ImportDataDialog extends StatefulWidget {
  final ImportPreview preview;

  const _ImportDataDialog({required this.preview});

  @override
  State<_ImportDataDialog> createState() => _ImportDataDialogState();
}

class _ImportDataDialogState extends State<_ImportDataDialog> {
  ImportMode _mode = ImportMode.merge;

  @override
  Widget build(BuildContext context) {
    final preview = widget.preview;
    final colorScheme = Theme.of(context).colorScheme;
    final muted = TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant);

    return AlertDialog(
      title: const Text('Import data?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('This file contains:'),
            const SizedBox(height: 8),
            _line(_plural(preview.games, 'finished game')),
            _line(
              '${_plural(preview.puzzles, 'saved puzzle')}'
              '${preview.bookmarks > 0 ? ' (${preview.bookmarks} bookmarked)' : ''}',
            ),
            _line(_plural(preview.trainingScores, 'training score')),
            _line(preview.hasSettings ? 'Settings' : 'No settings'),
            if (preview.skippedRecords > 0) ...[
              const SizedBox(height: 8),
              Text(
                '${_plural(preview.skippedRecords, 'record')} could not be '
                'read and will be left out.',
                style: TextStyle(fontSize: 13, color: colorScheme.error),
              ),
            ],
            const SizedBox(height: 16),
            RadioGroup<ImportMode>(
              groupValue: _mode,
              onChanged: (mode) => setState(() => _mode = mode ?? _mode),
              child: Column(
                children: [
                  RadioListTile<ImportMode>(
                    value: ImportMode.merge,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Merge'),
                    subtitle: Text(
                      'Add these games, puzzles and scores to yours. '
                      'Your settings stay as they are.',
                      style: muted,
                    ),
                  ),
                  RadioListTile<ImportMode>(
                    value: ImportMode.replace,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Replace'),
                    subtitle: Text(
                      'Delete your current stats and saved puzzles and use '
                      "this file's instead (also settings and training "
                      'scores, if the file has them).',
                      style: muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Your current data is backed up first. You can undo the '
              'import from Settings.',
              style: muted,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _mode),
          child: Text(_mode == ImportMode.merge ? 'Merge' : 'Replace'),
        ),
      ],
    );
  }

  Widget _line(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Text('• $text'),
  );
}

/// Asks before restoring the pre-import backup. Returns true to restore.
Future<bool> showRestoreBackupDialog(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Undo last import?'),
      content: const Text(
        'Your stats, saved puzzles, settings and training scores go back to '
        'how they were just before the last import. Anything played since '
        'then is lost.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Restore'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// A one-line summary of a finished import for a snackbar.
String describeImport(ImportSummary summary, ImportMode mode) {
  final parts = [
    _plural(summary.gamesAdded, 'game'),
    _plural(summary.puzzlesAdded, 'puzzle'),
    if (summary.trainingScores > 0)
      _plural(summary.trainingScores, 'training score'),
    if (summary.settingsApplied) 'settings',
  ];
  final verb = mode == ImportMode.merge ? 'Merged' : 'Imported';
  return '$verb ${parts.join(', ')}.';
}

String _plural(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';
