import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'services/settings_service.dart';
import 'services/storage_service.dart';
import 'services/training_storage_service.dart';
import 'theme/app_theme.dart';
import 'widgets/data_recovery_dialog.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = StorageService();
  final settings = SettingsService();
  final trainingStorage = TrainingStorageService();
  await Future.wait([storage.init(), settings.init(), trainingStorage.init()]);
  runApp(
    SudokuApp(
      storage: storage,
      settings: settings,
      trainingStorage: trainingStorage,
    ),
  );

  // Files that failed to load were set aside rather than overwritten; say
  // so once, after the first frame gives the navigator a context.
  final setAside = [
    ...storage.quarantinedFiles,
    ...settings.quarantinedFiles,
    ...trainingStorage.quarantinedFiles,
  ];
  if (setAside.isNotEmpty) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = SudokuApp.navigatorKey.currentContext;
      if (context != null) showDataRecoveryDialog(context, setAside);
    });
  }
}

class SudokuApp extends StatelessWidget {
  final StorageService storage;
  final SettingsService settings;
  final TrainingStorageService trainingStorage;

  const SudokuApp({
    super.key,
    required this.storage,
    required this.settings,
    required this.trainingStorage,
  });

  /// Lets startup code show a dialog once the first frame is up.
  static final navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final seed = settings.appColor.seed;
        final amoled = settings.appThemeMode.isAmoled;
        return MaterialApp(
          navigatorKey: navigatorKey,
          title: 'Sudoku',
          debugShowCheckedModeBanner: false,
          themeMode: settings.appThemeMode.flutterThemeMode,
          theme: buildAppTheme(seed, Brightness.light),
          darkTheme: buildAppTheme(seed, Brightness.dark, amoled: amoled),
          highContrastTheme: buildAppTheme(
            seed,
            Brightness.light,
            highContrast: true,
          ),
          highContrastDarkTheme: buildAppTheme(
            seed,
            Brightness.dark,
            amoled: amoled,
            highContrast: true,
          ),
          home: HomeScreen(
            storage: storage,
            settings: settings,
            trainingStorage: trainingStorage,
          ),
        );
      },
    );
  }
}
