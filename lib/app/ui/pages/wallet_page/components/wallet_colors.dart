import 'package:flutter/material.dart';

/// Theme-aware icon / semantic colours for the Wallet page.
///
/// Material 500 shades (Colors.green / red / orange) are too pale on the
/// light surfaces (grey[100] / white), and the brand red is too dark on the
/// dark card (grey[900]); these pick a shade that stands out in each theme.

bool walletIsDark(ThemeData theme) => theme.brightness == Brightness.dark;

/// Brand accent for icons and accent text.
Color walletAccent(ThemeData theme) => walletIsDark(theme)
    ? Color.lerp(theme.primaryColor, Colors.white, 0.35)!
    : theme.primaryColor;

/// Credit / success.
Color walletCredit(ThemeData theme) =>
    walletIsDark(theme) ? Colors.green.shade300 : Colors.green.shade700;

/// Debit / failure / error.
Color walletDebit(ThemeData theme) =>
    walletIsDark(theme) ? Colors.red.shade300 : Colors.red.shade700;

/// Pending / held / warning.
Color walletWarning(ThemeData theme) =>
    walletIsDark(theme) ? Colors.orange.shade300 : Colors.orange.shade800;

/// Neutral, decorative icons on theme surfaces.
Color walletNeutralIcon(ThemeData theme) =>
    theme.canvasColor.withValues(alpha: 0.6);
