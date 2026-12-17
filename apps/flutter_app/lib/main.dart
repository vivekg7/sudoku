import 'package:flutter/services.dart';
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
        final strength = settings.highlightStrength;
        return MaterialApp(
          navigatorKey: navigatorKey,
          title: 'Sudoku',
          debugShowCheckedModeBanner: false,
          themeMode: settings.appThemeMode.flutterThemeMode,
          theme: buildAppTheme(
            seed,
            Brightness.light,
            highlightStrength: strength,
          ),
          darkTheme: buildAppTheme(
            seed,
            Brightness.dark,
            amoled: amoled,
            highlightStrength: strength,
          ),
          highContrastTheme: buildAppTheme(
            seed,
            Brightness.light,
            highContrast: true,
            highlightStrength: strength,
          ),
          highContrastDarkTheme: buildAppTheme(
            seed,
            Brightness.dark,
            amoled: amoled,
            highContrast: true,
            highlightStrength: strength,
          ),
          builder: (context, child) => OrientationPolicy(child: child!),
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

/// Keeps phones in portrait and lets tablets, foldables and desktop windows
/// rotate freely.
///
/// Android 16 ignores orientation locks on displays at least 600dp wide, and
/// desktop windows can take any shape, so the game screen has a landscape
/// layout. Phones stay portrait: a 9x9 board next to the number pad leaves
/// both too small on a phone held sideways. The check runs again whenever
/// the window size changes, so unfolding a foldable unlocks rotation.
class OrientationPolicy extends StatefulWidget {
  final Widget child;

  const OrientationPolicy({super.key, required this.child});

  /// Shortest side, in logical pixels, from which a screen counts as a tablet.
  static const double tabletShortestSide = 600;

  @override
  State<OrientationPolicy> createState() => _OrientationPolicyState();
}

class _OrientationPolicyState extends State<OrientationPolicy> {
  bool? _portraitOnly;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Depend on the window size so a fold or unfold re-runs the check.
    MediaQuery.sizeOf(context);
    final display = View.of(context).display;
    // The physical display, not the window: a phone in split-screen is still
    // a phone, and a shrunken desktop window is still a desktop.
    final shortestSide = display.size.shortestSide / display.devicePixelRatio;
    final portraitOnly = shortestSide < OrientationPolicy.tabletShortestSide;
    if (portraitOnly == _portraitOnly) return;
    _portraitOnly = portraitOnly;
    SystemChrome.setPreferredOrientations(
      portraitOnly
          ? const [DeviceOrientation.portraitUp]
          : const <DeviceOrientation>[],
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
