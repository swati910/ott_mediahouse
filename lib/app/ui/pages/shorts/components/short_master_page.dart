import 'package:flutter/material.dart';
import 'package:media_house/app/core/constant/image_constant.dart';
import 'package:media_house/app/ui/pages/secure_content_page.dart';
import 'package:media_house/data/models/response/mini_series_analytics_models.dart';
import 'package:media_house/data/models/response/signed_playback.dart';
import 'package:provider/provider.dart';

import '../../../../../data/models/response/short_detail_response.dart';
import '../../../../core/analytics/mini_series_detail_analytics_service.dart';
import '../../../../core/navigation/app_navigator.dart';
import '../../../../core/utils/sharepreferences.dart';
import '../../../../provider/shorts_provider.dart';
import '../../../widget/content_details_kit.dart';
import 'create_short_parts_page.dart';
import 'edit_short_master_page.dart';
import 'edit_short_part.dart';
import 'mini_series_analytics_widgets.dart';
import 'mini_series_buyers_tab.dart';
import 'mini_series_detail_widgets.dart';
import 'mini_series_episodes_tab.dart';
import 'mini_series_gifts_tab.dart';
import 'mini_series_likes_tab.dart';
import 'mini_series_overview_tab.dart';
import 'mini_series_purchases_tab.dart';
import 'mini_series_settlements_tab.dart';

class ShortMasterPage extends StatefulWidget {
  final int shortId;

  /// Optional override for testing; defaults to the production service.
  final MiniSeriesDetailAnalyticsService? analyticsService;

  const ShortMasterPage({
    super.key,
    required this.shortId,
    this.analyticsService,
  });

  @override
  State<ShortMasterPage> createState() => _ShortMasterPageState();
}

class _ShortMasterPageState extends State<ShortMasterPage> {
  static const int _tabOverview = 0;
  static const int _tabEpisodes = 1;
  static const int _tabBuyers = 2;
  static const int _tabPurchases = 3;
  static const int _tabGifts = 4;
  static const int _tabLikes = 5;
  static const int _tabSettlements = 6;

  static const _tabs = <String>[
    'Overview',
    'Episodes',
    'Buyers',
    'Purchases',
    'Gifts',
    'Likes',
    'Settlements',
  ];

  late final MiniSeriesDetailAnalyticsService _analytics =
      widget.analyticsService ?? MiniSeriesDetailAnalyticsService();

  int _selectedTab = _tabOverview;
  final Set<int> _mountedTabs = {_tabOverview};
  final ScrollController _pageScrollCtrl = ScrollController();

  String? _sessionError;
  bool _fetchDone = false;

  // Overview + shared analytics state
  MiniSeriesDateFilter _dateFilter = const MiniSeriesDateFilter();
  MiniSeriesChartGroupBy _chartGroupBy = MiniSeriesChartGroupBy.day;

  MiniSeriesRevenueSummary? _summary;
  bool _summaryLoading = true;
  String? _summaryError;

  MiniSeriesRevenueChartData? _chartData;
  bool _chartLoading = true;
  String? _chartError;

  List<MiniSeriesEpisodeAnalyticsItem> _episodeAnalytics = const [];
  bool _episodesLoading = true;
  String? _episodesError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fetchDetail(widget.shortId);
      _loadOverviewAnalytics();
    });
  }

  @override
  void dispose() {
    _pageScrollCtrl.dispose();
    super.dispose();
  }

  void _selectTab(int index) {
    if (index == _selectedTab && _mountedTabs.contains(index)) return;
    setState(() {
      _selectedTab = index;
      _mountedTabs.add(index);
    });
  }

  Future<void> _fetchDetail(int shortId) async {
    final user = await LocalSharePreferences().getUser();
    final userId = user?.id;
    if (!mounted) return;
    if (userId == null || userId <= 0) {
      setState(() => _sessionError =
          'Your session could not be read. Please sign in again.');
      return;
    }
    await context.read<ShortProvider>().fetchShortDetail(
          shortId: shortId,
          userId: userId,
        );
    if (mounted) setState(() => _fetchDone = true);
  }

  void _loadOverviewAnalytics() {
    _loadSummary();
    _loadChart();
    _loadEpisodeAnalytics();
  }

  Future<void> _loadSummary() async {
    setState(() {
      _summaryLoading = true;
      _summaryError = null;
    });
    try {
      final res = await _analytics.fetchRevenueSummary(
        widget.shortId,
        filter: _dateFilter,
      );
      if (!mounted) return;
      setState(() {
        _summary = res;
        _summaryLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _summaryError = e.toString();
        _summaryLoading = false;
      });
    }
  }

  Future<void> _loadChart() async {
    setState(() {
      _chartLoading = true;
      _chartError = null;
    });
    try {
      final res = await _analytics.fetchRevenueChart(
        widget.shortId,
        filter: _dateFilter,
        groupBy: _chartGroupBy,
      );
      if (!mounted) return;
      setState(() {
        _chartData = res;
        _chartLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chartError = e.toString();
        _chartLoading = false;
      });
    }
  }

  Future<void> _loadEpisodeAnalytics() async {
    setState(() {
      _episodesLoading = true;
      _episodesError = null;
    });
    try {
      final res = await _analytics.fetchEpisodeAnalytics(
        widget.shortId,
        filter: _dateFilter,
        page: 0,
        size: 100,
      );
      if (!mounted) return;
      setState(() {
        _episodeAnalytics = res.items;
        _episodesLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _episodesError = e.toString();
        _episodesLoading = false;
      });
    }
  }

  Widget _statusScaffold(ThemeData theme, Widget body) => Scaffold(
        backgroundColor: msPageBg(theme),
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.maybePop(context),
                      icon: Icon(Icons.arrow_back_rounded,
                          color: msTextPrimary(theme)),
                      tooltip: 'Back',
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Mini Series',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: msTextPrimary(theme),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(child: Center(child: body)),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ShortProvider>();
    final theme = Theme.of(context);

    if (provider.isDetailLoading) {
      return _statusScaffold(
        theme,
        CircularProgressIndicator(color: theme.primaryColor),
      );
    }

    Widget message(String text) => Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            key: const Key('miniSeriesDetailMessage'),
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(text,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: msTextPrimary(theme))),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: () {
                  _fetchDetail(widget.shortId);
                  _loadOverviewAnalytics();
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
                style: TextButton.styleFrom(
                  foregroundColor: msAccentText(theme),
                ),
              ),
            ],
          ),
        );

    if (_sessionError != null || provider.detailError != null) {
      return _statusScaffold(
          theme, message(_sessionError ?? provider.detailError!));
    }

    final loaded = provider.shortDetail;
    if (loaded?.data == null || loaded!.data!.id != widget.shortId) {
      if (_fetchDone) {
        return _statusScaffold(
          theme,
          message(
              'The mini series details could not be found. Please try again.'),
        );
      }
      return _statusScaffold(
        theme,
        CircularProgressIndicator(color: theme.primaryColor),
      );
    }

    final data = loaded.data!;
    final sortedParts = [...?data.parts]..sort(
        (a, b) => (a.partNumber ?? 1 << 30).compareTo(b.partNumber ?? 1 << 30));
    final title = detailsText(data.title) ?? 'Untitled Mini Series';
    final width = MediaQuery.sizeOf(context).width;
    final pagePad = width < 600 ? 12.0 : 24.0;

    return Scaffold(
      backgroundColor: msPageBg(theme),
      body: SafeArea(
        child: SingleChildScrollView(
          controller: _pageScrollCtrl,
          padding: EdgeInsets.fromLTRB(pagePad, 12, pagePad, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1360),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildBreadcrumb(theme, title),
                  const SizedBox(height: 12),
                  _buildHeaderCard(theme, data, title, sortedParts),
                  const SizedBox(height: 16),
                  _buildTabBar(theme),
                  const SizedBox(height: 20),
                  _buildActiveTabContent(theme, data, sortedParts),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // BREADCRUMB
  // ==========================================================================

  Widget _buildBreadcrumb(ThemeData theme, String title) {
    return Row(
      children: [
        IconButton(
          onPressed: () => Navigator.maybePop(context),
          icon: Icon(Icons.arrow_back_rounded,
              size: 20, color: msTextPrimary(theme)),
          tooltip: 'Back',
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          padding: EdgeInsets.zero,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Text(
                  'Content',
                  style: TextStyle(
                    fontSize: 13,
                    color: msTextSecondary(theme),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(Icons.chevron_right_rounded,
                      size: 16, color: msTextSecondary(theme)),
                ),
                Text(
                  'Mini Series',
                  style: TextStyle(
                    fontSize: 13,
                    color: msTextSecondary(theme),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(Icons.chevron_right_rounded,
                      size: 16, color: msTextSecondary(theme)),
                ),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    color: msTextPrimary(theme),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ==========================================================================
  // COMPACT HORIZONTAL HEADER CARD
  // ==========================================================================

  Widget _buildHeaderCard(
    ThemeData theme,
    ShortDetailModel data,
    String title,
    List<ShortPartModel> sortedParts,
  ) {
    final category = detailsText(data.category);
    final languages = detailsList(
      (data.languageList ?? const []).map((l) => l.language),
    );
    final totalParts = data.totalParts ?? sortedParts.length;
    final rental = detailsText(data.rentlDuration);
    final coinsPerPart = miniSeriesCoins(data.coinsPerPart);
    final fullSeriesPrice = _summary?.fullSeriesPrice;
    final status = miniSeriesStatusLabel(data.approvalStatus);

    return Container(
      key: const Key('miniSeriesHero'),
      padding: const EdgeInsets.all(16),
      decoration: msCardDecoration(theme, radius: 16),
      child: LayoutBuilder(builder: (context, constraints) {
        final compact = constraints.maxWidth < 680;
        final posterW = compact ? 76.0 : 96.0;

        final poster = SizedBox(
          width: posterW,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: MiniSeriesPoster(url: data.poster, title: title),
          ),
        );

        final metaChips = <Widget>[
          if (category != null) _metaText(theme, category),
          if (languages.isNotEmpty) _metaText(theme, languages.join(', ')),
          if (totalParts > 0)
            _metaText(
              theme,
              '$totalParts ${totalParts == 1 ? 'Episode' : 'Episodes'}',
            ),
          if (rental != null) _metaText(theme, 'Rental: $rental'),
        ];

        final info = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: compact ? 19 : 22,
                    fontWeight: FontWeight.w800,
                    color: msTextPrimary(theme),
                    letterSpacing: -0.3,
                  ),
                ),
                if (status != null)
                  MsStatusBadge(
                    label: status,
                    color: miniSeriesStatusColor(data.approvalStatus),
                  ),
                if (data.trendingFlag)
                  const MsStatusBadge(
                    label: 'Trending',
                    icon: Icons.local_fire_department_rounded,
                    color: kMiniSeriesPrimaryRed,
                  ),
              ],
            ),
            if (metaChips.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (var i = 0; i < metaChips.length; i++) ...[
                    if (i > 0)
                      Text(
                        '•',
                        style: TextStyle(
                          fontSize: 12,
                          color: msTextSecondary(theme),
                        ),
                      ),
                    metaChips[i],
                  ],
                ],
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 18,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _iconStat(
                  theme,
                  icon: Icons.visibility_outlined,
                  label: '${miniSeriesCount(data.viewCount)} views',
                ),
                InkWell(
                  key: const Key('miniSeriesHeaderLikesLink'),
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => _selectTab(_tabLikes),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 2, vertical: 2),
                    child: _iconStat(
                      theme,
                      icon: Icons.favorite_border_rounded,
                      label: '${miniSeriesCount(data.likeCount)} likes',
                      accent: true,
                    ),
                  ),
                ),
                if (coinsPerPart != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset(ImageConstant.coin, width: 15, height: 15),
                      const SizedBox(width: 5),
                      Text(
                        '$coinsPerPart / ep',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: msTextPrimary(theme),
                        ),
                      ),
                    ],
                  ),
                if (fullSeriesPrice != null)
                  _iconStat(
                    theme,
                    icon: Icons.workspace_premium_outlined,
                    label:
                        'Full Series: ${formatMiniSeriesInr(fullSeriesPrice)}',
                  ),
              ],
            ),
          ],
        );

        final actions = Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              key: const Key('miniSeriesEdit'),
              onPressed: () => _editShort(context, data),
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('Edit Series'),
              style: OutlinedButton.styleFrom(
                foregroundColor: kMiniSeriesPrimaryRed,
                side: const BorderSide(color: kMiniSeriesPrimaryRed, width: 1.2),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              key: const Key('miniSeriesDelete'),
              tooltip: 'Delete Series',
              onPressed: () => _confirmDelete(context, data.id!),
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 20,
                color: msTextSecondary(theme),
              ),
            ),
          ],
        );

        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  poster,
                  const SizedBox(width: 14),
                  Expanded(child: info),
                ],
              ),
              const SizedBox(height: 12),
              Divider(height: 1, color: msBorderColor(theme)),
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerLeft, child: actions),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            poster,
            const SizedBox(width: 18),
            Expanded(child: info),
            const SizedBox(width: 16),
            actions,
          ],
        );
      }),
    );
  }

  Widget _metaText(ThemeData theme, String text) => Text(
        text,
        style: TextStyle(
          fontSize: 13,
          color: msTextSecondary(theme),
          fontWeight: FontWeight.w500,
        ),
      );

  Widget _iconStat(
    ThemeData theme, {
    required IconData icon,
    required String label,
    bool accent = false,
  }) =>
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 16,
            color: accent ? kMiniSeriesPrimaryRed : msTextSecondary(theme),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: accent ? msAccentText(theme) : msTextPrimary(theme),
                decoration:
                    accent ? TextDecoration.underline : TextDecoration.none,
                decorationColor:
                    accent ? msAccentText(theme).withValues(alpha: 0.45) : null,
              ),
            ),
          ),
        ],
      );

  // ==========================================================================
  // HORIZONTAL TAB BAR
  // ==========================================================================

  Widget _buildTabBar(ThemeData theme) {
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: msBorderColor(theme)),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < _tabs.length; i++) _tabButton(theme, i),
          ],
        ),
      ),
    );
  }

  Widget _tabButton(ThemeData theme, int index) {
    final selected = _selectedTab == index;
    return InkWell(
      key: Key('miniSeriesTab-${_tabs[index]}'),
      onTap: () => _selectTab(index),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? kMiniSeriesPrimaryRed : Colors.transparent,
              width: 2.5,
            ),
          ),
        ),
        child: Text(
          _tabs[index],
          style: TextStyle(
            fontSize: 14,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? msAccentText(theme) : msTextSecondary(theme),
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // LAZY TAB CONTENT (preserves state without duplicate API calls)
  // ==========================================================================

  Widget _buildActiveTabContent(
    ThemeData theme,
    ShortDetailModel data,
    List<ShortPartModel> sortedParts,
  ) {
    final createdPartCount = data.parts?.length ?? 0;
    final totalParts = data.totalParts ?? 0;
    final allPartsAdded = totalParts > 0 && createdPartCount >= totalParts;

    final addButton = ElevatedButton.icon(
      key: const Key('miniSeriesAddParts'),
      icon: Icon(
        allPartsAdded ? Icons.check_circle_outline : Icons.add,
        size: 18,
      ),
      label: Text(allPartsAdded ? 'All Parts Added' : 'Add Parts'),
      style: ElevatedButton.styleFrom(
        backgroundColor: kMiniSeriesPrimaryRed,
        foregroundColor: Colors.white,
        disabledBackgroundColor: msBorderColor(theme),
        disabledForegroundColor: msTextSecondary(theme),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        elevation: 0,
      ),
      onPressed: allPartsAdded
          ? null
          : () async {
              final result = await showDialog<bool>(
                context: context,
                barrierDismissible: false,
                builder: (_) => Dialog(
                  backgroundColor: Colors.transparent,
                  insetPadding: const EdgeInsets.all(24),
                  child: Center(
                    child: CreateShortPartsDialog(
                      shortId: data.id ?? 0,
                      totalParts: data.totalParts ?? 0,
                      existingPartCount: data.parts?.length ?? 0,
                      existingPartNumbers: [
                        for (final p in sortedParts)
                          if (p.partNumber != null) p.partNumber!,
                      ],
                      masterTitle: data.title ?? '',
                      masterDescription: data.description ?? '',
                      defaultCoins: data.coinsPerPart ?? 0,
                    ),
                  ),
                ),
              );
              if (result == true && mounted) {
                await _fetchDetail(data.id ?? 0);
                _loadEpisodeAnalytics();
              }
            },
    );

    return IndexedStack(
      index: _selectedTab,
      sizing: StackFit.loose,
      children: [
        MiniSeriesOverviewTab(
          detail: data,
          sortedParts: sortedParts,
          dateFilter: _dateFilter,
          onDateFilterChanged: (f) {
            setState(() => _dateFilter = f);
            _loadOverviewAnalytics();
          },
          chartGroupBy: _chartGroupBy,
          onChartGroupByChanged: (g) {
            setState(() => _chartGroupBy = g);
            _loadChart();
          },
          summary: _summary,
          summaryLoading: _summaryLoading,
          summaryError: _summaryError,
          onRetrySummary: _loadSummary,
          chartData: _chartData,
          chartLoading: _chartLoading,
          chartError: _chartError,
          onRetryChart: _loadChart,
          episodeAnalytics: _episodeAnalytics,
          episodesLoading: _episodesLoading,
          episodesError: _episodesError,
          onRetryEpisodes: _loadEpisodeAnalytics,
          onViewAllEpisodes: () => _selectTab(_tabEpisodes),
        ),
        _mountedTabs.contains(_tabEpisodes)
            ? MiniSeriesEpisodesTab(
                miniSeriesId: widget.shortId,
                service: _analytics,
                parts: sortedParts,
                totalParts: totalParts,
                analytics: _episodeAnalytics,
                loading: _episodesLoading,
                error: _episodesError,
                onRetry: _loadEpisodeAnalytics,
                addButton: addButton,
                onPlay: (part) => _playVideo(context, part.videoUrl ?? ''),
                onEdit: (part) => _editPart(context, part),
                onDelete: (part) => _confirmDeletePart(context, part.partId!),
                dateFilter: _dateFilter,
              )
            : const SizedBox.shrink(),
        _mountedTabs.contains(_tabBuyers)
            ? MiniSeriesBuyersTab(
                miniSeriesId: widget.shortId,
                service: _analytics,
                parts: sortedParts,
              )
            : const SizedBox.shrink(),
        _mountedTabs.contains(_tabPurchases)
            ? MiniSeriesPurchasesTab(
                miniSeriesId: widget.shortId,
                service: _analytics,
                parts: sortedParts,
              )
            : const SizedBox.shrink(),
        _mountedTabs.contains(_tabGifts)
            ? MiniSeriesGiftsTab(
                miniSeriesId: widget.shortId,
                service: _analytics,
              )
            : const SizedBox.shrink(),
        _mountedTabs.contains(_tabLikes)
            ? MiniSeriesLikesTab(
                miniSeriesId: widget.shortId,
                totalSeriesLikes: data.likeCount,
                parts: sortedParts,
                service: _analytics,
              )
            : const SizedBox.shrink(),
        _mountedTabs.contains(_tabSettlements)
            ? MiniSeriesSettlementsTab(
                miniSeriesId: widget.shortId,
                service: _analytics,
              )
            : const SizedBox.shrink(),
      ],
    );
  }

  // ==========================================================================
  // PRESERVED ACTIONS (Edit / Delete / Play)
  // ==========================================================================

  void _editShort(BuildContext context, ShortDetailModel shortModel) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(24),
        child: EditShortMasterDialog(
          shortId: widget.shortId,
          shortDetailModel: shortModel,
        ),
      ),
    );
    if (result == true && mounted) {
      await _fetchDetail(widget.shortId);
    }
  }

  void _confirmDeletePart(BuildContext context, String partId) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Part'),
        content: const Text('Are you sure you want to delete this part?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(context);
              final provider = context.read<ShortProvider>();
              final success = await provider.deleteShortPart(partId: partId);
              if (!mounted) return;
              if (success) {
                await _fetchDetail(widget.shortId);
                _loadEpisodeAnalytics();
                globalMessengerKey.currentState?.showSnackBar(
                  const SnackBar(content: Text('Part deleted successfully')),
                );
              } else {
                globalMessengerKey.currentState?.showSnackBar(
                  const SnackBar(content: Text('Failed to delete part')),
                );
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _editPart(BuildContext context, ShortPartModel part) async {
    final detail = context.read<ShortProvider>().shortDetail?.data;
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(24),
        child: EditShortPartDialog(
          shortId: widget.shortId,
          part: part,
          otherPartNumbers: [
            for (final p in detail?.parts ?? const <ShortPartModel>[])
              if (p.partId != part.partId && p.partNumber != null)
                p.partNumber!,
          ],
          totalParts: detail?.totalParts ?? 0,
        ),
      ),
    );
    if (result == true && mounted) {
      await _fetchDetail(widget.shortId);
      _loadEpisodeAnalytics();
    }
  }

  void _confirmDelete(BuildContext context, int shortId) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Short'),
        content: const Text('Are you sure you want to delete this short?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(context);
              final provider = context.read<ShortProvider>();
              final success =
                  await provider.deleteShortMaster(shortId: shortId);
              if (!context.mounted) return;
              if (success) {
                Navigator.pop(context, true);
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _playVideo(BuildContext context, String videoUrl) {
    showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(16),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: SecureContentPage(
            contentId: widget.shortId.toString(),
            contentUrl: videoUrl,
            contentType: secureContentType('SHORT_FILM'),
          ),
        ),
      ),
    );
  }
}
