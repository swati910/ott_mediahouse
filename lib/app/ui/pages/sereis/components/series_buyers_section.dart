import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../data/models/response/series_buyers_models.dart';
import '../../../../../data/models/response/series_detail_response.dart';
import '../../../../core/analytics/series_buyers_service.dart';

/// Controller allowing `SeriesDetailsPage` Season/Episode cards to jump straight
/// to the Season Buyers or Episode Buyers tab with the exact database IDs
/// (`season.id` and `episode.id`) preselected.
class SeriesBuyersController extends ChangeNotifier {
  int _tabIndex = 0;
  int? _seasonId;
  int? _episodeId;
  int _version = 0;

  int get tabIndex => _tabIndex;
  int? get seasonId => _seasonId;
  int? get episodeId => _episodeId;
  int get version => _version;

  void openSeriesBuyers() {
    _tabIndex = 0;
    _version++;
    notifyListeners();
  }

  void openSeasonBuyers(int seasonId) {
    _tabIndex = 1;
    _seasonId = seasonId;
    _episodeId = null;
    _version++;
    notifyListeners();
  }

  void openEpisodeBuyers({required int seasonId, required int episodeId}) {
    _tabIndex = 2;
    _seasonId = seasonId;
    _episodeId = episodeId;
    _version++;
    notifyListeners();
  }
}

final NumberFormat _inr4 = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 4,
);
final NumberFormat _intFmt = NumberFormat('#,##0', 'en_IN');
final DateFormat _dtFmt = DateFormat('dd MMM yyyy, hh:mm a');
final DateFormat _dateFmt = DateFormat('yyyy-MM-dd');

String _fmtInr(num? v) => (v == null || !v.isFinite) ? '—' : _inr4.format(v);
String _fmtInt(int? v) => v == null ? '—' : _intFmt.format(v);
String _fmtDt(DateTime? d) => d == null ? '—' : _dtFmt.format(d);

bool _isDark(ThemeData t) => t.brightness == Brightness.dark;
Color _cardBg(ThemeData t) => _isDark(t) ? const Color(0xFF16161A) : Colors.white;
Color _surfaceBg(ThemeData t) =>
    _isDark(t) ? const Color(0xFF1E1F25) : const Color(0xFFF8FAFC);
Color _border(ThemeData t) =>
    _isDark(t) ? Colors.white.withValues(alpha: 0.10) : const Color(0xFFE5E7EB);
Color _textPrimary(ThemeData t) =>
    _isDark(t) ? Colors.white : const Color(0xFF111827);
Color _textSecondary(ThemeData t) =>
    _isDark(t) ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);
Color _accent(ThemeData t) => _isDark(t)
    ? Color.lerp(t.primaryColor, Colors.white, 0.25)!
    : t.primaryColor;

/// Buyers section for regular `SERIES` (never `MINI_SERIES`).
///
/// Sub-tabs:
/// 1. Series Buyers (`GET /api/contentList/getUsersByContentId` using
///    `contentId`, plus summary metrics from
///    `GET /ott/series/{seriesId}/analytics/summary`).
/// 2. Season Buyers (real season summary from
///    `GET /ott/series/{seriesId}/season/{seasonId}/analytics` + clear
///    backend-pending notice for paginated season buyers list).
/// 3. Episode Buyers (real episode summary from
///    `GET /ott/series/{seriesId}/episode/{episodeId}/analytics` + clear
///    backend-pending notice for paginated episode buyers list).
class SeriesBuyersSection extends StatefulWidget {
  const SeriesBuyersSection({
    super.key,
    required this.seriesId,
    required this.contentId,
    required this.seasons,
    this.controller,
    this.service,
  });

  /// Database ID of the Series record (used for `/ott/series/{seriesId}/...`).
  final int seriesId;

  /// Database ID of the ContentList record (used ONLY for
  /// `GET /api/contentList/getUsersByContentId`).
  final int? contentId;

  final List<SeasonBundle> seasons;
  final SeriesBuyersController? controller;
  final SeriesBuyersService? service;

  @override
  State<SeriesBuyersSection> createState() => _SeriesBuyersSectionState();
}

class _SeriesBuyersSectionState extends State<SeriesBuyersSection> {
  static const _tabs = ['Series Buyers', 'Season Buyers', 'Episode Buyers'];

  late final SeriesBuyersService _service =
      widget.service ?? SeriesBuyersService();

  int _selectedTab = 0;
  bool _filtersExpanded = false;

  // Draft filter inputs (applied when user clicks "Apply Filters").
  final _searchCtrl = TextEditingController();
  final _countryCtrl = TextEditingController();
  final _stateCtrl = TextEditingController();
  final _districtCtrl = TextEditingController();
  final _talukaCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _pincodeCtrl = TextEditingController();
  DateTime? _draftStartDate;
  DateTime? _draftEndDate;
  String? _draftGender;
  String _draftPurchaseType = 'ALL';
  String _draftPaymentStatus = 'ALL';

  // Active applied filter for Series Buyers tab.
  SeriesBuyersFilter _filter = const SeriesBuyersFilter();

  // Series Buyers data state
  SeriesBuyersPage? _seriesBuyersPage;
  SeriesBuyersSummary? _seriesSummary;
  bool _seriesLoading = true;
  String? _seriesError;
  String? _seriesSummaryError;
  bool _summaryRequested = false;

  // Season Buyers tab state
  int? _selectedSeasonTabId;
  SeriesBuyersSummary? _seasonSummary;
  bool _seasonLoading = false;
  String? _seasonError;
  bool _allSeasonsRequested = false;

  // Episode Buyers tab state (dependent dropdowns)
  int? _selectedEpTabSeasonId;
  int? _selectedEpTabEpisodeId;
  SeriesBuyersSummary? _episodeSummary;
  bool _episodeLoading = false;
  String? _episodeError;
  bool _allEpisodesRequested = false;

  int _lastControllerVersion = -1;

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_onControllerChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadSeriesBuyers();
      _loadSeriesSummary();
    });
  }

  @override
  void didUpdateWidget(covariant SeriesBuyersSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onControllerChanged);
      widget.controller?.addListener(_onControllerChanged);
    }
    if (oldWidget.contentId != widget.contentId ||
        oldWidget.seriesId != widget.seriesId) {
      _loadSeriesBuyers();
      _loadSeriesSummary();
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onControllerChanged);
    _searchCtrl.dispose();
    _countryCtrl.dispose();
    _stateCtrl.dispose();
    _districtCtrl.dispose();
    _talukaCtrl.dispose();
    _cityCtrl.dispose();
    _pincodeCtrl.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    final c = widget.controller;
    if (c == null || c.version == _lastControllerVersion) return;
    _lastControllerVersion = c.version;
    setState(() {
      _selectedTab = c.tabIndex;
      if (c.tabIndex == 1 && c.seasonId != null) {
        _selectedSeasonTabId = c.seasonId;
      } else if (c.tabIndex == 2) {
        _selectedEpTabSeasonId = c.seasonId;
        _selectedEpTabEpisodeId = c.episodeId;
      }
    });
    if (c.tabIndex == 1 && c.seasonId != null) {
      _loadSeasonAnalytics(c.seasonId!);
    } else if (c.tabIndex == 2 && c.episodeId != null) {
      _loadEpisodeAnalytics(c.episodeId!);
    }
  }

  SeasonBundle? _seasonBundleById(int? seasonId) {
    if (seasonId == null) return null;
    for (final b in widget.seasons) {
      if (b.season.id == seasonId) return b;
    }
    return null;
  }

  Episode? _episodeById(SeasonBundle? bundle, int? episodeId) {
    if (bundle == null || episodeId == null) return null;
    for (final e in bundle.episodes) {
      if (e.id == episodeId) return e;
    }
    return null;
  }

  String _seasonLabel(SeasonBundle b) {
    final numLabel = 'Season ${b.season.seasonNumber ?? '-'}';
    final title = (b.season.title ?? '').trim();
    return title.isEmpty ? numLabel : '$numLabel • $title';
  }

  String _episodeLabel(Episode e) {
    final numLabel = 'Episode ${e.episodeNumber ?? '-'}';
    final title = (e.title ?? '').trim();
    return title.isEmpty ? numLabel : '$numLabel • $title';
  }

  // ---------------------------------------------------------------------------
  // API loaders (independent per tab)
  // ---------------------------------------------------------------------------

  Future<void> _loadSeriesBuyers() async {
    final cid = widget.contentId;
    if (cid == null || cid <= 0) {
      setState(() {
        _seriesLoading = false;
        _seriesError =
            'Content ID is unavailable for this series; buyers cannot be loaded.';
        _seriesBuyersPage = null;
      });
      return;
    }
    setState(() {
      _seriesLoading = true;
      _seriesError = null;
    });
    try {
      final page = await _service.fetchSeriesBuyers(
        contentId: cid,
        filter: _filter,
      );
      if (!mounted) return;
      setState(() {
        _seriesBuyersPage = page;
        _seriesLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _seriesError = e.toString();
        _seriesBuyersPage = null;
        _seriesLoading = false;
      });
    }
  }

  Future<void> _loadSeriesSummary({bool force = false}) async {
    if (widget.seriesId <= 0 || (_summaryRequested && !force)) return;
    _summaryRequested = true;
    setState(() => _seriesSummaryError = null);
    try {
      final s = await _service.fetchSeriesAnalyticsSummary(widget.seriesId);
      if (!mounted) return;
      setState(() => _seriesSummary = s);
    } catch (e) {
      if (!mounted) return;
      setState(() => _seriesSummaryError = e.toString());
    }
  }

  Future<void> _loadAllSeasonsAnalytics() async {
    if (widget.seriesId <= 0 || _allSeasonsRequested) return;
    _allSeasonsRequested = true;
    setState(() {
      _seasonLoading = true;
      _seasonError = null;
    });
    try {
      final s = await _service.fetchAllSeasonsAnalytics(widget.seriesId);
      if (!mounted) return;
      setState(() {
        _seasonSummary = s;
        _seasonLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _seasonError = e.toString();
        _seasonLoading = false;
      });
    }
  }

  Future<void> _loadAllEpisodesAnalytics() async {
    if (widget.seriesId <= 0 || _allEpisodesRequested) return;
    _allEpisodesRequested = true;
    setState(() {
      _episodeLoading = true;
      _episodeError = null;
    });
    try {
      final s = await _service.fetchAllEpisodesAnalytics(widget.seriesId);
      if (!mounted) return;
      setState(() {
        _episodeSummary = s;
        _episodeLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _episodeError = e.toString();
        _episodeLoading = false;
      });
    }
  }

  Future<void> _loadSeasonAnalytics(int seasonId) async {
    setState(() {
      _seasonLoading = true;
      _seasonError = null;
      _seasonSummary = null;
    });
    try {
      final s = await _service.fetchSeasonAnalytics(
        seriesId: widget.seriesId,
        seasonId: seasonId,
      );
      if (!mounted) return;
      setState(() {
        _seasonSummary = s;
        _seasonLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _seasonError = e.toString();
        _seasonLoading = false;
      });
    }
  }

  Future<void> _loadEpisodeAnalytics(int episodeId) async {
    setState(() {
      _episodeLoading = true;
      _episodeError = null;
      _episodeSummary = null;
    });
    try {
      final s = await _service.fetchEpisodeAnalytics(
        seriesId: widget.seriesId,
        episodeId: episodeId,
      );
      if (!mounted) return;
      setState(() {
        _episodeSummary = s;
        _episodeLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _episodeError = e.toString();
        _episodeLoading = false;
      });
    }
  }

  void _applyFilters() {
    setState(() {
      _filter = _filter.copyWith(
        keyword: _searchCtrl.text.trim(),
        startDate:
            _draftStartDate == null ? null : _dateFmt.format(_draftStartDate!),
        clearStartDate: _draftStartDate == null,
        endDate: _draftEndDate == null ? null : _dateFmt.format(_draftEndDate!),
        clearEndDate: _draftEndDate == null,
        country: _countryCtrl.text.trim(),
        state: _stateCtrl.text.trim(),
        district: _districtCtrl.text.trim(),
        taluka: _talukaCtrl.text.trim(),
        city: _cityCtrl.text.trim(),
        pincode: _pincodeCtrl.text.trim(),
        gender: _draftGender,
        clearGender: _draftGender == null,
        purchaseType: _draftPurchaseType,
        paymentStatus: _draftPaymentStatus,
        page: 0,
      );
    });
    _loadSeriesBuyers();
  }

  void _resetFilters() {
    _searchCtrl.clear();
    _countryCtrl.clear();
    _stateCtrl.clear();
    _districtCtrl.clear();
    _talukaCtrl.clear();
    _cityCtrl.clear();
    _pincodeCtrl.clear();
    setState(() {
      _draftStartDate = null;
      _draftEndDate = null;
      _draftGender = null;
      _draftPurchaseType = 'ALL';
      _draftPaymentStatus = 'ALL';
      _filter = SeriesBuyersFilter(size: _filter.size);
    });
    _loadSeriesBuyers();
  }

  List<SeriesBuyerItem> _visibleSeriesItems() {
    final all = _seriesBuyersPage?.items ?? const [];
    return all.where((item) {
      if (_filter.purchaseType != 'ALL') {
        final raw = (item.purchaseType ?? '').toUpperCase();
        if (_filter.purchaseType == 'FULL_SERIES' && !item.isFullSeries) {
          return false;
        }
        if (_filter.purchaseType == 'SEASON' && !raw.contains('SEASON')) {
          return false;
        }
        if (_filter.purchaseType == 'EPISODE' && !raw.contains('EPISODE')) {
          return false;
        }
        if (_filter.purchaseType == 'GIFT' && !raw.contains('GIFT')) {
          return false;
        }
      }
      if (_filter.paymentStatus != 'ALL' &&
          !(item.paymentStatus ?? '')
              .toUpperCase()
              .contains(_filter.paymentStatus)) {
        return false;
      }
      return true;
    }).toList(growable: false);
  }

  // ---------------------------------------------------------------------------
  // BUILD
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('seriesBuyersSection'),
      decoration: BoxDecoration(
        color: _cardBg(theme),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border(theme)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: Row(
              children: [
                Icon(Icons.people_outline_rounded,
                    size: 20, color: theme.primaryColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Buyers',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary(theme),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _buildSubTabBar(theme),
          Padding(
            padding: const EdgeInsets.all(20),
            child: IndexedStack(
              index: _selectedTab,
              sizing: StackFit.loose,
              children: [
                _buildSeriesBuyersTab(theme),
                _buildSeasonBuyersTab(theme),
                _buildEpisodeBuyersTab(theme),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubTabBar(ThemeData theme) {
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: _border(theme))),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < _tabs.length; i++)
              InkWell(
                key: Key('seriesBuyersTab-${_tabs[i]}'),
                onTap: () {
                  setState(() => _selectedTab = i);
                  if (i == 1 && _selectedSeasonTabId == null) {
                    _loadAllSeasonsAnalytics();
                  } else if (i == 2 && _selectedEpTabEpisodeId == null) {
                    _loadAllEpisodesAnalytics();
                  }
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: _selectedTab == i
                            ? theme.primaryColor
                            : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                  ),
                  child: Text(
                    _tabs[i],
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight:
                          _selectedTab == i ? FontWeight.w700 : FontWeight.w500,
                      color: _selectedTab == i
                          ? _accent(theme)
                          : _textSecondary(theme),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // 1. SERIES BUYERS TAB
  // ===========================================================================

  Widget _buildSeriesBuyersTab(ThemeData theme) {
    final page = _seriesBuyersPage;
    final pageSummary = page?.summary;
    final mergedSummary = SeriesBuyersSummary(
      totalUniqueBuyers: _seriesSummary?.totalUniqueBuyers ??
          pageSummary?.totalUniqueBuyers,
      fullSeriesPurchases: _seriesSummary?.fullSeriesPurchases ??
          pageSummary?.fullSeriesPurchases,
      totalSeasonPurchases: _seriesSummary?.totalSeasonPurchases ??
          pageSummary?.totalSeasonPurchases,
      totalEpisodePurchases: _seriesSummary?.totalEpisodePurchases ??
          pageSummary?.totalEpisodePurchases,
      totalTransactions: _seriesSummary?.totalTransactions ??
          pageSummary?.totalTransactions ??
          page?.totalElements,
      totalPurchaseAmount: _seriesSummary?.totalPurchaseAmount ??
          pageSummary?.totalPurchaseAmount,
    );
    final items = _visibleSeriesItems();
    final summaryCards = <_Kpi>[
      if (mergedSummary.totalUniqueBuyers != null)
        _Kpi('Total Unique Buyers', _fmtInt(mergedSummary.totalUniqueBuyers),
            Icons.people_outline),
      if (mergedSummary.fullSeriesPurchases != null)
        _Kpi('Full Series Purchases',
            _fmtInt(mergedSummary.fullSeriesPurchases), Icons.live_tv_outlined),
      if (mergedSummary.totalSeasonPurchases != null)
        _Kpi('Season Purchases', _fmtInt(mergedSummary.totalSeasonPurchases),
            Icons.layers_outlined),
      if (mergedSummary.totalEpisodePurchases != null)
        _Kpi('Episode Purchases', _fmtInt(mergedSummary.totalEpisodePurchases),
            Icons.video_library_outlined),
      if (mergedSummary.totalTransactions != null)
        _Kpi('Total Transactions', _fmtInt(mergedSummary.totalTransactions),
            Icons.receipt_long_outlined),
      if (mergedSummary.totalPurchaseAmount != null)
        _Kpi('Total Purchase Amount', _fmtInr(mergedSummary.totalPurchaseAmount),
            Icons.currency_rupee),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (summaryCards.isNotEmpty) ...[
          _summaryGrid(theme, summaryCards),
          const SizedBox(height: 12),
        ],
        if (_seriesSummaryError != null) ...[
          _errorCard(
            theme,
            _seriesSummaryError!,
            () => _loadSeriesSummary(force: true),
          ),
          const SizedBox(height: 12),
        ],
        _buildFilterControls(theme),
        const SizedBox(height: 12),
        if (_seriesLoading)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: CircularProgressIndicator(color: theme.primaryColor),
            ),
          )
        else if (_seriesError != null)
          _errorCard(theme, _seriesError!, _loadSeriesBuyers)
        else if (items.isEmpty)
          _emptyBox(
            theme,
            Icons.people_outline,
            _filter.hasAnyFilter
                ? 'No buyers match your selected filters.'
                : 'No series buyers found.',
            null,
          )
        else
          _seriesBuyersTable(theme, items, page?.page ?? 0, page?.size ?? 10),
        if (page != null &&
            items.isNotEmpty &&
            !_seriesLoading &&
            _seriesError == null) ...[
          const SizedBox(height: 12),
          _paginationBar(
            theme,
            page: page.page,
            size: _filter.size,
            totalElements: page.effectiveTotalElements,
            totalPages: page.effectiveTotalPages,
            onPage: (p) {
              setState(() => _filter = _filter.copyWith(page: p));
              _loadSeriesBuyers();
            },
            onSize: (s) {
              setState(() => _filter = _filter.copyWith(size: s, page: 0));
              _loadSeriesBuyers();
            },
          ),
        ],
      ],
    );
  }

  Widget _buildFilterControls(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surfaceBg(theme),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border(theme)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 240,
                child: _textField(theme, _searchCtrl, 'Search by buyer name'),
              ),
              _dropdownWrap(
                theme,
                DropdownButton<String>(
                  value: _draftPurchaseType,
                  isDense: true,
                  dropdownColor: _cardBg(theme),
                  items: const [
                    DropdownMenuItem(value: 'ALL', child: Text('All Purchases')),
                    DropdownMenuItem(
                        value: 'FULL_SERIES', child: Text('Full Series')),
                    DropdownMenuItem(
                        value: 'SEASON', child: Text('Season Purchase')),
                    DropdownMenuItem(
                        value: 'EPISODE', child: Text('Episode Purchase')),
                    DropdownMenuItem(
                        value: 'GIFT', child: Text('Gift Purchase')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _draftPurchaseType = v);
                  },
                ),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    setState(() => _filtersExpanded = !_filtersExpanded),
                icon: Icon(
                  _filtersExpanded ? Icons.expand_less : Icons.tune_rounded,
                  size: 16,
                ),
                label: Text(_filtersExpanded ? 'Hide Filters' : 'More Filters'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _textPrimary(theme),
                  side: BorderSide(color: _border(theme)),
                ),
              ),
              FilledButton(
                onPressed: _applyFilters,
                style: FilledButton.styleFrom(
                  backgroundColor: theme.primaryColor,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Apply Filters'),
              ),
              TextButton(
                onPressed: _resetFilters,
                style: TextButton.styleFrom(foregroundColor: _accent(theme)),
                child: const Text('Reset Filters'),
              ),
            ],
          ),
          if (_filtersExpanded) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: _border(theme)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _datePickerChip(
                  theme,
                  label: _draftStartDate == null
                      ? 'From Date'
                      : _dateFmt.format(_draftStartDate!),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now(),
                      initialDate: _draftStartDate ?? DateTime.now(),
                    );
                    if (d != null) setState(() => _draftStartDate = d);
                  },
                ),
                _datePickerChip(
                  theme,
                  label: _draftEndDate == null
                      ? 'To Date'
                      : _dateFmt.format(_draftEndDate!),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now(),
                      initialDate: _draftEndDate ?? DateTime.now(),
                    );
                    if (d != null) setState(() => _draftEndDate = d);
                  },
                ),
                SizedBox(
                    width: 150,
                    child: _textField(theme, _countryCtrl, 'Country')),
                SizedBox(
                    width: 150, child: _textField(theme, _stateCtrl, 'State')),
                SizedBox(
                    width: 150,
                    child: _textField(theme, _districtCtrl, 'District')),
                SizedBox(
                    width: 150,
                    child: _textField(theme, _talukaCtrl, 'Taluka')),
                SizedBox(
                    width: 150, child: _textField(theme, _cityCtrl, 'City')),
                SizedBox(
                    width: 130,
                    child: _textField(theme, _pincodeCtrl, 'Pincode')),
                _dropdownWrap(
                  theme,
                  DropdownButton<String?>(
                    value: _draftGender,
                    hint: const Text('Gender'),
                    isDense: true,
                    dropdownColor: _cardBg(theme),
                    items: const [
                      DropdownMenuItem(value: null, child: Text('All Genders')),
                      DropdownMenuItem(value: 'MALE', child: Text('Male')),
                      DropdownMenuItem(value: 'FEMALE', child: Text('Female')),
                      DropdownMenuItem(value: 'OTHER', child: Text('Other')),
                    ],
                    onChanged: (v) => setState(() => _draftGender = v),
                  ),
                ),
                _dropdownWrap(
                  theme,
                  DropdownButton<String>(
                    value: _draftPaymentStatus,
                    isDense: true,
                    dropdownColor: _cardBg(theme),
                    items: const [
                      DropdownMenuItem(
                          value: 'ALL', child: Text('All Statuses')),
                      DropdownMenuItem(
                          value: 'SUCCESS', child: Text('Success')),
                      DropdownMenuItem(
                          value: 'COMPLETED', child: Text('Completed')),
                      DropdownMenuItem(
                          value: 'PENDING', child: Text('Pending')),
                      DropdownMenuItem(value: 'FAILED', child: Text('Failed')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _draftPaymentStatus = v);
                    },
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _seriesBuyersTable(
    ThemeData theme,
    List<SeriesBuyerItem> items,
    int page,
    int size,
  ) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border(theme)),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(builder: (context, constraints) {
        final width = math.max(constraints.maxWidth, 980.0);
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width,
            child: Column(
              children: [
                Container(
                  color: _surfaceBg(theme),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      SizedBox(width: 56, child: Text('Sr. No.', style: _th(theme))),
                      Expanded(
                          flex: 3, child: Text('Buyer Name', style: _th(theme))),
                      Expanded(
                          flex: 2,
                          child: Text('Purchase Type', style: _th(theme))),
                      Expanded(
                          flex: 1,
                          child: Text('Seasons',
                              textAlign: TextAlign.right, style: _th(theme))),
                      Expanded(
                          flex: 1,
                          child: Text('Episodes',
                              textAlign: TextAlign.right, style: _th(theme))),
                      Expanded(
                          flex: 2,
                          child: Text('Amount Paid',
                              textAlign: TextAlign.right, style: _th(theme))),
                      Expanded(
                          flex: 2,
                          child: Text('Purchase Date',
                              textAlign: TextAlign.right, style: _th(theme))),
                      Expanded(
                          flex: 2,
                          child: Text('Status',
                              textAlign: TextAlign.center, style: _th(theme))),
                      const SizedBox(
                          width: 104,
                          child: Text('Action', textAlign: TextAlign.right)),
                    ],
                  ),
                ),
                Divider(height: 1, color: _border(theme)),
                for (var i = 0; i < items.length; i++) ...[
                  _buyerRow(theme, items[i], (page * size) + i + 1),
                  if (i < items.length - 1)
                    Divider(height: 1, color: _border(theme)),
                ],
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _buyerRow(ThemeData theme, SeriesBuyerItem b, int srNo) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Text('$srNo',
                style: TextStyle(fontSize: 12.5, color: _textSecondary(theme))),
          ),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  b.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _textPrimary(theme),
                  ),
                ),
                Text(
                  [
                    b.authorizedIdentifier,
                    if (b.locationLabel != '—') b.locationLabel,
                  ].join(' • '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: _textSecondary(theme)),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: _badge(
                theme,
                b.purchaseTypeLabel,
                b.isFullSeries ? theme.primaryColor : _textSecondary(theme),
              ),
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              _fmtInt(b.seasonsPurchasedCount),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 12.5, color: _textPrimary(theme)),
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              _fmtInt(b.episodesPurchasedCount),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 12.5, color: _textPrimary(theme)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              _fmtInr(b.amountPaid),
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: _textPrimary(theme),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              _fmtDt(b.purchaseDate),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 11.5, color: _textSecondary(theme)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Center(
              child: _statusBadge(theme, b.paymentStatus),
            ),
          ),
          SizedBox(
            width: 104,
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => _showBuyerDetailsDialog(b),
                style: TextButton.styleFrom(
                  foregroundColor: _accent(theme),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                ),
                child: const Text('View Details',
                    style: TextStyle(fontSize: 12.5)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 2. SEASON BUYERS TAB
  // ===========================================================================

  Widget _buildSeasonBuyersTab(ThemeData theme) {
    final selectedBundle = _seasonBundleById(_selectedSeasonTabId);
    final seasonName =
        selectedBundle == null ? 'All Seasons' : _seasonLabel(selectedBundle);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Select Season:',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: _textPrimary(theme),
              ),
            ),
            _dropdownWrap(
              theme,
              DropdownButton<int?>(
                key: const Key('seasonBuyersDropdown'),
                value: _selectedSeasonTabId,
                isDense: true,
                dropdownColor: _cardBg(theme),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('All Seasons'),
                  ),
                  for (final b in widget.seasons)
                    if (b.season.id != null)
                      DropdownMenuItem<int?>(
                        value: b.season.id,
                        child: Text(
                          _seasonLabel(b),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                ],
                onChanged: (seasonId) {
                  setState(() {
                    _selectedSeasonTabId = seasonId;
                    _seasonSummary = null;
                    _seasonError = null;
                  });
                  if (seasonId != null) _loadSeasonAnalytics(seasonId);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_seasonLoading)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: CircularProgressIndicator(color: theme.primaryColor),
            ),
          )
        else if (_seasonError != null)
          _errorCard(
            theme,
            _seasonError!,
            () {
              if (_selectedSeasonTabId != null) {
                _loadSeasonAnalytics(_selectedSeasonTabId!);
              }
            },
          )
        else ...[
          Builder(builder: (_) {
            final seasonCards = <_Kpi>[
              if (selectedBundle != null)
                _Kpi('Season Name', seasonName, Icons.layers_outlined),
              if (_seasonSummary?.totalUniqueBuyers != null)
                _Kpi(
                  'Total Season Buyers',
                  _fmtInt(_seasonSummary!.totalUniqueBuyers),
                  Icons.people_outline,
                ),
              if (_seasonSummary?.totalSeasonPurchases != null)
                _Kpi(
                  'Direct Season Purchases',
                  _fmtInt(_seasonSummary!.totalSeasonPurchases),
                  Icons.shopping_bag_outlined,
                ),
              if (_seasonSummary?.totalEpisodePurchases != null)
                _Kpi(
                  'Episode Purchases',
                  _fmtInt(_seasonSummary!.totalEpisodePurchases),
                  Icons.video_library_outlined,
                ),
              if (selectedBundle != null || _seasonSummary?.totalEpisodes != null)
                _Kpi(
                  'Total Episodes',
                  _fmtInt(selectedBundle?.episodes.length ??
                      _seasonSummary?.totalEpisodes),
                  Icons.video_collection_outlined,
                ),
              if (_seasonSummary?.totalPurchaseAmount != null)
                _Kpi(
                  'Purchase Amount',
                  _fmtInr(_seasonSummary!.totalPurchaseAmount),
                  Icons.currency_rupee,
                ),
              if (_seasonSummary?.productionHouseRevenue != null)
                _Kpi(
                  'Production House Revenue',
                  _fmtInr(_seasonSummary!.productionHouseRevenue),
                  Icons.account_balance_wallet_outlined,
                ),
            ];
            if (seasonCards.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _summaryGrid(theme, seasonCards),
            );
          }),
        ],
        _emptyBox(
          theme,
          Icons.layers_outlined,
          SeriesBuyersService.seasonBuyersListApiAvailable
              ? 'No buyers found for this season.'
              : 'Buyer details are currently unavailable.',
          null,
        ),
      ],
    );
  }

  // ===========================================================================
  // 3. EPISODE BUYERS TAB
  // ===========================================================================

  Widget _buildEpisodeBuyersTab(ThemeData theme) {
    final seasonBundle = _seasonBundleById(_selectedEpTabSeasonId);
    final episodes = seasonBundle == null
        ? const <Episode>[]
        : ([...seasonBundle.episodes]
          ..sort((a, b) => (a.episodeNumber ?? 0).compareTo(b.episodeNumber ?? 0)));
    final selectedEpisode = _episodeById(seasonBundle, _selectedEpTabEpisodeId);
    final episodeName =
        selectedEpisode == null ? '—' : _episodeLabel(selectedEpisode);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _dropdownWrap(
              theme,
              DropdownButton<int?>(
                key: const Key('episodeBuyersSeasonDropdown'),
                value: _selectedEpTabSeasonId,
                hint: const Text('Select Season'),
                isDense: true,
                dropdownColor: _cardBg(theme),
                items: [
                  for (final b in widget.seasons)
                    if (b.season.id != null)
                      DropdownMenuItem<int?>(
                        value: b.season.id,
                        child: Text(
                          _seasonLabel(b),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                ],
                onChanged: (newSeasonId) {
                  final newBundle = _seasonBundleById(newSeasonId);
                  final validEpIds = {
                    for (final e in newBundle?.episodes ?? const <Episode>[])
                      if (e.id != null) e.id!,
                  };
                  // Clear any previously selected episode that does not belong
                  // to the newly selected season.
                  final keepEpisode = _selectedEpTabEpisodeId != null &&
                      validEpIds.contains(_selectedEpTabEpisodeId);
                  setState(() {
                    _selectedEpTabSeasonId = newSeasonId;
                    if (!keepEpisode) {
                      _selectedEpTabEpisodeId = null;
                      _episodeSummary = null;
                      _episodeError = null;
                    }
                  });
                },
              ),
            ),
            _dropdownWrap(
              theme,
              DropdownButton<int?>(
                key: const Key('episodeBuyersEpisodeDropdown'),
                value: selectedEpisode?.id,
                hint: const Text('Select Episode'),
                isDense: true,
                dropdownColor: _cardBg(theme),
                items: [
                  for (final e in episodes)
                    if (e.id != null)
                      DropdownMenuItem<int?>(
                        value: e.id,
                        child: Text(
                          _episodeLabel(e),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                ],
                onChanged: seasonBundle == null
                    ? null
                    : (epId) {
                        setState(() {
                          _selectedEpTabEpisodeId = epId;
                          _episodeSummary = null;
                          _episodeError = null;
                        });
                        if (epId != null) _loadEpisodeAnalytics(epId);
                      },
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_episodeLoading)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: CircularProgressIndicator(color: theme.primaryColor),
            ),
          )
        else if (_episodeError != null)
          _errorCard(
            theme,
            _episodeError!,
            () {
              if (_selectedEpTabEpisodeId != null) {
                _loadEpisodeAnalytics(_selectedEpTabEpisodeId!);
              }
            },
          )
        else ...[
          Builder(builder: (_) {
            final epCards = <_Kpi>[
              if (selectedEpisode != null)
                _Kpi('Episode Name', episodeName, Icons.play_circle_outline),
              if (_episodeSummary?.totalUniqueBuyers != null)
                _Kpi(
                  'Total Episode Buyers',
                  _fmtInt(_episodeSummary!.totalUniqueBuyers),
                  Icons.people_outline,
                ),
              if (_episodeSummary?.totalEpisodePurchases != null)
                _Kpi(
                  'Total Direct Purchases',
                  _fmtInt(_episodeSummary!.totalEpisodePurchases),
                  Icons.shopping_bag_outlined,
                ),
              if (_episodeSummary?.totalPurchaseAmount != null)
                _Kpi(
                  'Purchase Amount',
                  _fmtInr(_episodeSummary!.totalPurchaseAmount),
                  Icons.currency_rupee,
                ),
              if (_episodeSummary?.productionHouseRevenue != null)
                _Kpi(
                  'Production House Revenue',
                  _fmtInr(_episodeSummary!.productionHouseRevenue),
                  Icons.account_balance_wallet_outlined,
                ),
            ];
            if (epCards.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _summaryGrid(theme, epCards),
            );
          }),
        ],
        _emptyBox(
          theme,
          Icons.video_library_outlined,
          SeriesBuyersService.episodeBuyersListApiAvailable
              ? 'No buyers found for this episode.'
              : 'Buyer details are currently unavailable.',
          null,
        ),
      ],
    );
  }

  // ===========================================================================
  // BUYER DETAILS DIALOG
  // ===========================================================================

  void _showBuyerDetailsDialog(SeriesBuyerItem b) {
    final theme = Theme.of(context);
    showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: _cardBg(theme),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        insetPadding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720, maxHeight: 640),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor:
                          theme.primaryColor.withValues(alpha: 0.14),
                      backgroundImage: b.profileImage != null
                          ? NetworkImage(b.profileImage!)
                          : null,
                      child: b.profileImage == null
                          ? Text(
                              b.displayName.characters.first.toUpperCase(),
                              style: TextStyle(
                                color: theme.primaryColor,
                                fontWeight: FontWeight.w800,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            b.displayName,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: _textPrimary(theme),
                            ),
                          ),
                          Text(
                            'ID: ${b.authorizedIdentifier}',
                            style: TextStyle(
                                fontSize: 12, color: _textSecondary(theme)),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon:
                          Icon(Icons.close_rounded, color: _textSecondary(theme)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _sectionHeading(theme, 'CUSTOMER DETAILS'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    _kv(theme, 'Buyer Name', b.displayName),
                    _kv(theme, 'Identifier', b.authorizedIdentifier),
                    _kv(theme, 'Location', b.locationLabel),
                    if (b.gender != null) _kv(theme, 'Gender', b.gender!),
                  ],
                ),
                const SizedBox(height: 16),
                Divider(height: 1, color: _border(theme)),
                const SizedBox(height: 14),
                _sectionHeading(theme, 'PURCHASE SUMMARY'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    _kv(
                      theme,
                      'Full Series Purchased',
                      b.fullSeriesPurchased == null
                          ? 'Not classified'
                          : (b.fullSeriesPurchased! ? 'Yes' : 'No'),
                    ),
                    _kv(theme, 'Seasons Purchased',
                        _fmtInt(b.seasonsPurchasedCount)),
                    _kv(theme, 'Episodes Purchased',
                        _fmtInt(b.episodesPurchasedCount)),
                    _kv(theme, 'Total Transactions',
                        _fmtInt(b.transactionCount)),
                    _kv(theme, 'Total Amount Paid', _fmtInr(b.amountPaid)),
                    _kv(theme, 'First Purchase', _fmtDt(b.firstPurchaseDate)),
                    _kv(theme, 'Latest Purchase', _fmtDt(b.purchaseDate)),
                  ],
                ),
                const SizedBox(height: 16),
                Divider(height: 1, color: _border(theme)),
                const SizedBox(height: 14),
                _sectionHeading(theme, 'PURCHASE HISTORY'),
                const SizedBox(height: 8),
                if (b.transactionId != null ||
                    b.purchaseDate != null ||
                    b.amountPaid != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _surfaceBg(theme),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _border(theme)),
                    ),
                    child: Wrap(
                      spacing: 16,
                      runSpacing: 6,
                      children: [
                        _kv(theme, 'Season',
                            b.seasonNumber != null ? 'S${b.seasonNumber}' : '—'),
                        _kv(theme, 'Episode',
                            b.episodeNumber != null ? 'E${b.episodeNumber}' : '—'),
                        _kv(theme, 'Purchase Type', b.purchaseTypeLabel),
                        _kv(theme, 'Amount', _fmtInr(b.amountPaid)),
                        _kv(theme, 'Purchase Date', _fmtDt(b.purchaseDate)),
                        _kv(theme, 'Valid Till', _fmtDt(b.validTill)),
                        _kv(theme, 'Status', b.paymentStatus ?? '—'),
                      ],
                    ),
                  )
                else
                  _emptyBox(
                    theme,
                    Icons.receipt_long_outlined,
                    'No purchase history available.',
                    null,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // SMALL BUILDING BLOCKS
  // ===========================================================================

  Widget _summaryGrid(ThemeData theme, List<_Kpi> items) {
    if (items.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, constraints) {
      const gap = 12.0;
      final w = constraints.maxWidth;
      final maxCols = w >= 1000 ? 6 : (w >= 640 ? 3 : (w >= 380 ? 2 : 1));
      final cols = math.min(items.length, maxCols);
      final cardW = (w - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final item in items)
            SizedBox(
              width: cardW,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _surfaceBg(theme),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _border(theme)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(item.icon, size: 15, color: theme.primaryColor),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _textSecondary(theme),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        item.value,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: _textPrimary(theme),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    });
  }

  Widget _paginationBar(
    ThemeData theme, {
    required int page,
    required int size,
    required int totalElements,
    required int totalPages,
    required ValueChanged<int> onPage,
    required ValueChanged<int> onSize,
  }) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        Wrap(
          spacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Page ${page + 1} of $totalPages • ${_fmtInt(totalElements)} records',
              style: TextStyle(fontSize: 12.5, color: _textSecondary(theme)),
            ),
            _dropdownWrap(
              theme,
              DropdownButton<int>(
                value: size,
                isDense: true,
                dropdownColor: _cardBg(theme),
                items: const [
                  DropdownMenuItem(value: 10, child: Text('10 / page')),
                  DropdownMenuItem(value: 20, child: Text('20 / page')),
                  DropdownMenuItem(value: 50, child: Text('50 / page')),
                ],
                onChanged: (v) {
                  if (v != null) onSize(v);
                },
              ),
            ),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            OutlinedButton(
              onPressed: page > 0 ? () => onPage(page - 1) : null,
              child: const Text('Previous'),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: page + 1 < totalPages ? () => onPage(page + 1) : null,
              child: const Text('Next'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _errorCard(ThemeData theme, String msg, VoidCallback onRetry) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.primaryColor.withValues(alpha: _isDark(theme) ? 0.14 : 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.primaryColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded,
              color: theme.primaryColor, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(msg,
                style: TextStyle(fontSize: 13, color: _textPrimary(theme))),
          ),
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('Retry'),
            style: TextButton.styleFrom(foregroundColor: _accent(theme)),
          ),
        ],
      ),
    );
  }

  Widget _emptyBox(
    ThemeData theme,
    IconData icon,
    String title,
    String? subtitle,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      decoration: BoxDecoration(
        color: _surfaceBg(theme),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border(theme)),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 30, color: _textSecondary(theme)),
            const SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: _textPrimary(theme),
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: _textSecondary(theme),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _textField(
    ThemeData theme,
    TextEditingController ctrl,
    String hint,
  ) =>
      TextField(
        controller: ctrl,
        style: TextStyle(fontSize: 13, color: _textPrimary(theme)),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(fontSize: 12.5, color: _textSecondary(theme)),
          isDense: true,
          filled: true,
          fillColor: _cardBg(theme),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: _border(theme)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: _border(theme)),
          ),
        ),
      );

  Widget _dropdownWrap(ThemeData theme, Widget child) => Container(
        constraints: const BoxConstraints(maxWidth: 280),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: _cardBg(theme),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _border(theme)),
        ),
        child: DropdownButtonHideUnderline(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: child,
          ),
        ),
      );

  Widget _datePickerChip(
    ThemeData theme, {
    required String label,
    required VoidCallback onTap,
  }) =>
      OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(Icons.calendar_today_outlined,
            size: 14, color: _textSecondary(theme)),
        label: Text(label,
            style: TextStyle(fontSize: 12.5, color: _textPrimary(theme))),
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: _border(theme)),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      );

  Widget _badge(ThemeData theme, String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      );

  Widget _statusBadge(ThemeData theme, String? status) {
    final s = (status ?? '').trim();
    if (s.isEmpty) return _badge(theme, '—', _textSecondary(theme));
    final u = s.toUpperCase();
    final c = (u.contains('FAIL') || u.contains('CANCEL'))
        ? const Color(0xFFDC2626)
        : (u.contains('PEND')
            ? const Color(0xFFD97706)
            : const Color(0xFF059669));
    return _badge(theme, u, c);
  }

  Widget _sectionHeading(ThemeData theme, String text) => Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.7,
          color: _textSecondary(theme),
        ),
      );

  Widget _kv(ThemeData theme, String label, String value) => SizedBox(
        width: 190,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: TextStyle(fontSize: 11, color: _textSecondary(theme))),
            const SizedBox(height: 2),
            Text(value,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _textPrimary(theme))),
          ],
        ),
      );

  TextStyle _th(ThemeData theme) => TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        color: _textSecondary(theme),
      );
}

class _Kpi {
  const _Kpi(this.label, this.value, this.icon);
  final String label;
  final String value;
  final IconData icon;
}
