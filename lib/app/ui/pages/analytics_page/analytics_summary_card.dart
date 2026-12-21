import 'package:flutter/material.dart';

import 'analytics_colors.dart';

/// Summary card used on the Analytics page: tinted icon, caption and a
/// brand-coloured value. Theme-aware for Light and Dark.
class AnalyticsSummaryCard extends StatelessWidget {
  const AnalyticsSummaryCard({
    super.key,
    required this.theme,
    required this.title,
    required this.icon,
    required this.color,
    this.value,
    this.valueWidget,
    this.tooltip,
  }) : assert(value != null || valueWidget != null);

  final ThemeData theme;
  final String title;
  final IconData icon;
  final Color color;
  final String? value;

  /// Replaces the value text (e.g. a loading indicator).
  final Widget? valueWidget;

  /// When set, an info icon with this tooltip is shown next to the title.
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final accent = analyticsDataColor(color, theme);
    final secondary = analyticsSecondaryText(theme);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: accent, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        style: TextStyle(fontSize: 12, color: secondary),
                      ),
                    ),
                    if (tooltip != null) ...[
                      const SizedBox(width: 4),
                      Tooltip(
                        message: tooltip!,
                        child: Icon(Icons.info_outline,
                            size: 14, color: secondary),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                valueWidget ??
                    Text(
                      value!,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: analyticsAccentText(theme),
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
