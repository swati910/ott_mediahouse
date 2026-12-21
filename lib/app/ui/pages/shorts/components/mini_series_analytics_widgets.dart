import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/analytics/mini_series_detail_analytics_service.dart';

/// Shared theme tokens, 4-decimal INR formatting, date filter dropdown,
/// skeleton loaders, status badges, section errors and pagination widgets for
/// the redesigned Mini Series Detail page.

const Color kMiniSeriesPrimaryRed = Color(0xFFCD2027);
const Color kMiniSeriesDarkNavy = Color(0xFF1E293B);
const Color kMiniSeriesLightGrey = Color(0xFFCBD5E1);

bool msIsDark(ThemeData theme) => theme.brightness == Brightness.dark;

Color msPageBg(ThemeData theme) =>
    msIsDark(theme) ? const Color(0xFF0A0A0C) : const Color(0xFFF6F7F9);

Color msCardBg(ThemeData theme) =>
    msIsDark(theme) ? const Color(0xFF16161A) : Colors.white;

Color msEarningsCardBg(ThemeData theme) =>
    msIsDark(theme) ? const Color(0xFF281214) : const Color(0xFFFFF5F5);

Color msEarningsCardBorder(ThemeData theme) => msIsDark(theme)
    ? kMiniSeriesPrimaryRed.withValues(alpha: 0.45)
    : kMiniSeriesPrimaryRed.withValues(alpha: 0.28);

Color msBorderColor(ThemeData theme) => msIsDark(theme)
    ? Colors.white.withValues(alpha: 0.10)
    : const Color(0xFFE5E7EB);

Color msTableHeaderBg(ThemeData theme) =>
    msIsDark(theme) ? const Color(0xFF1F2026) : const Color(0xFFF8FAFC);

Color msTextPrimary(ThemeData theme) =>
    msIsDark(theme) ? Colors.white : const Color(0xFF111827);

Color msTextSecondary(ThemeData theme) =>
    msIsDark(theme) ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);

Color msAccentText(ThemeData theme) => msIsDark(theme)
    ? Color.lerp(kMiniSeriesPrimaryRed, Colors.white, 0.25)!
    : kMiniSeriesPrimaryRed;

List<BoxShadow> msCardShadow(ThemeData theme) => [
      BoxShadow(
        color: Colors.black.withValues(alpha: msIsDark(theme) ? 0.28 : 0.035),
        blurRadius: 12,
        offset: const Offset(0, 2),
      ),
    ];

BoxDecoration msCardDecoration(ThemeData theme, {double radius = 14}) =>
    BoxDecoration(
      color: msCardBg(theme),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: msBorderColor(theme)),
      boxShadow: msCardShadow(theme),
    );

/// Four-decimal INR formatter (`₹5.4958`, `₹12.7000`, `₹100.0000`).
/// Returns `—` when [value] is null so missing API data is never shown as 0.
final NumberFormat _inrFourDp = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 4,
);

String formatMiniSeriesInr(num? value) {
  if (value == null || !value.isFinite) return '—';
  return _inrFourDp.format(value);
}

/// Compact axis label for Y-axis currency values.
String formatMiniSeriesCompactInr(num value) {
  if (!value.isFinite) return '₹0';
  final abs = value.abs();
  if (abs >= 100000) return '₹${(value / 100000).toStringAsFixed(1)}L';
  if (abs >= 1000) return '₹${(value / 1000).toStringAsFixed(1)}k';
  if (value == value.roundToDouble()) return '₹${value.toInt()}';
  if (abs >= 10) return '₹${value.toStringAsFixed(2)}';
  return '₹${value.toStringAsFixed(4)}';
}

final NumberFormat _intFmt = NumberFormat('#,##0', 'en_IN');

String formatMiniSeriesInt(int? value) {
  if (value == null) return '—';
  return _intFmt.format(value);
}

final DateFormat _dateFmt = DateFormat('dd MMM yyyy');
final DateFormat _dateTimeFmt = DateFormat('dd MMM yyyy, hh:mm a');

String formatMiniSeriesDate(DateTime? dt) =>
    dt == null ? '—' : _dateFmt.format(dt);

String formatMiniSeriesDateTime(DateTime? dt) =>
    dt == null ? '—' : _dateTimeFmt.format(dt);

/// Shows a neutral pill or colored status badge.
class MsStatusBadge extends StatelessWidget {
  const MsStatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.solid = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool solid;

  factory MsStatusBadge.fromStatus(String? status, ThemeData theme) {
    final text = (status ?? '').trim();
    if (text.isEmpty) {
      return MsStatusBadge(
        label: '—',
        color: msTextSecondary(theme),
      );
    }
    final upper = text.toUpperCase();
    Color c;
    if (upper.contains('FAIL') ||
        upper.contains('REJECT') ||
        upper.contains('CANCEL') ||
        upper.contains('EXDIR') ||
        upper.contains('EXPIR') ||
        upper.contains('INACTIVE')) {
      c = const Color(0xFFDC2626);
    } else if (upper.contains('PEND') ||
        upper.contains('PARTIAL') ||
        upper.contains('PROCESS') ||
        upper.contains('REVIEW') ||
        upper.contains('ACTIVE') ||
        upper.contains('UNREDEEM')) {
      c = msIsDark(theme) ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
    } else if (upper.contains('SUCCESS') ||
        upper.contains('PAID') ||
        upper.contains('COMPLET') ||
        upper.contains('SETTL') ||
        upper.contains('CLAIM') ||
        upper.contains('REDEEM') ||
        upper.contains('APPROV') ||
        upper.contains('PUBLISH')) {
      c = msIsDark(theme) ? const Color(0xFF34D399) : const Color(0xFF059669);
    } else {
      c = msIsDark(theme) ? const Color(0xFF93C5FD) : const Color(0xFF2563EB);
    }
    final pretty = text
        .replaceAll(RegExp(r'[_\-]+'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
        .join(' ');
    return MsStatusBadge(label: pretty, color: c);
  }

  @override
  Widget build(BuildContext context) {
    final fg = solid ? Colors.white : color;
    final bg = solid ? color : color.withValues(alpha: 0.12);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: solid ? null : Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Date range dropdown with preset options and Custom Date Range picker.
class MsDateFilterDropdown extends StatelessWidget {
  const MsDateFilterDropdown({
    super.key,
    required this.value,
    required this.onChanged,
    this.compact = false,
  });

  final MiniSeriesDateFilter value;
  final ValueChanged<MiniSeriesDateFilter> onChanged;
  final bool compact;

  Future<void> _selectPreset(
    BuildContext context,
    MiniSeriesDatePreset preset,
  ) async {
    if (preset == MiniSeriesDatePreset.custom) {
      final now = DateTime.now();
      final initialStart =
          value.startDate ?? now.subtract(const Duration(days: 29));
      final initialEnd = value.endDate ?? now;
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: now,
        initialDateRange: DateTimeRange(start: initialStart, end: initialEnd),
        builder: (ctx, child) {
          final theme = Theme.of(ctx);
          return Theme(
            data: theme.copyWith(
              colorScheme: theme.colorScheme.copyWith(
                primary: kMiniSeriesPrimaryRed,
                onPrimary: Colors.white,
              ),
            ),
            child: child!,
          );
        },
      );
      if (picked != null) {
        onChanged(MiniSeriesDateFilter.fromPreset(
          MiniSeriesDatePreset.custom,
          customStart: picked.start,
          customEnd: picked.end,
        ));
      }
      return;
    }
    onChanged(MiniSeriesDateFilter.fromPreset(preset));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopupMenuButton<MiniSeriesDatePreset>(
      tooltip: 'Filter by date range',
      initialValue: value.preset,
      onSelected: (preset) => _selectPreset(context, preset),
      color: msCardBg(theme),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: msBorderColor(theme)),
      ),
      itemBuilder: (ctx) => [
        for (final preset in MiniSeriesDatePreset.values)
          PopupMenuItem<MiniSeriesDatePreset>(
            value: preset,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    preset.label,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: preset == value.preset
                          ? FontWeight.w700
                          : FontWeight.w400,
                      color: preset == value.preset
                          ? msAccentText(theme)
                          : msTextPrimary(theme),
                    ),
                  ),
                ),
                if (preset == value.preset)
                  Icon(Icons.check_rounded,
                      size: 16, color: msAccentText(theme)),
              ],
            ),
          ),
      ],
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 12,
          vertical: compact ? 7 : 8,
        ),
        decoration: BoxDecoration(
          color: msCardBg(theme),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: msBorderColor(theme)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.calendar_today_outlined,
                size: 14, color: msTextSecondary(theme)),
            const SizedBox(width: 7),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: compact ? 140 : 210),
              child: Text(
                value.displayLabel,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: msTextPrimary(theme),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.keyboard_arrow_down_rounded,
                size: 18, color: msTextSecondary(theme)),
          ],
        ),
      ),
    );
  }
}

/// Summary KPI card matching the reference styling.
class MsSummaryCard extends StatelessWidget {
  const MsSummaryCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.highlighted = false,
    this.subtitle,
  });

  final String label;
  final String value;
  final IconData icon;
  final bool highlighted;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = highlighted ? msEarningsCardBg(theme) : msCardBg(theme);
    final border =
        highlighted ? msEarningsCardBorder(theme) : msBorderColor(theme);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border, width: highlighted ? 1.2 : 1),
        boxShadow: msCardShadow(theme),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: kMiniSeriesPrimaryRed.withValues(
                    alpha: highlighted ? 0.14 : 0.08,
                  ),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 18, color: kMiniSeriesPrimaryRed),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: highlighted
                        ? msAccentText(theme)
                        : msTextSecondary(theme),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: msTextPrimary(theme),
                letterSpacing: -0.3,
              ),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: msTextSecondary(theme),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Subtle animated shimmer bar used for section skeleton loaders.
class MsSkeletonBox extends StatefulWidget {
  const MsSkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = 8,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  State<MsSkeletonBox> createState() => _MsSkeletonBoxState();
}

class _MsSkeletonBoxState extends State<MsSkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = msIsDark(theme)
        ? Colors.white.withValues(alpha: 0.06)
        : const Color(0xFFECEFF3);
    final peak = msIsDark(theme)
        ? Colors.white.withValues(alpha: 0.12)
        : const Color(0xFFF6F8FA);
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: Color.lerp(base, peak, _ctrl.value),
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

/// Skeleton row for table/list sections.
class MsTableSkeleton extends StatelessWidget {
  const MsTableSkeleton({super.key, this.rows = 5});
  final int rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < rows; i++) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
            child: Row(
              children: const [
                MsSkeletonBox(width: 44, height: 36, radius: 6),
                SizedBox(width: 12),
                Expanded(flex: 3, child: MsSkeletonBox(height: 14)),
                SizedBox(width: 16),
                Expanded(child: MsSkeletonBox(height: 14)),
                SizedBox(width: 16),
                Expanded(child: MsSkeletonBox(height: 14)),
                SizedBox(width: 16),
                Expanded(child: MsSkeletonBox(height: 14)),
              ],
            ),
          ),
          if (i < rows - 1) const Divider(height: 1),
        ],
      ],
    );
  }
}

/// Section-level error panel with Retry button.
class MsErrorBanner extends StatelessWidget {
  const MsErrorBanner({
    super.key,
    required this.message,
    required this.onRetry,
    this.compact = false,
  });

  final String message;
  final VoidCallback onRetry;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final errColor =
        msIsDark(theme) ? Colors.red.shade300 : Colors.red.shade700;
    return Container(
      padding: EdgeInsets.all(compact ? 14 : 20),
      decoration: BoxDecoration(
        color: kMiniSeriesPrimaryRed.withValues(
          alpha: msIsDark(theme) ? 0.12 : 0.05,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: kMiniSeriesPrimaryRed.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 20, color: errColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 13, color: msTextPrimary(theme)),
            ),
          ),
          const SizedBox(width: 8),
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Retry'),
            style: TextButton.styleFrom(
              foregroundColor: msAccentText(theme),
            ),
          ),
        ],
      ),
    );
  }
}

/// Empty / unavailable state box.
class MsEmptyState extends StatelessWidget {
  const MsEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: msTextSecondary(theme).withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 26, color: msTextSecondary(theme)),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: msTextPrimary(theme),
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Text(
                  subtitle!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: msTextSecondary(theme),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Subtle informational notice (e.g. legacy attribution gap).
class MsInfoBanner extends StatelessWidget {
  const MsInfoBanner({
    super.key,
    required this.message,
    this.icon = Icons.info_outline_rounded,
  });

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent =
        msIsDark(theme) ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: msIsDark(theme) ? 0.12 : 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: msTextPrimary(theme),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact pagination footer.
class MsPaginationBar extends StatelessWidget {
  const MsPaginationBar({
    super.key,
    required this.page,
    required this.totalPages,
    required this.totalElements,
    required this.canNext,
    required this.onPageChanged,
    this.loading = false,
  });

  final int page;
  final int totalPages;
  final int totalElements;
  final bool canNext;
  final ValueChanged<int> onPageChanged;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasPrev = page > 0 && !loading;
    final hasNext = (canNext || page + 1 < totalPages) && !loading;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Text(
            'Page ${page + 1} of $totalPages • ${formatMiniSeriesInt(totalElements)} total',
            style: TextStyle(fontSize: 12.5, color: msTextSecondary(theme)),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton.icon(
                onPressed: hasPrev ? () => onPageChanged(page - 1) : null,
                icon: const Icon(Icons.chevron_left_rounded, size: 16),
                label: const Text('Previous'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: msTextPrimary(theme),
                  side: BorderSide(color: msBorderColor(theme)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  minimumSize: const Size(0, 34),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: hasNext ? () => onPageChanged(page + 1) : null,
                icon: const Icon(Icons.chevron_right_rounded, size: 16),
                iconAlignment: IconAlignment.end,
                label: const Text('Next'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: msTextPrimary(theme),
                  side: BorderSide(color: msBorderColor(theme)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  minimumSize: const Size(0, 34),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Reusable search input matching Filmytell card styling.
class MsSearchField extends StatelessWidget {
  const MsSearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onSubmitted,
    this.onClear,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onSubmitted;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TextField(
      controller: controller,
      onSubmitted: onSubmitted,
      textInputAction: TextInputAction.search,
      style: TextStyle(fontSize: 13.5, color: msTextPrimary(theme)),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 13, color: msTextSecondary(theme)),
        prefixIcon:
            Icon(Icons.search_rounded, size: 18, color: msTextSecondary(theme)),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                icon: Icon(Icons.close_rounded,
                    size: 16, color: msTextSecondary(theme)),
                onPressed: () {
                  controller.clear();
                  if (onClear != null) {
                    onClear!();
                  } else {
                    onSubmitted('');
                  }
                },
              ),
        isDense: true,
        filled: true,
        fillColor: msCardBg(theme),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: msBorderColor(theme)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: msBorderColor(theme)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide:
              const BorderSide(color: kMiniSeriesPrimaryRed, width: 1.2),
        ),
      ),
    );
  }
}

/// Thumbnail image with aspect ratio, rounded corners, and clean fallback.
class MsEpisodeThumb extends StatelessWidget {
  const MsEpisodeThumb({
    super.key,
    required this.url,
    required this.label,
    this.width = 56,
    this.height = 40,
  });

  final String? url;
  final String label;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final src = (url ?? '').trim();
    final fallback = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: kMiniSeriesPrimaryRed.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: kMiniSeriesPrimaryRed,
        ),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: src.isEmpty
          ? fallback
          : Image.network(
              src,
              width: width,
              height: height,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => fallback,
            ),
    );
  }
}
