import 'package:material_ui/material_ui.dart';

import '../data/token_vault.dart';

/// One set of interaction/layout values for mobile and desktop retail work.
abstract final class Ui {
  static const space = 8.0, gutter = 16.0, radius = 16.0;
  static const touch = 48.0, desktop = 1000.0, maxContent = 1240.0;
  static const motion = Duration(milliseconds: 140);
  static Duration duration(BuildContext c) =>
      MediaQuery.disableAnimationsOf(c) ? Duration.zero : motion;
}

class _ShopAndroidTransition extends PredictiveBackPageTransitionsBuilder {
  const _ShopAndroidTransition();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 210);
}

class _ShopDesktopTransition extends PageTransitionsBuilder {
  const _ShopDesktopTransition();

  @override
  Duration get transitionDuration => Ui.motion;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return FadeTransition(
      opacity: animation.drive(CurveTween(curve: Curves.easeOut)),
      child: child,
    );
  }
}

abstract final class ShopTheme {
  static const emerald = Color(0xFF123E34), active = Color(0xFF0F766E);
  static final _light = build(Brightness.light);
  static ThemeData light() => _light;
  static final _dark = build(Brightness.dark);
  static ThemeData dark() => _dark;
  static ThemeData build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final ink = dark ? const Color(0xFFF1F5F9) : const Color(0xFF111827);
    final muted = dark ? const Color(0xFFACBAD0) : const Color(0xFF64748B);
    final surface = dark ? const Color(0xFF17282B) : Colors.white;
    final border = dark ? const Color(0xFF344356) : const Color(0xFFE2E8F0);
    final primary = dark ? const Color(0xFF6DDAC0) : active;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: active,
          brightness: brightness,
        ).copyWith(
          primary: primary,
          onPrimary: dark ? emerald : Colors.white,
          surface: surface,
          onSurface: ink,
          onSurfaceVariant: muted,
          outline: border,
          outlineVariant: border,
          error: dark ? const Color(0xFFFF8995) : const Color(0xFFB42336),
        );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    return ThemeData(
      useMaterial3: true,
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          ...const PageTransitionsTheme().builders,
          TargetPlatform.android: const _ShopAndroidTransition(),
          TargetPlatform.windows: const _ShopDesktopTransition(),
          TargetPlatform.linux: const _ShopDesktopTransition(),
        },
      ),
      brightness: brightness,
      fontFamily: 'NotoSans',
      colorScheme: scheme,
      scaffoldBackgroundColor: dark
          ? const Color(0xFF101B20)
          : const Color(0xFFF4F8F6),
      visualDensity: VisualDensity.standard,
      textTheme: TextTheme(
        headlineLarge: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w800,
          color: ink,
          letterSpacing: -.8,
        ),
        headlineSmall: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: ink,
          letterSpacing: -.5,
        ),
        titleLarge: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: ink,
          letterSpacing: -.3,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
        titleSmall: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
        bodyLarge: TextStyle(fontSize: 16, height: 1.45, color: ink),
        bodyMedium: TextStyle(fontSize: 14, height: 1.45, color: muted),
        bodySmall: TextStyle(fontSize: 12, height: 1.4, color: muted),
        labelLarge: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 2,
        shadowColor: const Color(0x24103730),
        titleTextStyle: TextStyle(
          fontFamily: 'NotoSans',
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? const Color(0xFF102023) : const Color(0xFFF7FAF9),
        floatingLabelStyle: TextStyle(
          color: primary,
          fontWeight: FontWeight.w700,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primary, width: 2),
        ),
        helperMaxLines: 3,
        errorMaxLines: 4,
        labelStyle: TextStyle(fontSize: 13, color: muted),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: shape,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: scheme.onPrimary,
          minimumSize: const Size(48, 48),
          shape: shape,
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: ink,
          side: BorderSide(color: border),
          shape: shape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
      chipTheme: ChipThemeData(
        labelStyle: TextStyle(
          fontFamily: 'NotoSans',
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        selectedColor: primary.withValues(alpha: .14),
        backgroundColor: surface,
        side: BorderSide(color: border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        backgroundColor: surface,
        indicatorColor: primary.withValues(alpha: .20),
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.all(
          TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: ink),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: surface,
        indicatorColor: primary.withValues(alpha: .20),
        selectedIconTheme: IconThemeData(color: primary),
        unselectedIconTheme: IconThemeData(color: muted),
        selectedLabelTextStyle: TextStyle(
          color: ink,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelTextStyle: TextStyle(color: muted),
      ),
      drawerTheme: DrawerThemeData(backgroundColor: surface),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: dark ? const Color(0xFFE2E8F0) : emerald,
        contentTextStyle: TextStyle(
          fontFamily: 'NotoSans',
          color: dark ? emerald : Colors.white,
        ),
        behavior: SnackBarBehavior.floating,
      ),
      dividerTheme: DividerThemeData(color: border, space: 24),
      dataTableTheme: DataTableThemeData(
        headingRowColor: WidgetStateProperty.all(
          primary.withValues(alpha: .06),
        ),
        headingTextStyle: TextStyle(
          color: ink,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
        dataTextStyle: TextStyle(color: ink, fontSize: 13),
        horizontalMargin: 16,
        columnSpacing: 24,
      ),
    );
  }
}

/// Appearance is device-local and never changes a shop or staff permission.
class AppearanceController extends ChangeNotifier {
  final TokenVault vault;
  ThemeMode mode = ThemeMode.system;
  int _change = 0;
  bool _disposed = false;
  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  AppearanceController(this.vault);
  Future<void> restore() async {
    final version = _change;
    try {
      final value = await vault.read('appearance');
      if (_disposed || version != _change) return;
      mode = ThemeMode.values.firstWhere(
        (m) => m.name == value,
        orElse: () => ThemeMode.system,
      );
      notifyListeners();
    } catch (_) {
      /* A storage failure must never block shop sign-in. */
    }
  }

  Future<void> select(ThemeMode next) async {
    _change++;
    final previous = mode;
    mode = next;
    notifyListeners();
    try {
      await vault.write('appearance', next.name);
    } catch (_) {
      mode = previous;
      if (!_disposed) notifyListeners();
      rethrow;
    }
  }
}

class AppearanceScope extends InheritedNotifier<AppearanceController> {
  const AppearanceScope({
    super.key,
    required AppearanceController controller,
    required super.child,
  }) : super(notifier: controller);
  static AppearanceController? maybeOf(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<AppearanceScope>()?.notifier;
}

class AppearancePicker extends StatelessWidget {
  const AppearancePicker({super.key});
  @override
  Widget build(BuildContext context) {
    final controller = AppearanceScope.maybeOf(context);
    if (controller == null) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final item in [
          (ThemeMode.system, 'System', Icons.brightness_auto_outlined),
          (ThemeMode.light, 'Light', Icons.light_mode_outlined),
          (ThemeMode.dark, 'Dark', Icons.dark_mode_outlined),
        ])
          ChoiceChip(
            avatar: Icon(item.$3, size: 18),
            label: Text(item.$2),
            selected: controller.mode == item.$1,
            onSelected: (_) async {
              try {
                await controller.select(item.$1);
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Could not save appearance. Please try again.',
                      ),
                    ),
                  );
                }
              }
            },
          ),
      ],
    );
  }
}
