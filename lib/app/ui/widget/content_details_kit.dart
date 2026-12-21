import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

/// Shared, presentation-only building blocks for the content details screens
/// (Movie / Short Film, Series, Mini-Series). They only lay out data handed
/// to them; no data loading, state or actions live here.

/// Returns [value] as display text, or null when it carries no information
/// (null, empty, "null", "N/A", "NA"), so callers can hide empty rows.
String? detailsText(dynamic value) {
  if (value == null) return null;
  final text = value.toString().trim();
  if (text.isEmpty) return null;
  final lower = text.toLowerCase();
  if (lower == 'null' || lower == 'n/a' || lower == 'na') return null;
  return text;
}

/// Non-empty, trimmed entries of [values].
List<String> detailsList(Iterable<dynamic>? values) => (values ?? const [])
    .map(detailsText)
    .whereType<String>()
    .toList(growable: false);

/// "Yes" / "No" for boolean-like values; null when unknown.
String? detailsBool(dynamic value) {
  if (value == null) return null;
  if (value is bool) return value ? 'Yes' : 'No';
  final text = value.toString().trim().toLowerCase();
  if (const ['true', '1', 'yes', 'y'].contains(text)) return 'Yes';
  if (const ['false', '0', 'no', 'n'].contains(text)) return 'No';
  return detailsText(value);
}

/// Formats an epoch (seconds or milliseconds) as `dd-MM-yyyy`, optionally
/// with time; null for missing values.
String? detailsEpoch(dynamic epoch, {bool withTime = false}) {
  final raw = epoch is num ? epoch.toInt() : int.tryParse('${epoch ?? ''}');
  if (raw == null || raw <= 0) return null;
  final date = DateTime.fromMillisecondsSinceEpoch(
    raw > 9999999999 ? raw : raw * 1000,
  );
  String two(int v) => v.toString().padLeft(2, '0');
  final day = '${two(date.day)}-${two(date.month)}-${date.year}';
  return withTime ? '$day ${two(date.hour)}:${two(date.minute)}' : day;
}

/// One label/value entry for [DetailsInfoGrid]. Entries without a value are
/// not rendered.
class DetailsField {
  final String label;
  final String? value;
  final IconData? icon;
  const DetailsField(this.label, this.value, {this.icon});

  bool get hasValue => detailsText(value) != null;
}

/// A small icon + text item for the hero meta row.
class HeroMeta {
  final IconData? icon;
  final Widget? leading;
  final String? text;
  const HeroMeta(this.text, {this.icon, this.leading});
}

/// Cinematic top section: blurred backdrop, poster, badges, title, meta row,
/// genre chips, description and the screen's existing action buttons.
class ContentDetailsHero extends StatelessWidget {
  final ThemeData theme;
  final String? backdropUrl;
  final Widget poster;

  /// Width share of the poster in the side-by-side (wide) layout.
  final int posterFlex;
  final int infoFlex;

  /// Maximum poster width in the stacked (narrow) layout.
  final double narrowPosterMaxWidth;
  final List<Widget> badges;
  final String title;
  final String? subtitle;
  final List<HeroMeta> meta;
  final List<String> genres;
  final Widget? description;
  final Widget? actions;

  const ContentDetailsHero({
    super.key,
    required this.theme,
    required this.poster,
    required this.title,
    this.backdropUrl,
    this.posterFlex = 4,
    this.infoFlex = 7,
    this.narrowPosterMaxWidth = 520,
    this.badges = const [],
    this.subtitle,
    this.meta = const [],
    this.genres = const [],
    this.description,
    this.actions,
  });

  static const _radius = 22.0;

  @override
  Widget build(BuildContext context) {
    final backdrop = detailsText(backdropUrl);
    return ClipRRect(
      borderRadius: BorderRadius.circular(_radius),
      child: Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(color: const Color(0xFF0E0F14)),
          ),
          if (backdrop != null)
            Positioned.fill(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                child: Image.network(
                  backdrop,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.black.withValues(alpha: 0.55),
                    Colors.black.withValues(alpha: 0.82),
                  ],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    theme.primaryColor.withValues(alpha: 0.28),
                    Colors.transparent,
                  ],
                  stops: const [0, 0.55],
                ),
              ),
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 820;
              final padding = wide ? 24.0 : 16.0;
              final info = _info(wide);
              return Padding(
                padding: EdgeInsets.all(padding),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: posterFlex, child: _framedPoster()),
                          SizedBox(width: padding),
                          Expanded(flex: infoFlex, child: info),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: narrowPosterMaxWidth,
                              ),
                              child: _framedPoster(),
                            ),
                          ),
                          const SizedBox(height: 16),
                          info,
                        ],
                      ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _framedPoster() {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: poster,
      ),
    );
  }

  Widget _info(bool wide) {
    final metaItems = meta.where((m) => detailsText(m.text) != null).toList();
    final genreItems = detailsList(genres);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (badges.isNotEmpty) ...[
          Wrap(spacing: 8, runSpacing: 8, children: badges),
          const SizedBox(height: 14),
        ],
        Text(
          title,
          style: TextStyle(
            color: Colors.white,
            fontSize: wide ? 34 : 26,
            fontWeight: FontWeight.w800,
            height: 1.1,
            letterSpacing: -0.3,
          ),
        ),
        if (detailsText(subtitle) != null) ...[
          const SizedBox(height: 6),
          Text(
            subtitle!,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.75),
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
        if (metaItems.isNotEmpty) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 16,
            runSpacing: 10,
            children: metaItems.map(_metaItem).toList(),
          ),
        ],
        if (genreItems.isNotEmpty) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: genreItems.map(HeroPill.new).toList(),
          ),
        ],
        if (description != null) ...[
          const SizedBox(height: 16),
          DefaultTextStyle.merge(
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.86),
              fontSize: 14,
              height: 1.55,
            ),
            child: description!,
          ),
        ],
        if (actions != null) ...[
          const SizedBox(height: 20),
          actions!,
        ],
      ],
    );
  }

  Widget _metaItem(HeroMeta m) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (m.leading != null) ...[
          SizedBox(height: 16, width: 16, child: m.leading),
          const SizedBox(width: 6),
        ] else if (m.icon != null) ...[
          Icon(m.icon, size: 16, color: Colors.white.withValues(alpha: 0.8)),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            m.text!,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.92),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// Translucent pill for use on the dark hero.
class HeroPill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color? color;
  final Color? textColor;
  const HeroPill(this.label,
      {super.key, this.icon, this.color, this.textColor});

  @override
  Widget build(BuildContext context) {
    final fg = textColor ?? Colors.white;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: color ?? Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(30),
        border: color == null
            ? Border.all(color: Colors.white.withValues(alpha: 0.18))
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

/// Card used for every section below the hero.
class DetailsSection extends StatelessWidget {
  final ThemeData theme;
  final String title;
  final IconData? icon;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;

  const DetailsSection({
    super.key,
    required this.theme,
    required this.title,
    required this.child,
    this.icon,
    this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.all(18),
  });

  @override
  Widget build(BuildContext context) {
    return DetailsSurface(
      theme: theme,
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(builder: (context, constraints) {
            final heading = DetailsHeading(
              theme: theme,
              title: title,
              icon: icon,
              subtitle: subtitle,
            );
            if (trailing == null) return heading;
            if (constraints.maxWidth < 460) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [heading, const SizedBox(height: 10), trailing!],
              );
            }
            return Row(
              children: [
                Expanded(child: heading),
                const SizedBox(width: 12),
                trailing!,
              ],
            );
          }),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

/// Section heading with an accent bar.
class DetailsHeading extends StatelessWidget {
  final ThemeData theme;
  final String title;
  final IconData? icon;
  final String? subtitle;
  const DetailsHeading({
    super.key,
    required this.theme,
    required this.title,
    this.icon,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 22,
          decoration: BoxDecoration(
            color: theme.primaryColor,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 10),
        if (icon != null) ...[
          Icon(icon, size: 18, color: theme.primaryColor),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: theme.canvasColor,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (detailsText(subtitle) != null)
                Text(
                  subtitle!,
                  style: TextStyle(
                    color: theme.canvasColor.withValues(alpha: 0.6),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Rounded card surface in the app's card colour.
class DetailsSurface extends StatelessWidget {
  final ThemeData theme;
  final Widget child;
  final EdgeInsetsGeometry padding;
  const DetailsSurface({
    super.key,
    required this.theme,
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: theme.canvasColor.withValues(alpha: 0.07),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Responsive grid of label/value tiles; fields without a value are hidden.
class DetailsInfoGrid extends StatelessWidget {
  final ThemeData theme;
  final List<DetailsField> fields;
  final String? emptyText;
  const DetailsInfoGrid({
    super.key,
    required this.theme,
    required this.fields,
    this.emptyText,
  });

  @override
  Widget build(BuildContext context) {
    final visible = fields.where((f) => f.hasValue).toList();
    if (visible.isEmpty) {
      return emptyText == null
          ? const SizedBox.shrink()
          : Text(
              emptyText!,
              style: TextStyle(color: theme.canvasColor.withValues(alpha: 0.6)),
            );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 900 ? 3 : (width >= 520 ? 2 : 1);
        const gap = 12.0;
        final tileWidth = (width - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: visible
              .map((f) => SizedBox(width: tileWidth, child: _tile(f)))
              .toList(),
        );
      },
    );
  }

  Widget _tile(DetailsField field) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: theme.canvasColor.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.canvasColor.withValues(alpha: 0.06)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (field.icon != null) ...[
            Icon(field.icon, size: 18, color: theme.primaryColor),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  field.label.toUpperCase(),
                  style: TextStyle(
                    color: theme.canvasColor.withValues(alpha: 0.55),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  detailsText(field.value)!,
                  style: TextStyle(
                    color: theme.canvasColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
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

/// Labelled group of chips (genres, languages, formats, regions...). Renders
/// nothing when [values] is empty.
class DetailsChipGroup extends StatelessWidget {
  final ThemeData theme;
  final String label;
  final List<String> values;
  final IconData? icon;
  const DetailsChipGroup({
    super.key,
    required this.theme,
    required this.label,
    required this.values,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final items = detailsList(values);
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon,
                    size: 15, color: theme.canvasColor.withValues(alpha: 0.6)),
                const SizedBox(width: 6),
              ],
              Text(
                label.toUpperCase(),
                style: TextStyle(
                  color: theme.canvasColor.withValues(alpha: 0.55),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: items
                .map(
                  (v) => Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: theme.primaryColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Text(
                      v,
                      style: TextStyle(
                        color: theme.primaryColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }
}

/// One metric for [DetailsStatGrid].
class DetailsStat {
  final IconData icon;
  final String label;
  final String value;
  final Widget? leading;
  const DetailsStat(this.icon, this.label, this.value, {this.leading});
}

/// Responsive row/grid of metric cards.
class DetailsStatGrid extends StatelessWidget {
  final ThemeData theme;
  final List<DetailsStat> stats;
  const DetailsStatGrid({super.key, required this.theme, required this.stats});

  @override
  Widget build(BuildContext context) {
    if (stats.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final maxColumns = width >= 1000 ? 6 : (width >= 700 ? 4 : 2);
        final columns = stats.length < maxColumns ? stats.length : maxColumns;
        const gap = 12.0;
        final tileWidth = (width - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: stats
              .map((s) => SizedBox(width: tileWidth, child: _card(s)))
              .toList(),
        );
      },
    );
  }

  Widget _card(DetailsStat stat) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            theme.primaryColor.withValues(alpha: 0.14),
            theme.primaryColor.withValues(alpha: 0.04),
          ],
        ),
        border: Border.all(color: theme.primaryColor.withValues(alpha: 0.16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 34,
            width: 34,
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: theme.primaryColor.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(10),
            ),
            child: stat.leading ??
                Icon(stat.icon, size: 19, color: theme.primaryColor),
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              stat.value,
              style: TextStyle(
                color: theme.canvasColor,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            stat.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: theme.canvasColor.withValues(alpha: 0.65),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
