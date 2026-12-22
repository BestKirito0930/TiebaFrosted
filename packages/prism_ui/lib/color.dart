import 'dart:math';

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/widgets.dart';
import 'package:prism_ui/hct/dynamic_color.dart';
import 'package:prism_ui/hct/dynamic_scheme.dart';
import 'package:prism_ui/hct/hct.dart';
import 'package:prism_ui/hct/material_dynamic_colors.dart';
import 'package:prism_ui/hct/tonal_palette.dart';
import 'package:prism_ui/theme_data.dart';
import 'package:prism_ui/ui_style.dart';

/// 配色方案枚举。
///
/// 原有 `0..3` 顺序严格保持兼容老键 `color_style`；
/// `4..5` 为 MD Glass 2.0 新增的 M3 Expressive / Fidelity 动态色变体。
enum ColorStyle {
  vivid,
  tinted,
  soft,
  monochrome,
  expressive,
  fidelity;

  Variant variantFor({UiStyle uiStyle = UiStyle.prism}) => switch (this) {
    vivid => uiStyle == UiStyle.material3 ? Variant.vibrant : Variant.content,
    tinted => uiStyle == UiStyle.material3 ? Variant.tonalSpot : Variant.content,
    soft => Variant.tonalSpot,
    monochrome => Variant.monochrome,
    expressive => Variant.expressive,
    fidelity => Variant.fidelity,
  };
}

/// `.agents/surfaces.md` explains why each role this replaces leaves
/// Material's value under [UiStyle.prism]. Under [UiStyle.material3] this
/// outputs the pure HCT Material 3 Expressive tonal scheme directly.
ColorScheme seededColorScheme({
  required Color seedColor,
  required Brightness brightness,
  ColorStyle style = ColorStyle.vivid,
  UiStyle uiStyle = UiStyle.prism,
  double contrastLevel = 0.0,
  bool pureBlack = false,
}) {
  final dark = brightness == Brightness.dark;
  final source = Hct.fromInt(seedColor.toARGB32());
  final scheme = _dynamicScheme(
    source,
    dark,
    style,
    uiStyle: uiStyle,
    contrastLevel: contrastLevel,
  );
  Color role(DynamicColor color) => Color(color.getArgb(scheme));

  if (uiStyle == UiStyle.material3) {
    final tint = style == ColorStyle.tinted
        ? min(source.chroma / _tintDivisor, _maxTintChroma)
        : null;
    Color m3Neutral(DynamicColor color) {
      if (tint == null) return role(color);
      final palette = color.palette(scheme);
      return Color(
        Hct.from(palette.hue, max(palette.chroma, tint), color.getTone(scheme))
            .toInt(),
      );
    }

    final primaryColor = role(MaterialDynamicColors.primary);
    final raw = ColorScheme(
      brightness: brightness,
      primary: primaryColor,
      onPrimary: role(MaterialDynamicColors.onPrimary),
      surfaceTint: primaryColor,
      primaryContainer: role(MaterialDynamicColors.primaryContainer),
      onPrimaryContainer: role(MaterialDynamicColors.onPrimaryContainer),
      primaryFixed: role(MaterialDynamicColors.primaryFixed),
      primaryFixedDim: role(MaterialDynamicColors.primaryFixedDim),
      onPrimaryFixed: role(MaterialDynamicColors.onPrimaryFixed),
      onPrimaryFixedVariant: role(MaterialDynamicColors.onPrimaryFixedVariant),
      secondary: role(MaterialDynamicColors.secondary),
      onSecondary: role(MaterialDynamicColors.onSecondary),
      secondaryContainer: role(MaterialDynamicColors.secondaryContainer),
      onSecondaryContainer: role(MaterialDynamicColors.onSecondaryContainer),
      secondaryFixed: role(MaterialDynamicColors.secondaryFixed),
      secondaryFixedDim: role(MaterialDynamicColors.secondaryFixedDim),
      onSecondaryFixed: role(MaterialDynamicColors.onSecondaryFixed),
      onSecondaryFixedVariant: role(
        MaterialDynamicColors.onSecondaryFixedVariant,
      ),
      tertiary: role(MaterialDynamicColors.tertiary),
      onTertiary: role(MaterialDynamicColors.onTertiary),
      tertiaryContainer: role(MaterialDynamicColors.tertiaryContainer),
      onTertiaryContainer: role(MaterialDynamicColors.onTertiaryContainer),
      tertiaryFixed: role(MaterialDynamicColors.tertiaryFixed),
      tertiaryFixedDim: role(MaterialDynamicColors.tertiaryFixedDim),
      onTertiaryFixed: role(MaterialDynamicColors.onTertiaryFixed),
      onTertiaryFixedVariant: role(
        MaterialDynamicColors.onTertiaryFixedVariant,
      ),
      error: role(MaterialDynamicColors.error),
      onError: role(MaterialDynamicColors.onError),
      errorContainer: role(MaterialDynamicColors.errorContainer),
      onErrorContainer: role(MaterialDynamicColors.onErrorContainer),
      outline: role(MaterialDynamicColors.outline),
      onSurface: role(MaterialDynamicColors.onSurface),
      onSurfaceVariant: role(MaterialDynamicColors.onSurfaceVariant),
      inverseSurface: role(MaterialDynamicColors.inverseSurface),
      onInverseSurface: role(MaterialDynamicColors.inverseOnSurface),
      inversePrimary: role(MaterialDynamicColors.inversePrimary),
      shadow: role(MaterialDynamicColors.shadow),
      scrim: role(MaterialDynamicColors.scrim),
      surface: m3Neutral(MaterialDynamicColors.surface),
      surfaceBright: m3Neutral(MaterialDynamicColors.surfaceBright),
      surfaceDim: m3Neutral(MaterialDynamicColors.surfaceDim),
      surfaceContainerLowest: m3Neutral(
        MaterialDynamicColors.surfaceContainerLowest,
      ),
      surfaceContainerLow: m3Neutral(MaterialDynamicColors.surfaceContainerLow),
      surfaceContainer: m3Neutral(MaterialDynamicColors.surfaceContainer),
      surfaceContainerHigh: m3Neutral(
        MaterialDynamicColors.surfaceContainerHigh,
      ),
      surfaceContainerHighest: m3Neutral(
        MaterialDynamicColors.surfaceContainerHighest,
      ),
      outlineVariant: role(MaterialDynamicColors.outlineVariant),
    );
    return pureBlack && dark ? raw.toPureBlack(true, m3: true) : raw;
  }

  final primary = scheme.primaryPalette;
  final container = TonalPalette.of(
    primary.hue,
    min(primary.chroma, _primaryContainerChroma),
  );
  final tint = style == ColorStyle.tinted
      ? min(source.chroma / _tintDivisor, _maxTintChroma)
      : null;
  Color neutral(DynamicColor role, double maxChroma, [double? darkTone]) {
    final palette = role.palette(scheme);
    return Color(
      Hct.from(
        palette.hue,
        tint ?? min(palette.chroma, maxChroma),
        (dark ? darkTone : null) ?? role.getTone(scheme),
      ).toInt(),
    );
  }

  final paperChroma = dark ? _surfaceChroma : _paperChroma;
  final accent = switch (style) {
    ColorStyle.vivid || ColorStyle.tinted => _accent(seedColor, source, dark),
    ColorStyle.soft ||
    ColorStyle.monochrome ||
    ColorStyle.expressive ||
    ColorStyle.fidelity => null,
  };
  final primaryColor = accent?.primary ?? role(MaterialDynamicColors.primary);
  final prism = ColorScheme(
    brightness: brightness,
    primary: primaryColor,
    onPrimary: accent?.onPrimary ?? role(MaterialDynamicColors.onPrimary),
    surfaceTint: primaryColor,
    primaryContainer: Color(container.get(dark ? 30 : 90)),
    onPrimaryContainer: Color(container.get(dark ? 90 : 30)),
    primaryFixed: role(MaterialDynamicColors.primaryFixed),
    primaryFixedDim: role(MaterialDynamicColors.primaryFixedDim),
    onPrimaryFixed: role(MaterialDynamicColors.onPrimaryFixed),
    onPrimaryFixedVariant: role(MaterialDynamicColors.onPrimaryFixedVariant),
    secondary: role(MaterialDynamicColors.secondary),
    onSecondary: role(MaterialDynamicColors.onSecondary),
    secondaryContainer: role(MaterialDynamicColors.secondaryContainer),
    onSecondaryContainer: role(MaterialDynamicColors.onSecondaryContainer),
    secondaryFixed: role(MaterialDynamicColors.secondaryFixed),
    secondaryFixedDim: role(MaterialDynamicColors.secondaryFixedDim),
    onSecondaryFixed: role(MaterialDynamicColors.onSecondaryFixed),
    onSecondaryFixedVariant: role(
      MaterialDynamicColors.onSecondaryFixedVariant,
    ),
    tertiary: role(MaterialDynamicColors.tertiary),
    onTertiary: role(MaterialDynamicColors.onTertiary),
    tertiaryContainer: role(MaterialDynamicColors.tertiaryContainer),
    onTertiaryContainer: role(MaterialDynamicColors.onTertiaryContainer),
    tertiaryFixed: role(MaterialDynamicColors.tertiaryFixed),
    tertiaryFixedDim: role(MaterialDynamicColors.tertiaryFixedDim),
    onTertiaryFixed: role(MaterialDynamicColors.onTertiaryFixed),
    onTertiaryFixedVariant: role(MaterialDynamicColors.onTertiaryFixedVariant),
    error: role(MaterialDynamicColors.error),
    onError: role(MaterialDynamicColors.onError),
    errorContainer: role(MaterialDynamicColors.errorContainer),
    onErrorContainer: role(MaterialDynamicColors.onErrorContainer),
    outline: role(MaterialDynamicColors.outline),
    onSurface: dark
        ? Color(
            MaterialDynamicColors.onSurface
                .palette(scheme)
                .get(_darkOnSurfaceTone),
          )
        : role(MaterialDynamicColors.onSurface),
    onSurfaceVariant: role(MaterialDynamicColors.onSurfaceVariant),
    inverseSurface: role(MaterialDynamicColors.inverseSurface),
    onInverseSurface: role(MaterialDynamicColors.inverseOnSurface),
    inversePrimary: role(MaterialDynamicColors.inversePrimary),
    shadow: role(MaterialDynamicColors.shadow),
    scrim: role(MaterialDynamicColors.scrim),
    surface: neutral(MaterialDynamicColors.surface, paperChroma),
    surfaceBright: neutral(MaterialDynamicColors.surfaceBright, paperChroma),
    surfaceDim: neutral(MaterialDynamicColors.surfaceDim, _surfaceChroma),
    surfaceContainerLowest: neutral(
      MaterialDynamicColors.surfaceContainerLowest,
      _surfaceChroma,
    ),
    surfaceContainerLow: neutral(
      MaterialDynamicColors.surfaceContainerLow,
      _surfaceChroma,
    ),
    surfaceContainer: neutral(
      MaterialDynamicColors.surfaceContainer,
      _surfaceChroma,
      _darkCardTone,
    ),
    surfaceContainerHigh: neutral(
      MaterialDynamicColors.surfaceContainerHigh,
      _surfaceChroma,
      _darkBlockTone,
    ),
    surfaceContainerHighest: neutral(
      MaterialDynamicColors.surfaceContainerHighest,
      _surfaceChroma,
      _darkInsetTone,
    ),
    outlineVariant: neutral(MaterialDynamicColors.outlineVariant, 4),
  );
  return pureBlack && dark ? prism.toPureBlack(true) : prism;
}

const _surfaceChroma = 3.0;

const _paperChroma = 1.5;

const _tintDivisor = 6.0;

const _maxTintChroma = 10.0;

const _primaryContainerChroma = 48.0;

const _darkOnSurfaceTone = 97;

const _darkCardTone = 15.0;

const _darkBlockTone = 21.0;

const _darkInsetTone = 27.0;

const _minAccentTone = 35.0;

const _maxAccentTone = 60.0;

const _darkAccentLift = 3.0;

const _minDarkAccentTone = 50.0;

const _maxDarkAccentTone = 75.0;

({Color primary, Color onPrimary}) _accent(
  Color seedColor,
  Hct seed,
  bool dark,
) {
  final tone = dark
      ? clampDouble(
          seed.tone + _darkAccentLift,
          _minDarkAccentTone,
          _maxDarkAccentTone,
        )
      : clampDouble(seed.tone, _minAccentTone, _maxAccentTone);
  return (
    primary: tone == seed.tone
        ? seedColor
        : Color(Hct.from(seed.hue, seed.chroma, tone).toInt()),
    onPrimary: tone <= _maxAccentTone
        ? Colors.white
        : Color(TonalPalette.of(seed.hue, seed.chroma).get(10)),
  );
}

DynamicScheme? _lastScheme;

// Palettes do not depend on brightness, and a seed's light and dark schemes
// are built one after the other, so the second takes the first one's rather
// than running the content variant's temperature analysis again.
DynamicScheme _dynamicScheme(
  Hct source,
  bool dark,
  ColorStyle style, {
  UiStyle uiStyle = UiStyle.prism,
  double contrastLevel = 0.0,
}) {
  final variant = style.variantFor(uiStyle: uiStyle);
  final last = _lastScheme;
  final scheme =
      last != null &&
          last.sourceColorArgb == source.toInt() &&
          last.variant == variant &&
          last.contrastLevel == contrastLevel
      ? DynamicScheme(
          sourceColorHct: source,
          variant: last.variant,
          isDark: dark,
          contrastLevel: contrastLevel,
          primaryPalette: last.primaryPalette,
          secondaryPalette: last.secondaryPalette,
          tertiaryPalette: last.tertiaryPalette,
          neutralPalette: last.neutralPalette,
          neutralVariantPalette: last.neutralVariantPalette,
        )
      : switch (variant) {
          Variant.content => DynamicScheme.content(
            sourceColorHct: source,
            isDark: dark,
            contrastLevel: contrastLevel,
          ),
          Variant.tonalSpot => DynamicScheme.tonalSpot(
            sourceColorHct: source,
            isDark: dark,
            contrastLevel: contrastLevel,
          ),
          Variant.monochrome => DynamicScheme.monochrome(
            sourceColorHct: source,
            isDark: dark,
            contrastLevel: contrastLevel,
          ),
          Variant.vibrant => DynamicScheme.vibrant(
            sourceColorHct: source,
            isDark: dark,
            contrastLevel: contrastLevel,
          ),
          Variant.expressive => DynamicScheme.expressive(
            sourceColorHct: source,
            isDark: dark,
            contrastLevel: contrastLevel,
          ),
          Variant.fidelity => DynamicScheme.fidelity(
            sourceColorHct: source,
            isDark: dark,
            contrastLevel: contrastLevel,
          ),
        };
  return _lastScheme = scheme;
}

final _successPalette = TonalPalette.fromHct(Hct.fromInt(0xFF4CAF50));

final _warningPalette = TonalPalette.fromHct(Hct.fromInt(0xFFFF9800));

extension ColorExtension on Color {
  Color get opacity80 {
    return withValues(alpha: 0.8);
  }

  Color get opacity60 {
    return withValues(alpha: 0.6);
  }

  Color get opacity50 {
    return withValues(alpha: 0.5);
  }

  Color get opacity38 {
    return withValues(alpha: 0.38);
  }

  Color get opacity30 {
    return withValues(alpha: 0.3);
  }

  Color get opacity12 {
    return withValues(alpha: 0.12);
  }

  Color get opacity15 {
    return withValues(alpha: 0.15);
  }

  Color get opacity10 {
    return withValues(alpha: 0.1);
  }

  Color get opacity0 {
    return withValues(alpha: 0);
  }

  double get tone => Hct.fromInt(toARGB32()).tone;

  Color shiftTone(double delta) {
    final hct = Hct.fromInt(toARGB32());
    return Color(
      Hct.from(
        hct.hue,
        hct.chroma,
        clampDouble(hct.tone + delta, 0, 100),
      ).toInt(),
    );
  }

  Color withTone(double targetTone) {
    final hct = Hct.fromInt(toARGB32());
    return Color(
      Hct.from(
        hct.hue,
        hct.chroma,
        clampDouble(targetTone, 0, 100),
      ).toInt(),
    );
  }

  String get hex {
    final value = toARGB32();
    final red = (value >> 16) & 0xFF;
    final green = (value >> 8) & 0xFF;
    final blue = value & 0xFF;
    return '#${red.toRadixString(16).padLeft(2, '0')}'
            '${green.toRadixString(16).padLeft(2, '0')}'
            '${blue.toRadixString(16).padLeft(2, '0')}'
        .toUpperCase();
  }
}

extension ColorSchemeExtension on ColorScheme {
  /// AMOLED 纯黑深色模式：M3 下精准落为 0 → 4 → 6 → 11 → 16 五阶容器。
  ColorScheme toPureBlack(bool isPureBlack, {bool m3 = false}) {
    if (!isPureBlack || brightness != Brightness.dark) {
      return this;
    }
    if (m3) {
      return copyWith(
        surface: Colors.black,
        surfaceDim: Colors.black,
        surfaceContainerLowest: Colors.black,
        surfaceContainerLow: surfaceContainerLow.withTone(4),
        surfaceContainer: surfaceContainer.withTone(6),
        surfaceContainerHigh: surfaceContainerHigh.withTone(11),
        surfaceContainerHighest: surfaceContainerHighest.withTone(16),
        surfaceBright: surfaceBright.withTone(18),
      );
    }
    final shift = surface.tone;
    Color lower(Color color) => color.shiftTone(-shift);

    return copyWith(
      surface: Colors.black,
      surfaceDim: Colors.black,
      surfaceContainerLowest: Colors.black,
      surfaceContainerLow: lower(surfaceContainerLow),
      surfaceContainer: lower(surfaceContainer),
      surfaceContainerHigh: lower(surfaceContainerHigh),
      surfaceContainerHighest: lower(surfaceContainerHighest),
      surfaceBright: lower(surfaceBright),
    );
  }

  /// How far iOS 27 dims behind a sheet, as far as behind an alert.
  Color get modalScrim => alertScrim;

  /// How far iOS 27 dims behind an alert.
  Color get alertScrim =>
      scrim.withValues(alpha: brightness == Brightness.dark ? 0.48 : 0.2);

  /// Material 3 standard modal scrim (32%).
  Color get m3Scrim => scrim.withValues(alpha: 0.32);

  /// iOS 27's systemRed, which an alert's destructive action takes.
  Color get destructive =>
      Color(brightness == Brightness.dark ? 0xFFFF4245 : 0xFFFF383C);

  Color _toneOf(TonalPalette palette, int light, int dark) =>
      Color(palette.get(brightness == Brightness.dark ? dark : light));

  Color get success => _toneOf(_successPalette, 40, 80);

  Color get successContainer => _toneOf(_successPalette, 90, 30);

  Color get onSuccessContainer => _toneOf(_successPalette, 30, 90);

  Color get warning => _toneOf(_warningPalette, 40, 80);

  Color get warningContainer => _toneOf(_warningPalette, 90, 30);

  Color get onWarningContainer => _toneOf(_warningPalette, 30, 90);
}
