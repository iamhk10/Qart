import 'package:material_ui/material_ui.dart';

/// Meaningful colours used outside the Material colour scheme.
@immutable
class StatusColors extends ThemeExtension<StatusColors> {
  const StatusColors({required this.success, required this.warning, required this.danger});

  final Color success;
  final Color warning;
  final Color danger;

  static const light = StatusColors(
    success: Color(0xFF1E7A3C),
    warning: Color(0xFF9A6200),
    danger: Color(0xFFB3261E),
  );
  static const dark = StatusColors(
    success: Color(0xFF6FCF8A),
    warning: Color(0xFFE3B25A),
    danger: Color(0xFFF2948E),
  );

  /// Colour for a diet type: veg, non_veg or egg.
  Color diet(String type) => switch (type) { 'non_veg' => danger, 'egg' => warning, _ => success };

  @override
  StatusColors copyWith({Color? success, Color? warning, Color? danger}) => StatusColors(
        success: success ?? this.success,
        warning: warning ?? this.warning,
        danger: danger ?? this.danger,
      );

  @override
  StatusColors lerp(StatusColors? other, double t) => other == null
      ? this
      : StatusColors(
          success: Color.lerp(success, other.success, t)!,
          warning: Color.lerp(warning, other.warning, t)!,
          danger: Color.lerp(danger, other.danger, t)!,
        );
}

/// All visual tokens of the owner app. Re-skin here; screens only read the theme.
class AppTheme {
  static const Color seed = Color(0xFF555B60);
  static const double radius = 10;
  static const double gap = 12;
  static const EdgeInsets screenPadding = EdgeInsets.all(12);

  /// Keeps list content clear of the floating action button.
  static const EdgeInsets listPadding = EdgeInsets.fromLTRB(12, 12, 12, 96);

  static ThemeData light() => _build(Brightness.light, StatusColors.light);
  static ThemeData dark() => _build(Brightness.dark, StatusColors.dark);

  static ThemeData _build(Brightness brightness, StatusColors status) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.neutral,
    );
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
    const tap = Size(48, 44);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      extensions: [status],
      cardTheme: CardThemeData(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: gap),
        shape: shape.copyWith(side: BorderSide(color: scheme.outlineVariant)),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(radius)),
      ),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: tap, shape: shape)),
      outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: tap, shape: shape)),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
  }
}

extension ThemeShortcuts on BuildContext {
  StatusColors get statusColors => Theme.of(this).extension<StatusColors>()!;
  TextTheme get text => Theme.of(this).textTheme;
  ColorScheme get colors => Theme.of(this).colorScheme;
}
