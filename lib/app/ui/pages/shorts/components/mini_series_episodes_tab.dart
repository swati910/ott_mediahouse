import 'package:flutter/material.dart';

import '../../../../../data/models/response/mini_series_analytics_models.dart';
import '../../../../../data/models/response/short_detail_response.dart';
import '../../../../core/analytics/mini_series_detail_analytics_service.dart';
import '../../../../core/constant/image_constant.dart';
import '../../../widget/content_details_kit.dart';
import 'mini_series_analytics_widgets.dart';
import 'mini_series_detail_widgets.dart';

/// Episodes tab: full list of episodes enhanced with analytics metrics,
/// existing management actions (Play, Edit, Delete, Add Parts), and a
/// View Analytics dialog showing episode buyers, purchases, and likes.
class MiniSeriesEpisodesTab extends StatelessWidget {
  const MiniSeriesEpisodesTab({
    super.key,
    required this.miniSeriesId,
    required this.service,
    required this.parts,
    required this.totalParts,
    required this.analytics,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.addButton,
    required this.onPlay,
    required this.onEdit,
    required this.onDelete,
    required this.dateFilter,
  });

  final int miniSeriesId;
  final MiniSeriesDetailAnalyticsService service;
  final List<ShortPartModel> parts;
  final int totalParts;
  final List<MiniSeriesEpisodeAnalyticsItem> analytics;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  final Widget addButton;
  final void Function(ShortPartModel part) onPlay;
  final void Function(ShortPartModel part) onEdit;
  final void Function(ShortPartModel part) onDelete;
  final MiniSeriesDateFilter dateFilter;

  MiniSeriesEpisodeAnalyticsItem? _matchAnalytics(ShortPartModel part) {
    final pid = int.tryParse(part.partId ?? '');
    for (final a in analytics) {
      if (pid != null && a.episodeId == pid) return a;
      if (part.partNumber != null && a.partNumber == part.partNumber) return a;
    }
    return null;
  }

  void _openEpisodeAnalytics(
    BuildContext context,
    ShortPartModel part,
    MiniSeriesEpisodeAnalyticsItem? stats,
  ) {
    final epId = stats?.episodeId ?? int.tryParse(part.partId ?? '');
    if (epId == null) return;
    showDialog<void>(
      context: context,
      builder: (_) => _EpisodeAnalyticsDialog(
        miniSeriesId: miniSeriesId,
        episodeId: epId,
        part: part,
        initialStats: stats,
        service: service,
        dateFilter: dateFilter,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final added = parts.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: msCardDecoration(theme),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Episodes',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: msTextPrimary(theme),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        totalParts > 0
                            ? '$added of $totalParts added'
                            : '$added episodes added',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: msTextSecondary(theme),
                        ),
                      ),
                    ],
                  ),
                  addButton,
                ],
              ),
              if (totalParts > 0) ...[
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: (added / totalParts).clamp(0.0, 1.0),
                    minHeight: 5,
                    backgroundColor: msBorderColor(theme),
                    valueColor:
                        const AlwaysStoppedAnimation(kMiniSeriesPrimaryRed),
                  ),
                ),
              ],
              if (error != null) ...[
                const SizedBox(height: 14),
                MsErrorBanner(
                  message: error!,
                  onRetry: onRetry,
                  compact: true,
                ),
              ],
              const SizedBox(height: 16),
              if (parts.isEmpty)
                Container(
                  key: const Key('miniSeriesEpisodesEmpty'),
                  child: MsEmptyState(
                    icon: Icons.movie_filter_outlined,
                    title: 'No episodes added yet',
                    subtitle: totalParts > 0
                        ? 'Use Add Parts to upload the $totalParts episodes of this series.'
                        : 'Use Add Parts to upload the episodes of this series.',
                  ),
                )
              else
                Column(
                  children: [
                    for (var i = 0; i < parts.length; i++) ...[
                      _EpisodeAnalyticsRow(
                        key: Key(
                            'miniSeriesEpisode-${parts[i].partId ?? parts[i].partNumber}'),
                        part: parts[i],
                        stats: _matchAnalytics(parts[i]),
                        statsLoading: loading,
                        onPlay: () => onPlay(parts[i]),
                        onEdit: () => onEdit(parts[i]),
                        onDelete: parts[i].partId == null
                            ? null
                            : () => onDelete(parts[i]),
                        onViewAnalytics: () => _openEpisodeAnalytics(
                            context, parts[i], _matchAnalytics(parts[i])),
                      ),
                      if (i < parts.length - 1) const SizedBox(height: 12),
                    ],
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EpisodeAnalyticsRow extends StatelessWidget {
  const _EpisodeAnalyticsRow({
    super.key,
    required this.part,
    required this.stats,
    required this.statsLoading,
    required this.onPlay,
    required this.onEdit,
    required this.onDelete,
    required this.onViewAnalytics,
  });

  final ShortPartModel part;
  final MiniSeriesEpisodeAnalyticsItem? stats;
  final bool statsLoading;
  final VoidCallback onPlay;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;
  final VoidCallback onViewAnalytics;

  bool get _hasVideo => (part.videoUrl ?? '').trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final number = part.partNumber ?? stats?.partNumber;
    final epLabel = number == null ? 'EP' : 'EP $number';
    final title = detailsText(part.title) ??
        detailsText(stats?.title) ??
        (number == null ? 'Untitled Episode' : 'Episode $number');
    final duration = miniSeriesDuration(part.durationSec ?? stats?.durationSec);
    final isFree = part.freePreviewFlag || (stats?.isFreePreview ?? false);
    final coins = miniSeriesCoins(part.coins ?? stats?.price);
    final canViewAnalytics =
        stats?.episodeId != null || int.tryParse(part.partId ?? '') != null;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: msCardBg(theme),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: msBorderColor(theme)),
      ),
      child: LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= 780;
        final headerBlock = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MsEpisodeThumb(
              url: detailsText(part.thumbnail) ?? stats?.thumbnail,
              label: epLabel,
              width: 84,
              height: 58,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        number == null ? title : 'Episode $number: $title',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: msTextPrimary(theme),
                        ),
                      ),
                      MsStatusBadge(
                        label: isFree ? 'FREE' : 'PAID',
                        color: isFree
                            ? (msIsDark(theme)
                                ? const Color(0xFF34D399)
                                : const Color(0xFF059669))
                            : (msIsDark(theme)
                                ? const Color(0xFFFBBF24)
                                : const Color(0xFFB45309)),
                      ),
                      if (!_hasVideo)
                        const MsStatusBadge(
                          label: 'No video',
                          color: Color(0xFFDC2626),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 14,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (!isFree && coins != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(ImageConstant.coin,
                                width: 14, height: 14),
                            const SizedBox(width: 4),
                            Text(
                              '$coins ${part.coins == 1 ? 'coin' : 'coins'}',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: msTextSecondary(theme),
                              ),
                            ),
                          ],
                        ),
                      if (duration != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.schedule_rounded,
                                size: 14, color: msTextSecondary(theme)),
                            const SizedBox(width: 4),
                            Text(
                              duration,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: msTextSecondary(theme),
                              ),
                            ),
                          ],
                        ),
                      if (stats?.fullSeriesAccessGrants != null)
                        Text(
                          'Full-series grants: ${formatMiniSeriesInt(stats!.fullSeriesAccessGrants)}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: msTextSecondary(theme),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );

        final metricsBlock = Wrap(
          spacing: 18,
          runSpacing: 10,
          children: [
            _MiniMetric('Views',
                formatMiniSeriesInt(stats?.views ?? part.views), theme),
            _MiniMetric('Likes',
                formatMiniSeriesInt(stats?.likes ?? part.likes), theme),
            _MiniMetric(
              'Purchases',
              statsLoading
                  ? '...'
                  : formatMiniSeriesInt(stats?.directPurchasesCount),
              theme,
            ),
            _MiniMetric(
              'Unique Buyers',
              statsLoading
                  ? '...'
                  : formatMiniSeriesInt(stats?.uniqueBuyers),
              theme,
            ),
            _MiniMetric(
              'Your Earnings',
              statsLoading
                  ? '...'
                  : formatMiniSeriesInr(stats?.productionHouseEarnings),
              theme,
              bold: true,
            ),
          ],
        );

        final actionsBlock = Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (canViewAnalytics)
              OutlinedButton.icon(
                onPressed: onViewAnalytics,
                icon: const Icon(Icons.analytics_outlined, size: 15),
                label: const Text('View Analytics'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: msAccentText(theme),
                  side: BorderSide(
                    color: kMiniSeriesPrimaryRed.withValues(alpha: 0.4),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  minimumSize: const Size(0, 34),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                  textStyle: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            TextButton.icon(
              onPressed: _hasVideo ? onPlay : null,
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: const Text('Preview'),
              style: TextButton.styleFrom(
                foregroundColor: msTextPrimary(theme),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                minimumSize: const Size(0, 34),
              ),
            ),
            IconButton(
              tooltip: 'Edit episode',
              onPressed: onEdit,
              icon: Icon(Icons.edit_outlined,
                  size: 18, color: msTextSecondary(theme)),
            ),
            IconButton(
              tooltip: 'Delete episode',
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline_rounded,
                  size: 18, color: Color(0xFFDC2626)),
            ),
          ],
        );

        if (wide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: headerBlock),
                  const SizedBox(width: 12),
                  actionsBlock,
                ],
              ),
              const SizedBox(height: 12),
              Divider(height: 1, color: msBorderColor(theme)),
              const SizedBox(height: 10),
              metricsBlock,
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            headerBlock,
            const SizedBox(height: 12),
            metricsBlock,
            const SizedBox(height: 10),
            Divider(height: 1, color: msBorderColor(theme)),
            const SizedBox(height: 8),
            actionsBlock,
          ],
        );
      }),
    );
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric(this.label, this.value, this.theme, {this.bold = false});
  final String label;
  final String value;
  final ThemeData theme;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11, color: msTextSecondary(theme)),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            color: bold ? msAccentText(theme) : msTextPrimary(theme),
          ),
        ),
      ],
    );
  }
}

// ===========================================================================
// Episode Analytics Dialog (Buyers, Purchases, Likes)
// ===========================================================================

class _EpisodeAnalyticsDialog extends StatefulWidget {
  const _EpisodeAnalyticsDialog({
    required this.miniSeriesId,
    required this.episodeId,
    required this.part,
    required this.initialStats,
    required this.service,
    required this.dateFilter,
  });

  final int miniSeriesId;
  final int episodeId;
  final ShortPartModel part;
  final MiniSeriesEpisodeAnalyticsItem? initialStats;
  final MiniSeriesDetailAnalyticsService service;
  final MiniSeriesDateFilter dateFilter;

  @override
  State<_EpisodeAnalyticsDialog> createState() =>
      _EpisodeAnalyticsDialogState();
}

class _EpisodeAnalyticsDialogState extends State<_EpisodeAnalyticsDialog>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController =
      TabController(length: 3, vsync: this);

  AnalyticsPage<MiniSeriesBuyerSummary>? _buyers;
  bool _buyersLoading = true;
  String? _buyersError;

  AnalyticsPage<MiniSeriesPurchaseRecord>? _purchases;
  bool _purchasesLoading = true;
  String? _purchasesError;

  AnalyticsPage<MiniSeriesLikedUser>? _likes;
  bool _likesLoading = true;
  String? _likesError;

  @override
  void initState() {
    super.initState();
    _loadBuyers();
    _loadPurchases();
    _loadLikes();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadBuyers([int page = 0]) async {
    setState(() {
      _buyersLoading = true;
      _buyersError = null;
    });
    try {
      final res = await widget.service.fetchEpisodeBuyers(
        widget.miniSeriesId,
        widget.episodeId,
        filter: widget.dateFilter,
        page: page,
      );
      if (!mounted) return;
      setState(() {
        _buyers = res;
        _buyersLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _buyersError = e.toString();
        _buyersLoading = false;
      });
    }
  }

  Future<void> _loadPurchases([int page = 0]) async {
    setState(() {
      _purchasesLoading = true;
      _purchasesError = null;
    });
    try {
      final res = await widget.service.fetchEpisodePurchases(
        widget.miniSeriesId,
        widget.episodeId,
        filter: widget.dateFilter,
        page: page,
      );
      if (!mounted) return;
      setState(() {
        _purchases = res;
        _purchasesLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _purchasesError = e.toString();
        _purchasesLoading = false;
      });
    }
  }

  Future<void> _loadLikes([int page = 0]) async {
    setState(() {
      _likesLoading = true;
      _likesError = null;
    });
    try {
      final res = await widget.service.fetchLikedUsers(
        widget.miniSeriesId,
        episodeId: widget.episodeId,
        filter: widget.dateFilter,
        page: page,
      );
      if (!mounted) return;
      setState(() {
        _likes = res;
        _likesLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _likesError = e.toString();
        _likesLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stats = widget.initialStats;
    final title = detailsText(widget.part.title) ??
        'Episode ${widget.part.partNumber ?? widget.episodeId}';
    return Dialog(
      backgroundColor: msCardBg(theme),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780, maxHeight: 680),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Episode ${widget.part.partNumber ?? '-'} Analytics',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: msTextPrimary(theme),
                          ),
                        ),
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: msTextSecondary(theme),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close_rounded,
                        color: msTextSecondary(theme)),
                  ),
                ],
              ),
            ),
            if (stats != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    _PillStat('Your Earnings',
                        formatMiniSeriesInr(stats.productionHouseEarnings),
                        theme),
                    _PillStat('Direct Purchases',
                        formatMiniSeriesInt(stats.directPurchasesCount), theme),
                    _PillStat('Unique Buyers',
                        formatMiniSeriesInt(stats.uniqueBuyers), theme),
                    _PillStat('Views', formatMiniSeriesInt(stats.views), theme),
                    _PillStat('Likes', formatMiniSeriesInt(stats.likes), theme),
                  ],
                ),
              ),
            Container(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: msBorderColor(theme)),
                  bottom: BorderSide(color: msBorderColor(theme)),
                ),
              ),
              child: TabBar(
                controller: _tabController,
                labelColor: msAccentText(theme),
                unselectedLabelColor: msTextSecondary(theme),
                indicatorColor: kMiniSeriesPrimaryRed,
                tabs: const [
                  Tab(text: 'Buyers'),
                  Tab(text: 'Purchases'),
                  Tab(text: 'Liked Users'),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildBuyersList(theme),
                  _buildPurchasesList(theme),
                  _buildLikesList(theme),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBuyersList(ThemeData theme) {
    if (_buyersLoading) return const MsTableSkeleton(rows: 4);
    if (_buyersError != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: MsErrorBanner(message: _buyersError!, onRetry: _loadBuyers),
      );
    }
    final items = _buyers?.items ?? const [];
    if (items.isEmpty) {
      return const MsEmptyState(
        icon: Icons.people_outline,
        title: 'No individual buyers for this episode',
        subtitle:
            'Full-series entitlements are intentionally excluded from individual episode buyers.',
      );
    }
    return Column(
      children: [
        Expanded(
          child: ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) =>
                Divider(height: 1, color: msBorderColor(theme)),
            itemBuilder: (_, i) {
              final b = items[i];
              return ListTile(
                title: Text(b.effectiveName,
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: msTextPrimary(theme))),
                subtitle: Text(
                  'Purchases: ${formatMiniSeriesInt(b.transactionCount ?? b.purchasedEpisodeCount)} • Latest: ${formatMiniSeriesDateTime(b.latestPurchaseAt)}',
                  style: TextStyle(
                      fontSize: 12, color: msTextSecondary(theme)),
                ),
                trailing: Text(
                  formatMiniSeriesInr(b.totalAmountPaid),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: msTextPrimary(theme),
                  ),
                ),
              );
            },
          ),
        ),
        if (_buyers != null)
          MsPaginationBar(
            page: _buyers!.page,
            totalPages: _buyers!.effectiveTotalPages,
            totalElements: _buyers!.effectiveTotalElements,
            canNext: _buyers!.canGoNext,
            onPageChanged: _loadBuyers,
          ),
      ],
    );
  }

  Widget _buildPurchasesList(ThemeData theme) {
    if (_purchasesLoading) return const MsTableSkeleton(rows: 4);
    if (_purchasesError != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: MsErrorBanner(
            message: _purchasesError!, onRetry: _loadPurchases),
      );
    }
    final items = _purchases?.items ?? const [];
    if (items.isEmpty) {
      return const MsEmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'No individual purchases for this episode',
        subtitle:
            'Full-series access is not listed as individual paid episode transactions.',
      );
    }
    return Column(
      children: [
        Expanded(
          child: ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) =>
                Divider(height: 1, color: msBorderColor(theme)),
            itemBuilder: (_, i) {
              final p = items[i];
              return ListTile(
                title: Text(
                  '${p.buyerName ?? 'Buyer'} • ${p.transactionId ?? '—'}',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: msTextPrimary(theme)),
                ),
                subtitle: Text(
                  formatMiniSeriesDateTime(p.purchasedAt),
                  style: TextStyle(
                      fontSize: 12, color: msTextSecondary(theme)),
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatMiniSeriesInr(p.finalAmount ?? p.purchaseAmount),
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: msTextPrimary(theme)),
                    ),
                    if (p.paymentStatus != null)
                      Text(
                        p.paymentStatus!,
                        style: TextStyle(
                            fontSize: 11, color: msTextSecondary(theme)),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        if (_purchases != null)
          MsPaginationBar(
            page: _purchases!.page,
            totalPages: _purchases!.effectiveTotalPages,
            totalElements: _purchases!.effectiveTotalElements,
            canNext: _purchases!.canGoNext,
            onPageChanged: _loadPurchases,
          ),
      ],
    );
  }

  Widget _buildLikesList(ThemeData theme) {
    if (_likesLoading) return const MsTableSkeleton(rows: 4);
    if (_likesError != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: MsErrorBanner(message: _likesError!, onRetry: _loadLikes),
      );
    }
    final items = _likes?.items ?? const [];
    if (items.isEmpty) {
      return const MsEmptyState(
        icon: Icons.favorite_border_rounded,
        title: 'No likes recorded yet',
        subtitle: 'Users who like this episode will appear here.',
      );
    }
    return Column(
      children: [
        Expanded(
          child: ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) =>
                Divider(height: 1, color: msBorderColor(theme)),
            itemBuilder: (_, i) {
              final u = items[i];
              return ListTile(
                leading: CircleAvatar(
                  radius: 18,
                  backgroundColor:
                      kMiniSeriesPrimaryRed.withValues(alpha: 0.14),
                  child: u.profileImage == null
                      ? Text(
                          u.effectiveName.characters.first.toUpperCase(),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: kMiniSeriesPrimaryRed,
                          ),
                        )
                      : ClipOval(
                          child: Image.network(
                            u.profileImage!,
                            width: 36,
                            height: 36,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Text(
                              u.effectiveName.characters.first.toUpperCase(),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: kMiniSeriesPrimaryRed,
                              ),
                            ),
                          ),
                        ),
                ),
                title: Text(u.effectiveName,
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: msTextPrimary(theme))),
                subtitle: Text(
                  formatMiniSeriesDateTime(u.likedAt),
                  style: TextStyle(
                      fontSize: 12, color: msTextSecondary(theme)),
                ),
              );
            },
          ),
        ),
        if (_likes != null)
          MsPaginationBar(
            page: _likes!.page,
            totalPages: _likes!.effectiveTotalPages,
            totalElements: _likes!.effectiveTotalElements,
            canNext: _likes!.canGoNext,
            onPageChanged: _loadLikes,
          ),
      ],
    );
  }
}

class _PillStat extends StatelessWidget {
  const _PillStat(this.label, this.value, this.theme);
  final String label;
  final String value;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: msTableHeaderBg(theme),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: msBorderColor(theme)),
      ),
      child: RichText(
        text: TextSpan(
          children: [
            TextSpan(
              text: '$label: ',
              style: TextStyle(fontSize: 11.5, color: msTextSecondary(theme)),
            ),
            TextSpan(
              text: value,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: msTextPrimary(theme),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
