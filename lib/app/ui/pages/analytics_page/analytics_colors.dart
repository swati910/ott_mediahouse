import 'package:flutter/material.dart';

/// Theme-aware colours for the Analytics page.
///
/// The brand red (`theme.primaryColor`) is only ~2.9:1 against the dark card
/// surface (grey[900]), which is too low for text. In Dark theme, text and
/// lines that use the brand colour get a lighter tint of it instead; in Light
/// theme the brand colour is returned unchanged.

bool analyticsIsDark(ThemeData theme) => theme.brightness == Brightness.dark;

/// Brand-coloured text (headings, values, labels) readable on the theme's
/// card / page surfaces.
Color analyticsAccentText(ThemeData theme) => analyticsIsDark(theme)
    ? Color.lerp(theme.primaryColor, Colors.white, 0.35)!
    : theme.primaryColor;

/// Secondary / caption text (descriptions, empty states, small labels).
Color analyticsSecondaryText(ThemeData theme) =>
    theme.canvasColor.withValues(alpha: 0.7);

/// A semantic data colour (e.g. Colors.green for "approved") adjusted so it
/// stays readable on the dark card surface. Light theme is unchanged.
Color analyticsDataColor(Color color, ThemeData theme) {
  if (!analyticsIsDark(theme)) return color;
  if (color is MaterialColor) return color.shade300;
  if (color is MaterialAccentColor) return color.shade100;
  return Color.lerp(color, Colors.white, 0.3)!;
}

/// Green used for money values: darker in Light (green[500] is only ~2.5:1 on
/// a light surface), lighter in Dark.
Color analyticsMoneyColor(ThemeData theme) =>
    analyticsIsDark(theme) ? Colors.green.shade300 : Colors.green.shade700;
