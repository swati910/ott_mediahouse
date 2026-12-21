import 'package:flutter/material.dart';
import 'package:media_house/app/provider/themeProvider.dart';
import 'package:media_house/app/ui/pages/analytics_page/analytics_colors.dart';
import 'package:provider/provider.dart';

/// Dashboard summary tile: tinted icon badge, label and value on a flat,
/// bordered surface (same radius and border as the other dashboard cards).
/// Colours follow the theme; the value uses the brand accent, lightened in
/// Dark theme so it stays readable.
// ignore: must_be_immutable
class BuildSummaryCard extends StatelessWidget {
  IconData icon;
  String title;
  String value;
  final VoidCallback? onTap; // Accept onTap function
  BuildSummaryCard({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Provider.of<ThemeProvider>(context, listen: true).getTheme;
    final accent = analyticsAccentText(theme);
    final radius = BorderRadius.circular(16);
    return Material(
      color: theme.cardColor,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        hoverColor: theme.primaryColor.withValues(alpha: 0.05),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: theme.dividerColor.withValues(alpha: .25)),
          ),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: theme.primaryColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, size: 20, color: accent),
                  ),
                  const Spacer(),
                  if (onTap != null)
                    Icon(Icons.chevron_right_rounded,
                        size: 18,
                        color: theme.canvasColor.withValues(alpha: 0.35)),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: theme.canvasColor.withValues(alpha: 0.7),
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: theme.canvasColor,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
