import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

// =====================================================================================
//  THE ONLY PLACE TO CHANGE THE LOOK OF THE APP
//  Colours, corner radius, fonts and the style of every component are defined here.
//  Pages must not hard-code colours, borders or radii. They use Theme.of(context),
//  context.appColors (success / warning / info) and the widgets in widgets.dart.
// =====================================================================================
class AppTheme {
  AppTheme._();

  // ---- Brand and shape: change these first --------------------------------------------
  static const Color seed = Color(0xFF4F46E5); // brand colour (indigo). All accents derive from it.
  static const double radius = 12; // buttons, inputs, list items
  static const double cardRadius = 16;
  static const double dialogRadius = 20;

  // System fonts only (nothing is downloaded). Put your own font name first if you bundle one.
  static const List<String> fontFallback = ['Inter', 'Segoe UI', 'Roboto', 'Helvetica Neue', 'Arial'];

  // ---- Surfaces ------------------------------------------------------------------------
  static const Color lightBackground = Color(0xFFF6F7F9);
  static const Color lightSurface = Colors.white;
  static const Color lightField = Color(0xFFF3F4F6);
  static const Color lightBorder = Color(0xFFE5E7EB);

  static const Color darkBackground = Color(0xFF0F1115);
  static const Color darkSurface = Color(0xFF171A20);
  static const Color darkField = Color(0xFF1F232B);
  static const Color darkBorder = Color(0xFF2A2F3A);

  // ---- Status colours (success / warning / info) ----------------------------------------
  static const AppColors lightColors = AppColors(
    success: Color(0xFF15803D),
    successContainer: Color(0xFFDCFCE7),
    warning: Color(0xFFB45309),
    warningContainer: Color(0xFFFEF3C7),
    info: Color(0xFF1D4ED8),
    infoContainer: Color(0xFFDBEAFE),
  );
  static const AppColors darkColors = AppColors(
    success: Color(0xFF4ADE80),
    successContainer: Color(0xFF14341F),
    warning: Color(0xFFFBBF24),
    warningContainer: Color(0xFF3A2C0B),
    info: Color(0xFF60A5FA),
    infoContainer: Color(0xFF14233F),
  );

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static RoundedRectangleBorder _shape([double r = radius]) =>
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));

  static OutlineInputBorder _inputBorder(Color color, [double width = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: BorderSide(color: color, width: width),
      );

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final border = dark ? darkBorder : lightBorder;
    final field = dark ? darkField : lightField;

    final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: brightness).copyWith(
      surface: dark ? darkSurface : lightSurface,
      outlineVariant: border,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
      scaffoldBackgroundColor: dark ? darkBackground : lightBackground,
      fontFamilyFallback: fontFallback,
      extensions: [dark ? darkColors : lightColors],

      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: scheme.onSurface),
        shape: Border(bottom: BorderSide(color: border)),
      ),

      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        margin: const EdgeInsets.symmetric(vertical: 5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: BorderSide(color: border),
        ),
      ),

      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: field,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: _inputBorder(border),
        enabledBorder: _inputBorder(border),
        disabledBorder: _inputBorder(border),
        focusedBorder: _inputBorder(scheme.primary, 1.6),
        errorBorder: _inputBorder(scheme.error),
        focusedErrorBorder: _inputBorder(scheme.error, 1.6),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: _shape(),
          elevation: 0,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: _shape(),
          side: BorderSide(color: border),
          foregroundColor: scheme.onSurface,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: _shape(),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: 1,
        highlightElevation: 2,
        shape: _shape(16),
        extendedTextStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),

      chipTheme: ChipThemeData(
        shape: _shape(8),
        side: BorderSide(color: border),
        backgroundColor: Colors.transparent,
        labelStyle: TextStyle(fontSize: 12, color: scheme.onSurface),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: _shape(dialogRadius),
      ),

      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(color: scheme.onInverseSurface),
        shape: _shape(),
      ),

      listTileTheme: ListTileThemeData(
        shape: _shape(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        iconColor: scheme.onSurfaceVariant,
        selectedColor: scheme.primary,
        selectedTileColor: scheme.primary.withValues(alpha: 0.08),
      ),

      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),

      tabBarTheme: TabBarThemeData(
        dividerColor: border,
        indicatorSize: TabBarIndicatorSize.label,
        labelColor: scheme.primary,
        unselectedLabelColor: scheme.onSurfaceVariant,
        labelStyle: const TextStyle(fontWeight: FontWeight.w600),
        unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500),
      ),

      dataTableTheme: DataTableThemeData(
        headingRowColor: WidgetStatePropertyAll(field),
        headingTextStyle: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: scheme.onSurfaceVariant),
        dividerThickness: 1,
      ),

      checkboxTheme: CheckboxThemeData(shape: _shape(5)),
      progressIndicatorTheme: ProgressIndicatorThemeData(linearTrackColor: border),
    );
  }
}

/// Colours that Material's ColorScheme does not have. Use `context.appColors.success` etc.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  final Color success;
  final Color successContainer;
  final Color warning;
  final Color warningContainer;
  final Color info;
  final Color infoContainer;

  const AppColors({
    required this.success,
    required this.successContainer,
    required this.warning,
    required this.warningContainer,
    required this.info,
    required this.infoContainer,
  });

  @override
  AppColors copyWith({
    Color? success,
    Color? successContainer,
    Color? warning,
    Color? warningContainer,
    Color? info,
    Color? infoContainer,
  }) =>
      AppColors(
        success: success ?? this.success,
        successContainer: successContainer ?? this.successContainer,
        warning: warning ?? this.warning,
        warningContainer: warningContainer ?? this.warningContainer,
        info: info ?? this.info,
        infoContainer: infoContainer ?? this.infoContainer,
      );

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      success: Color.lerp(success, other.success, t)!,
      successContainer: Color.lerp(successContainer, other.successContainer, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningContainer: Color.lerp(warningContainer, other.warningContainer, t)!,
      info: Color.lerp(info, other.info, t)!,
      infoContainer: Color.lerp(infoContainer, other.infoContainer, t)!,
    );
  }
}

extension AppThemeContext on BuildContext {
  AppColors get appColors => Theme.of(this).extension<AppColors>()!;
}

/// Light / dark / system. Saved in the browser so it survives a reload.
class ThemeController extends ChangeNotifier {
  static final ThemeController instance = ThemeController._();
  ThemeController._();

  static const _key = 'theme_mode';
  ThemeMode mode = ThemeMode.system;

  Future<void> load() async {
    final saved = (await SharedPreferences.getInstance()).getString(_key);
    mode = ThemeMode.values.firstWhere((m) => m.name == saved, orElse: () => ThemeMode.system);
  }

  Future<void> set(ThemeMode value) async {
    mode = value;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(_key, value.name);
  }
}

/// Icon button that switches between light and dark mode.
class ThemeToggleButton extends StatelessWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ThemeController.instance,
      builder: (context, _) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        return IconButton(
          tooltip: dark ? 'Mod cerah' : 'Mod gelap',
          icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
          onPressed: () => ThemeController.instance.set(dark ? ThemeMode.light : ThemeMode.dark),
        );
      },
    );
  }
}
