import 'package:material_ui/material_ui.dart';

/// Tells the player that saved data could not be fully read at startup.
///
/// The damaged files were set aside (renamed `*.corrupt-<time>`), not
/// deleted, so the notice names them; it is shown once, since the next
/// start finds the clean files the app wrote instead.
Future<void> showDataRecoveryDialog(
  BuildContext context,
  List<String> setAsidePaths,
) {
  final names = [
    for (final path in setAsidePaths) path.split(RegExp(r'[/\\]')).last,
  ];
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.warning_amber_rounded),
      title: const Text('Some saved data could not be read'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Part of your saved data was damaged. The app kept everything '
              'it could read and set the original files aside in its data '
              'folder, so nothing was deleted:',
            ),
            const SizedBox(height: 8),
            for (final name in names)
              Text(
                name,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
