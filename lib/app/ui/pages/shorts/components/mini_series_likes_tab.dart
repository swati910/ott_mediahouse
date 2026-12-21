import 'package:flutter/material.dart';

import '../../../../../data/models/response/mini_series_analytics_models.dart';
import '../../../../../data/models/response/short_detail_response.dart';
import '../../../../core/analytics/mini_series_detail_analytics_service.dart';
import 'mini_series_analytics_widgets.dart';

/// Likes tab connected to `GET .../liked-users`.
/// Displays total series likes, episode-wise likes breakdown, episode filter
/// dropdown, and users who liked the series or selected episode.
class MiniSeriesLikesTab extends StatefulWidget {
  const MiniSeriesLikesTab({
    super.key,
    required this.miniSeriesId,
    required this.totalSeriesLikes,
    required this.parts,
    required this.service,
  });

  final int miniSeriesId;
  final int? totalSeriesLikes;
  final List<ShortPartModel> parts;
  final MiniSeriesDetailAnalyticsService service;

  @override
  State<MiniSeriesLikesTab> createState() => _MiniSeriesLikesTabState();
}

class _MiniSeriesLikesTabState extends State<MiniSeriesLikesTab>
    with AutomaticKeepAliveClientMixin {
  final _searchCtrl = TextEditingController();
  MiniSeriesDateFilter _dateFilter = const MiniSeriesDateFilter();
  int? _selectedEpisodeId;

  AnalyticsPage<MiniSeriesLikedUser>? _page;
  bool _loading = true;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load(0);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load(int page) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.service.fetchLikedUsers(
        widget.miniSeriesId,
        episodeId: _selectedEpisodeId,
        keyword: _searchCtrl.text.trim(),
        filter: _dateFilter,
        page: page,
      );
      if (!mounted) return;
      setState(() {
        _page = res;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final items = _page?.items ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Total & Episode-wise Likes Breakdown
        LayoutBuilder(builder: (context, constraints) {
          final wide = constraints.maxWidth >= 780;
          final totalCard = MsSummaryCard(
            label: 'Total Mini Series Likes',
            value: formatMiniSeriesInt(widget.totalSeriesLikes),
            icon: Icons.favorite_border_rounded,
            highlighted: true,
          );
          final epBreakdownCard = Container(
            padding: const EdgeInsets.all(16),
            decoration: msCardDecoration(theme),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Episode-wise Likes',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: msTextPrimary(theme),
                  ),
                ),
                const SizedBox(height: 10),
                if (widget.parts.isEmpty)
                  Text(
                    'No episodes added yet.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: msTextSecondary(theme),
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in widget.parts)
                        ActionChip(
                          avatar: const Icon(
                            Icons.favorite_rounded,
                            size: 14,
                            color: kMiniSeriesPrimaryRed,
                          ),
                          label: Text(
                            'EP ${p.partNumber ?? '-'}: ${formatMiniSeriesInt(p.likes)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: msTextPrimary(theme),
                            ),
                          ),
                          backgroundColor: _selectedEpisodeId != null &&
                                  _selectedEpisodeId ==
                                      int.tryParse(p.partId ?? '')
                              ? msEarningsCardBg(theme)
                              : msTableHeaderBg(theme),
                          side: BorderSide(
                            color: _selectedEpisodeId != null &&
                                    _selectedEpisodeId ==
                                        int.tryParse(p.partId ?? '')
                                ? kMiniSeriesPrimaryRed
                                : msBorderColor(theme),
                          ),
                          onPressed: int.tryParse(p.partId ?? '') == null
                              ? null
                              : () {
                                  final epId = int.parse(p.partId!);
                                  setState(() {
                                    _selectedEpisodeId =
                                        _selectedEpisodeId == epId
                                            ? null
                                            : epId;
                                  });
                                  _load(0);
                                },
                        ),
                    ],
                  ),
              ],
            ),
          );

          if (wide) {
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: 240, child: totalCard),
                  const SizedBox(width: 14),
                  Expanded(child: epBreakdownCard),
                ],
              ),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              totalCard,
              const SizedBox(height: 14),
              epBreakdownCard,
            ],
          );
        }),
        const SizedBox(height: 18),
        // Liked Users List
        Container(
          decoration: msCardDecoration(theme),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _selectedEpisodeId == null
                          ? 'Users Who Liked This Mini Series'
                          : 'Users Who Liked Selected Episode',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: msTextPrimary(theme),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: msCardBg(theme),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: msBorderColor(theme)),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<int?>(
                              value: _selectedEpisodeId,
                              isDense: true,
                              dropdownColor: msCardBg(theme),
                              items: [
                                const DropdownMenuItem<int?>(
                                  value: null,
                                  child: Text('All Episodes (Deduplicated)'),
                                ),
                                for (final p in widget.parts)
                                  if (int.tryParse(p.partId ?? '') != null)
                                    DropdownMenuItem<int?>(
                                      value: int.parse(p.partId!),
                                      child: Text(
                                          'Episode ${p.partNumber ?? p.partId}'),
                                    ),
                              ],
                              onChanged: (v) {
                                setState(() => _selectedEpisodeId = v);
                                _load(0);
                              },
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 240,
                          child: MsSearchField(
                            controller: _searchCtrl,
                            hint: 'Search user display name',
                            onSubmitted: (_) => _load(0),
                          ),
                        ),
                        MsDateFilterDropdown(
                          value: _dateFilter,
                          onChanged: (f) {
                            setState(() => _dateFilter = f);
                            _load(0);
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_loading)
                const MsTableSkeleton(rows: 5)
              else if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: MsErrorBanner(
                      message: _error!, onRetry: () => _load(0)),
                )
              else if (items.isEmpty)
                const MsEmptyState(
                  icon: Icons.favorite_border_rounded,
                  title: 'No likes found',
                  subtitle:
                      'Users who like this Mini Series or episode will appear here.',
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: items.length,
                  separatorBuilder: (_, __) =>
                      Divider(height: 1, color: msBorderColor(theme)),
                  itemBuilder: (_, i) {
                    final u = items[i];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 6),
                      leading: CircleAvatar(
                        radius: 20,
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
                                  width: 40,
                                  height: 40,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Text(
                                    u.effectiveName.characters.first
                                        .toUpperCase(),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: kMiniSeriesPrimaryRed,
                                    ),
                                  ),
                                ),
                              ),
                      ),
                      title: Text(
                        u.effectiveName,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: msTextPrimary(theme),
                        ),
                      ),
                      subtitle: u.episodeNumber != null
                          ? Text(
                              'Episode ${u.episodeNumber}${u.episodeTitle != null ? ' • ${u.episodeTitle}' : ''}',
                              style: TextStyle(
                                  fontSize: 12, color: msTextSecondary(theme)),
                            )
                          : null,
                      trailing: Text(
                        formatMiniSeriesDateTime(u.likedAt),
                        style: TextStyle(
                            fontSize: 12, color: msTextSecondary(theme)),
                      ),
                    );
                  },
                ),
              if (_page != null && !_loading && _error == null) ...[
                Divider(height: 1, color: msBorderColor(theme)),
                MsPaginationBar(
                  page: _page!.page,
                  totalPages: _page!.effectiveTotalPages,
                  totalElements: _page!.effectiveTotalElements,
                  canNext: _page!.canGoNext,
                  onPageChanged: _load,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
