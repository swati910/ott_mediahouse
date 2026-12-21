import 'package:flutter/material.dart';

import '../../../../../data/models/response/short_detail_response.dart';
import '../../../../core/constant/image_constant.dart';
import '../../../widget/content_details_kit.dart';

/// Presentation-only building blocks of the Mini Series detail page
/// ([ShortMasterPage]). They only lay out the data handed to them; loading,
/// state and every action (play / edit / delete / add) stay on the page and
/// are passed in as callbacks.

// ---------------------------------------------------------------------------
// Formatting helpers (never return "null" / empty junk)
// ---------------------------------------------------------------------------

/// Whole count with thousands separators (`12345` -> `12,345`); 0 when null.
String miniSeriesCount(int? value) {
  final n = value ?? 0;
  final digits = n.abs().toString();
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return n < 0 ? '-$out' : out.toString();
}

/// `mm:ss` (or `h:mm:ss`) for a duration in seconds; null when unknown.
String? miniSeriesDuration(int? seconds) {
  if (seconds == null || seconds <= 0) return null;
  String two(int v) => v.toString().padLeft(2, '0');
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

/// A coin price as entered (`10`, `1.5`); null when not set.
String? miniSeriesCoins(num? value) {
  if (value == null) return null;
  if (value == value.roundToDouble()) return value.toInt().toString();
  var text = value.toStringAsFixed(2);
  while (text.endsWith('0')) {
    text = text.substring(0, text.length - 1);
  }
  return text.endsWith('.') ? text.substring(0, text.length - 1) : text;
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// `07 Nov 2026` for an ISO date-time; null when missing or unreadable.
String? miniSeriesDate(String? iso) {
  final text = detailsText(iso);
  if (text == null) return null;
  final date = DateTime.tryParse(text)?.toLocal();
  if (date == null) return null;
  return '${date.day.toString().padLeft(2, '0')} ${_months[date.month - 1]} '
      '${date.year}';
}

/// `APPROVED` / `pending_review` -> `Approved` / `Pending Review`; null when
/// the API did not return a status.
String? miniSeriesStatusLabel(String? status) {
  final text = detailsText(status);
  if (text == null) return null;
  return text
      .replaceAll(RegExp(r'[_\-]+'), ' ')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
      .join(' ');
}

/// Solid colour for an approval status badge (white text is readable on it).
Color miniSeriesStatusColor(String? status) {
  final s = (status ?? '').toLowerCase();
  if (s.contains('reject') || s.contains('declin')) {
    return const Color(0xFFC62828);
  }
  if (s.contains('approv') || s.contains('publish') || s.contains('live')) {
    return const Color(0xFF2E7D32);
  }
  if (s.contains('pend') || s.contains('review') || s.contains('submit')) {
    return const Color(0xFFB45309);
  }
  return const Color(0xFF546E7A);
}

bool _isDark(ThemeData theme) => theme.brightness == Brightness.dark;

/// Readable green / amber for status text on the card surface.
Color _okColor(ThemeData theme) =>
    _isDark(theme) ? const Color(0xFF5BD68A) : const Color(0xFF1B7F45);
Color _warnColor(ThemeData theme) =>
    _isDark(theme) ? const Color(0xFFFFB74D) : const Color(0xFFB45309);

// ---------------------------------------------------------------------------
// Hero extras
// ---------------------------------------------------------------------------

/// "Episodes added" progress shown on the dark hero (white text).
class MiniSeriesHeroProgress extends StatelessWidget {
  const MiniSeriesHeroProgress({
    super.key,
    required this.theme,
    required this.added,
    required this.total,
  });

  final ThemeData theme;
  final int added;
  final int total;

  @override
  Widget build(BuildContext context) {
    final ratio = total <= 0 ? 0.0 : (added / total).clamp(0.0, 1.0);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.video_library_outlined,
                  size: 16, color: Colors.white),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  total > 0
                      ? '$added of $total episodes added'
                      : '$added episodes added',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 6,
              backgroundColor: Colors.white.withValues(alpha: 0.18),
              valueColor: AlwaysStoppedAnimation(theme.primaryColor),
            ),
          ),
        ],
      ),
    );
  }
}

/// Poster in 2:3 with a loading state and a fallback for missing / broken
/// images.
class MiniSeriesPoster extends StatelessWidget {
  const MiniSeriesPoster({super.key, required this.url, required this.title});

  final String? url;
  final String title;

  @override
  Widget build(BuildContext context) {
    final src = detailsText(url);
    final fallback = _PosterFallback(title: title);
    return AspectRatio(
      aspectRatio: 2 / 3,
      child: src == null
          ? fallback
          : Image.network(
              src,
              fit: BoxFit.cover,
              loadingBuilder: (_, child, progress) => progress == null
                  ? child
                  : Stack(fit: StackFit.expand, children: [
                      fallback,
                      const Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        ),
                      ),
                    ]),
              errorBuilder: (_, __, ___) => fallback,
            ),
    );
  }
}

class _PosterFallback extends StatelessWidget {
  const _PosterFallback({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2A2C36), Color(0xFF15161C)],
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.smart_display_outlined,
                  size: 44, color: Colors.white.withValues(alpha: 0.6)),
              if (detailsText(title) != null) ...[
                const SizedBox(height: 8),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.75),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// About (description + content information)
// ---------------------------------------------------------------------------

/// Full description (collapsible when long) and the content information grid.
class MiniSeriesAboutSection extends StatefulWidget {
  const MiniSeriesAboutSection({
    super.key,
    required this.theme,
    required this.description,
    required this.fields,
  });

  final ThemeData theme;
  final String? description;
  final List<DetailsField> fields;

  /// Descriptions longer than this are collapsed behind "Show more".
  static const collapseAfter = 420;

  @override
  State<MiniSeriesAboutSection> createState() => _MiniSeriesAboutSectionState();
}

class _MiniSeriesAboutSectionState extends State<MiniSeriesAboutSection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final text = detailsText(widget.description);
    final long =
        text != null && text.length > MiniSeriesAboutSection.collapseAfter;
    return DetailsSection(
      theme: theme,
      title: 'About this Series',
      icon: Icons.notes_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label(theme, 'Description'),
          const SizedBox(height: 8),
          if (text == null)
            Text(
              'No description added.',
              style: TextStyle(
                color: theme.canvasColor.withValues(alpha: 0.6),
                fontSize: 14,
                fontStyle: FontStyle.italic,
              ),
            )
          else ...[
            Text(
              text,
              key: const Key('miniSeriesDescription'),
              maxLines: long && !_expanded ? 5 : null,
              overflow: long && !_expanded
                  ? TextOverflow.ellipsis
                  : TextOverflow.clip,
              style: TextStyle(
                color: theme.canvasColor.withValues(alpha: 0.85),
                fontSize: 14.5,
                height: 1.6,
              ),
            ),
            if (long)
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: theme.primaryColor,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 36),
                ),
                onPressed: () => setState(() => _expanded = !_expanded),
                child: Text(_expanded ? 'Show less' : 'Show more'),
              ),
          ],
          const SizedBox(height: 20),
          Divider(height: 1, color: theme.canvasColor.withValues(alpha: 0.08)),
          const SizedBox(height: 18),
          _label(theme, 'Content Information'),
          const SizedBox(height: 12),
          DetailsInfoGrid(
            theme: theme,
            fields: widget.fields,
            emptyText: 'No content information available.',
          ),
        ],
      ),
    );
  }

  Widget _label(ThemeData theme, String text) => Text(
        text.toUpperCase(),
        style: TextStyle(
          color: theme.canvasColor.withValues(alpha: 0.55),
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      );
}

// ---------------------------------------------------------------------------
// Episodes
// ---------------------------------------------------------------------------

/// Episodes header (title, "x of N added", progress, Add Parts button) and a
/// responsive card grid, or an empty state.
class MiniSeriesEpisodesSection extends StatelessWidget {
  const MiniSeriesEpisodesSection({
    super.key,
    required this.theme,
    required this.parts,
    required this.totalParts,
    required this.addButton,
    required this.onPlay,
    required this.onEdit,
    required this.onDelete,
  });

  final ThemeData theme;

  /// Episodes in display order.
  final List<ShortPartModel> parts;
  final int totalParts;
  final Widget addButton;
  final void Function(ShortPartModel part) onPlay;
  final void Function(ShortPartModel part) onEdit;
  final void Function(ShortPartModel part) onDelete;

  static const _gap = 16.0;
  static const _minTileWidth = 210.0;

  @override
  Widget build(BuildContext context) {
    final added = parts.length;
    return DetailsSection(
      key: const Key('miniSeriesEpisodes'),
      theme: theme,
      title: 'Episodes',
      icon: Icons.video_collection_outlined,
      subtitle: '$added of $totalParts added',
      trailing: addButton,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (totalParts > 0) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: (added / totalParts).clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: theme.canvasColor.withValues(alpha: 0.08),
                valueColor: AlwaysStoppedAnimation(theme.primaryColor),
              ),
            ),
            const SizedBox(height: 18),
          ],
          if (parts.isEmpty) _empty() else _grid(),
        ],
      ),
    );
  }

  Widget _grid() {
    // Reserve the description lines on every card when any episode has one,
    // so cards in a row line up.
    final reserveDescription =
        parts.any((p) => detailsText(p.description) != null);
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final columns =
          ((width + _gap) / (_minTileWidth + _gap)).floor().clamp(2, 6);
      final tileWidth = (width - _gap * (columns - 1)) / columns;
      return Wrap(
        spacing: _gap,
        runSpacing: _gap,
        children: [
          for (final part in parts)
            SizedBox(
              width: tileWidth,
              child: MiniSeriesEpisodeCard(
                key: Key('miniSeriesEpisode-${part.partId ?? part.partNumber}'),
                theme: theme,
                part: part,
                compact: tileWidth < 190,
                reserveDescription: reserveDescription,
                onPlay: () => onPlay(part),
                onEdit: () => onEdit(part),
                onDelete: part.partId == null ? null : () => onDelete(part),
              ),
            ),
        ],
      );
    });
  }

  Widget _empty() {
    return Container(
      key: const Key('miniSeriesEpisodesEmpty'),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
      decoration: BoxDecoration(
        color: theme.canvasColor.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.canvasColor.withValues(alpha: 0.08)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.primaryColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.movie_filter_outlined,
                size: 30, color: theme.primaryColor),
          ),
          const SizedBox(height: 14),
          Text(
            'No episodes added yet',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: theme.canvasColor,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            totalParts > 0
                ? 'Use Add Parts to upload the $totalParts episodes of this series.'
                : 'Use Add Parts to upload the episodes of this series.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: theme.canvasColor.withValues(alpha: 0.65),
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

/// One episode: thumbnail with overlays (part number, Free badge, duration,
/// play), title, optional description, status / price / engagement and the
/// Play, Edit and Delete actions.
class MiniSeriesEpisodeCard extends StatelessWidget {
  const MiniSeriesEpisodeCard({
    super.key,
    required this.theme,
    required this.part,
    required this.onPlay,
    required this.onEdit,
    required this.onDelete,
    this.compact = false,
    this.reserveDescription = false,
  });

  final ThemeData theme;
  final ShortPartModel part;
  final VoidCallback onPlay;
  final VoidCallback onEdit;

  /// Null when the episode has no ID to delete by.
  final VoidCallback? onDelete;
  final bool compact;
  final bool reserveDescription;

  bool get _hasVideo => (part.videoUrl ?? '').trim().isNotEmpty;

  String get _number => part.partNumber?.toString() ?? '-';

  String get _title =>
      detailsText(part.title) ??
      (part.partNumber == null ? 'Untitled episode' : 'Episode $_number');

  @override
  Widget build(BuildContext context) {
    final description = detailsText(part.description);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.canvasColor.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: _isDark(theme) ? 0.3 : 0.07),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _thumbnail(),
          Padding(
            padding: EdgeInsets.fromLTRB(
                compact ? 10 : 12, 12, compact ? 10 : 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: theme.canvasColor,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (reserveDescription) ...[
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 34,
                    child: Text(
                      description ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: theme.canvasColor.withValues(alpha: 0.65),
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _chip(
                      icon: _hasVideo
                          ? Icons.check_circle_rounded
                          : Icons.cloud_off_rounded,
                      label: _hasVideo ? 'Uploaded' : 'No video',
                      color: _hasVideo ? _okColor(theme) : _warnColor(theme),
                    ),
                    if (!part.freePreviewFlag && part.coins != null)
                      _coinsChip(part.coins!),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _stat(Icons.visibility_outlined, part.views),
                    const SizedBox(width: 12),
                    _stat(Icons.favorite_border_rounded, part.likes),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: theme.canvasColor.withValues(alpha: 0.08)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Row(
              children: [
                Expanded(child: _playButton()),
                _iconAction(
                  tooltip: 'Edit episode',
                  icon: Icons.edit_outlined,
                  color: theme.canvasColor.withValues(alpha: 0.8),
                  onTap: onEdit,
                ),
                _iconAction(
                  tooltip: 'Delete episode',
                  icon: Icons.delete_outline_rounded,
                  color: const Color(0xFFE53935),
                  onTap: onDelete,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _thumbnail() {
    final src = detailsText(part.thumbnail);
    final duration = miniSeriesDuration(part.durationSec);
    final fallback = _thumbFallback();
    return AspectRatio(
      aspectRatio: 3 / 4,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (src == null)
            fallback
          else
            Image.network(
              src,
              fit: BoxFit.cover,
              loadingBuilder: (_, child, progress) => progress == null
                  ? child
                  : Stack(fit: StackFit.expand, children: [
                      fallback,
                      const Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        ),
                      ),
                    ]),
              errorBuilder: (_, __, ___) => fallback,
            ),
          // Scrims keep the overlay text readable on any image.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.45),
                  Colors.transparent,
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.6),
                ],
                stops: const [0, 0.28, 0.62, 1],
              ),
            ),
          ),
          if (_hasVideo)
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onPlay,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: Colors.white.withValues(alpha: 0.7),
                          width: 1.5),
                    ),
                    child: Icon(Icons.play_arrow_rounded,
                        color: Colors.white, size: compact ? 28 : 34),
                  ),
                ),
              ),
            ),
          Positioned(
            top: 8,
            left: 8,
            child: _overlayPill('PART $_number',
                color: Colors.black.withValues(alpha: 0.65)),
          ),
          if (part.freePreviewFlag)
            Positioned(
              top: 8,
              right: 8,
              child: _overlayPill('FREE',
                  icon: Icons.lock_open_rounded,
                  color: const Color(0xFF2E7D32)),
            ),
          if (duration != null)
            Positioned(
              bottom: 8,
              right: 8,
              child: _overlayPill(duration,
                  icon: Icons.schedule_rounded,
                  color: Colors.black.withValues(alpha: 0.7)),
            ),
        ],
      ),
    );
  }

  Widget _thumbFallback() {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(const Color(0xFF1E2029), theme.primaryColor, 0.25)!,
            const Color(0xFF14151B),
          ],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.movie_outlined,
                size: 34, color: Colors.white.withValues(alpha: 0.55)),
            const SizedBox(height: 6),
            Text(
              'Part $_number',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.75),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _overlayPill(String text, {IconData? icon, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: Colors.white),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(
      {required IconData icon, required String label, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _coinsChip(num coins) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF2B01E).withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 13,
            height: 13,
            child: Image.asset(
              ImageConstant.coin,
              errorBuilder: (_, __, ___) => const Icon(Icons.monetization_on,
                  size: 13, color: Color(0xFFF2B01E)),
            ),
          ),
          const SizedBox(width: 4),
          Text(
            // Exact value (0.1 stays 0.1); whole numbers without ".0".
            '${miniSeriesCoins(coins)} ${coins == 1 ? 'coin' : 'coins'}',
            style: TextStyle(
              color: theme.canvasColor.withValues(alpha: 0.85),
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(IconData icon, int? value) {
    final color = theme.canvasColor.withValues(alpha: 0.6);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(
          miniSeriesCount(value),
          style: TextStyle(
              color: color, fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  Widget _playButton() {
    final enabled = _hasVideo;
    final fg = enabled
        ? theme.primaryColor
        : theme.canvasColor.withValues(alpha: 0.35);
    return Tooltip(
      message: enabled ? 'Play episode' : 'No video uploaded',
      child: TextButton(
        onPressed: enabled ? onPlay : null,
        style: TextButton.styleFrom(
          foregroundColor: fg,
          disabledForegroundColor: fg,
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          alignment: Alignment.centerLeft,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.play_circle_outline_rounded, size: 20),
            if (!compact) ...[
              const SizedBox(width: 6),
              const Flexible(
                child: Text(
                  'Play',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _iconAction({
    required String tooltip,
    required IconData icon,
    required Color color,
    required VoidCallback? onTap,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(icon, size: 20, color: onTap == null ? Colors.grey : color),
      color: color,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 36, height: 36),
    );
  }
}
