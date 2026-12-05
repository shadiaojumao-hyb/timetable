import 'package:flutter/material.dart';

@immutable
class CampusColors extends ThemeExtension<CampusColors> {
  const CampusColors({
    required this.outline,
    required this.available,
    required this.warning,
    required this.occupied,
  });

  final Color outline;
  final Color available;
  final Color warning;
  final Color occupied;
  static const cardRadius = 16.0;

  static CampusColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<CampusColors>() ?? forScheme(theme.colorScheme);
  }

  static CampusColors forScheme(ColorScheme colors) {
    final dark = colors.brightness == Brightness.dark;
    return CampusColors(
      outline: colors.outlineVariant,
      available: dark ? const Color(0xff84dec0) : const Color(0xff147054),
      warning: dark ? const Color(0xffffc985) : const Color(0xff875114),
      occupied: colors.error,
    );
  }

  @override
  CampusColors copyWith({
    Color? outline,
    Color? available,
    Color? warning,
    Color? occupied,
  }) => CampusColors(
    outline: outline ?? this.outline,
    available: available ?? this.available,
    warning: warning ?? this.warning,
    occupied: occupied ?? this.occupied,
  );

  @override
  CampusColors lerp(CampusColors? other, double t) => other == null
      ? this
      : CampusColors(
          outline: Color.lerp(outline, other.outline, t)!,
          available: Color.lerp(available, other.available, t)!,
          warning: Color.lerp(warning, other.warning, t)!,
          occupied: Color.lerp(occupied, other.occupied, t)!,
        );
}

ThemeData campusTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xff707070),
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
    primary: dark ? const Color(0xffc7c7c7) : const Color(0xff4d4d4d),
    onPrimary: dark ? const Color(0xff202020) : Colors.white,
    primaryContainer: dark ? const Color(0xff373737) : const Color(0xffe5e5e5),
    onPrimaryContainer: dark
        ? const Color(0xffe5e5e5)
        : const Color(0xff242424),
    secondaryContainer: dark
        ? const Color(0xff303030)
        : const Color(0xffececec),
    onSecondaryContainer: dark
        ? const Color(0xffdedede)
        : const Color(0xff333333),
    tertiaryContainer: dark ? const Color(0xff3c3c3c) : const Color(0xffdedede),
    onTertiaryContainer: dark
        ? const Color(0xffe5e5e5)
        : const Color(0xff242424),
  );
  final colors = CampusColors.forScheme(scheme);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    extensions: [colors],
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CampusColors.cardRadius),
        side: BorderSide(color: colors.outline),
      ),
    ),
    navigationBarTheme: const NavigationBarThemeData(height: 60),
  );
}
