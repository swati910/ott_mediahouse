import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/analytics/movie_revenue_analytics_service.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/sharepreferences.dart';
import '../../../../data/models/response/movie_revenue_summary.dart';
import '../../../../domain/entities/content.dart';
import 'analytics_colors.dart';

typedef ProductionHouseIdLoader = Future<int?> Function();

/// Movie-wise revenue analytics for the logged-in production house: pick one
/// of its own movies and an optional date range, then see that movie's
/// revenue summary. Location-wise and age-wise revenue need a Production
/// House-authorized backend API that does not exist yet; those panels say so
/// instead of calling the admin-only analytics API or showing made-up data.
class MovieRevenueAnalyticsSection extends StatefulWidget {
  const MovieRevenueAnalyticsSection({
    super.key,
    required this.theme,
    this.service,
    this.productionHouseIdLoader,
  });

  final ThemeData theme;
  final MovieRevenueAnalyticsService? service;

  /// Defaults to the production house in the current session.
  final ProductionHouseIdLoader? productionHouseIdLoader;

  @override
  State<MovieRevenueAnalyticsSection> createState() =>
      _MovieRevenueAnalyticsSectionState();
}

class _MovieRevenueAnalyticsSectionState
    extends State<MovieRevenueAnalyticsSection> {
  static final _apiDate = DateFormat('yyyy-MM-dd');
  static final _displayDate = DateFormat('dd MMM yyyy');

  late final MovieRevenueAnalyticsService _service =
      widget.service ?? MovieRevenueAnalyticsService();

  int? _productionHouseId;
  List<Content> _movies = const [];
  bool _loadingMovies = true;
  String? _moviesError;

  int? _selectedMovieId;
  DateTime? _fromDraft;
  DateTime? _toDraft;
  DateTime? _fromApplied;
  DateTime? _toApplied;

  bool _loadingRevenue = false;
  MovieRevenueSummary? _summary;
  String? _revenueError;

  /// Incremented per revenue request; a response for an older request (e.g.
  /// the previously selected movie) is discarded.
  int _revenueRequest = 0;

  @override
  void initState() {
    super.initState();
    _loadMovies();
  }

  Future<int?> _loadProductionHouseId() async {
    final loader = widget.productionHouseIdLoader;
    if (loader != null) return loader();
    final mediaHouse = await LocalSharePreferences().getMediaHouse();
    return mediaHouse?.id;
  }

  Future<void> _loadMovies() async {
    setState(() {
      _loadingMovies = true;
      _moviesError = null;
    });
    try {
      final id = await _loadProductionHouseId();
      if (id == null || id <= 0) {
        throw MovieAnalyticsException(
            'Production house not found. Please sign in again.');
      }
      final movies = await _service.fetchOwnMovies(id);
      if (!mounted) return;
      setState(() {
        _productionHouseId = id;
        _movies = movies;
        _loadingMovies = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMovies = false;
        _moviesError = e is MovieAnalyticsException
            ? e.message
            : 'Unable to load your movies. Please try again.';
      });
    }
  }

  Future<void> _loadRevenue() async {
    final movieId = _selectedMovieId;
    final productionHouseId = _productionHouseId;
    if (movieId == null || productionHouseId == null) return;
    final request = ++_revenueRequest;
    setState(() {
      _loadingRevenue = true;
      _revenueError = null;
      _summary = null;
    });
    final result = await _service.fetchRevenue(
      productionHouseId: productionHouseId,
      contentId: movieId,
      fromDate: _fromApplied == null ? null : _apiDate.format(_fromApplied!),
      toDate: _toApplied == null ? null : _apiDate.format(_toApplied!),
    );
    if (!mounted || request != _revenueRequest) return;
    setState(() {
      _loadingRevenue = false;
      _summary = result.summary;
      _revenueError = result.error;
    });
  }

  void _onMovieChanged(int? id) {
    if (id == null || id == _selectedMovieId) return;
    setState(() => _selectedMovieId = id);
    _loadRevenue();
  }

  void _applyDates() {
    if (_fromDraft != null &&
        _toDraft != null &&
        _fromDraft!.isAfter(_toDraft!)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('"From" date must be on or before the "To" date.')));
      return;
    }
    setState(() {
      _fromApplied = _fromDraft;
      _toApplied = _toDraft;
    });
    _loadRevenue();
  }

  void _resetDates() {
    final hadFilter = _fromApplied != null || _toApplied != null;
    setState(() {
      _fromDraft = _toDraft = _fromApplied = _toApplied = null;
    });
    if (hadFilter) _loadRevenue();
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final now = DateTime.now();
    final initial = (isFrom ? _fromDraft : _toDraft) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isAfter(now) ? now : initial,
      firstDate: DateTime(2020),
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isFrom) {
        _fromDraft = picked;
      } else {
        _toDraft = picked;
      }
    });
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 5)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Movie Analytics',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: analyticsAccentText(theme),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Revenue for one of your movies. Leave the dates empty for all-time revenue.',
            style: TextStyle(color: analyticsSecondaryText(theme)),
          ),
          const SizedBox(height: 16),
          _buildFilters(theme),
          const SizedBox(height: 20),
          _sectionTitle(theme, 'Revenue Summary'),
          const SizedBox(height: 10),
          _buildSummary(theme),
          const SizedBox(height: 20),
          _sectionTitle(theme, 'Location-wise Revenue'),
          const SizedBox(height: 10),
          _pendingApiPanel(
            theme,
            icon: Icons.public,
            message:
                'Country, state, district and city revenue for a movie needs a '
                'Production House location-wise revenue API. It is not available '
                'yet, so no data is shown.',
          ),
          const SizedBox(height: 20),
          _sectionTitle(theme, 'Age-wise Revenue'),
          const SizedBox(height: 10),
          _pendingApiPanel(
            theme,
            icon: Icons.groups_outlined,
            message:
                'Revenue by age group for a movie needs a Production House '
                'age-wise revenue API. It is not available yet, so no data is shown.',
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(ThemeData theme, String text) => Text(
        text,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: analyticsAccentText(theme),
        ),
      );

  Widget _buildFilters(ThemeData theme) {
    if (_loadingMovies) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: LinearProgressIndicator(
          color: analyticsAccentText(theme),
          backgroundColor: theme.canvasColor.withValues(alpha: 0.12),
        ),
      );
    }
    if (_moviesError != null) {
      return _messageRow(
        theme,
        icon: Icons.error_outline,
        color: Colors.redAccent,
        message: _moviesError!,
        action: TextButton(
          onPressed: _loadMovies,
          style: _textButtonStyle(theme),
          child: const Text('Retry'),
        ),
      );
    }
    if (_movies.isEmpty) {
      return _messageRow(
        theme,
        icon: Icons.movie_outlined,
        color: analyticsAccentText(theme),
        message:
            'You have no movies yet. Revenue analytics will appear once you upload one.',
      );
    }

    final dropdown = DropdownButtonFormField<int>(
      key: const Key('movieAnalyticsDropdown'),
      initialValue: _selectedMovieId,
      isExpanded: true,
      dropdownColor: theme.cardColor,
      style: Theme.of(context)
          .textTheme
          .titleMedium
          ?.copyWith(color: theme.canvasColor),
      iconEnabledColor: theme.canvasColor.withValues(alpha: 0.7),
      decoration: InputDecoration(
        labelText: 'Movie',
        labelStyle: TextStyle(color: analyticsSecondaryText(theme)),
        border: const OutlineInputBorder(),
        enabledBorder: OutlineInputBorder(
          borderSide:
              BorderSide(color: theme.canvasColor.withValues(alpha: 0.3)),
        ),
        isDense: true,
      ),
      hint: Text(
        'Select a movie',
        style: TextStyle(color: analyticsSecondaryText(theme)),
      ),
      items: [
        for (final movie in _movies)
          DropdownMenuItem<int>(
            value: movie.id,
            child: Text(
              (movie.title ?? '').trim().isEmpty
                  ? 'Untitled #${movie.id}'
                  : movie.title!,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: _onMovieChanged,
    );

    final dates = Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _dateButton(theme, label: 'From', value: _fromDraft, isFrom: true),
        _dateButton(theme, label: 'To', value: _toDraft, isFrom: false),
        ElevatedButton(
          onPressed: _selectedMovieId == null ? null : _applyDates,
          child: const Text('Apply Filter'),
        ),
        TextButton(
          style: _textButtonStyle(theme),
          onPressed:
              (_fromDraft ?? _toDraft ?? _fromApplied ?? _toApplied) == null
                  ? null
                  : _resetDates,
          child: const Text('Reset Filter'),
        ),
      ],
    );

    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth >= 760) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(width: 320, child: dropdown),
            const SizedBox(width: 16),
            Expanded(child: dates),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [dropdown, const SizedBox(height: 12), dates],
      );
    });
  }

  Widget _dateButton(
    ThemeData theme, {
    required String label,
    required DateTime? value,
    required bool isFrom,
  }) {
    return OutlinedButton.icon(
      onPressed: () => _pickDate(isFrom: isFrom),
      style: OutlinedButton.styleFrom(
        foregroundColor: value == null
            ? theme.canvasColor.withValues(alpha: 0.8)
            : analyticsAccentText(theme),
        side: BorderSide(
          color: value == null
              ? theme.canvasColor.withValues(alpha: 0.3)
              : analyticsAccentText(theme),
        ),
      ),
      icon: const Icon(Icons.calendar_today_outlined, size: 16),
      label: Text(value == null
          ? '$label date'
          : '$label: ${_displayDate.format(value)}'),
    );
  }

  Widget _buildSummary(ThemeData theme) {
    if (_selectedMovieId == null) {
      return _messageRow(
        theme,
        icon: Icons.touch_app_outlined,
        color: analyticsAccentText(theme),
        message: 'Select a movie to see its revenue.',
      );
    }
    if (_loadingRevenue) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: CircularProgressIndicator(color: analyticsAccentText(theme)),
        ),
      );
    }
    if (_revenueError != null) {
      return _messageRow(
        theme,
        icon: Icons.error_outline,
        color: Colors.redAccent,
        message: _revenueError!,
        action: TextButton(
          onPressed: _loadRevenue,
          style: _textButtonStyle(theme),
          child: const Text('Retry'),
        ),
      );
    }
    final summary = _summary;
    if (summary == null || !summary.hasAnyValue) {
      return _messageRow(
        theme,
        icon: Icons.insights_outlined,
        color: analyticsAccentText(theme),
        message: 'No revenue recorded for this movie in the selected period.',
      );
    }
    final range = _fromApplied == null && _toApplied == null
        ? 'All time'
        : '${_fromApplied == null ? 'Start' : _displayDate.format(_fromApplied!)}'
            ' – ${_toApplied == null ? 'Today' : _displayDate.format(_toApplied!)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(range,
            style: TextStyle(
                fontSize: 12,
                color: analyticsSecondaryText(theme))),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _summaryCard(theme, 'Customer Payment', summary.customerPayment,
                Icons.payments_outlined),
            _summaryCard(theme, 'Gross Revenue', summary.grossRevenue,
                Icons.account_balance_wallet_outlined),
            _summaryCard(theme, 'Net Revenue', summary.netRevenue,
                Icons.savings_outlined),
          ],
        ),
      ],
    );
  }

  Widget _summaryCard(
      ThemeData theme, String label, num? value, IconData icon) {
    return Container(
      key: Key('movieAnalyticsCard:$label'),
      width: 220,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.primaryColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.primaryColor.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, size: 18, color: analyticsAccentText(theme)),
            const SizedBox(width: 6),
            Flexible(
              child: Text(label,
                  style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: analyticsAccentText(theme))),
            ),
          ]),
          const SizedBox(height: 8),
          Text(
            value == null ? 'Not provided' : CurrencyFormatter.format(value),
            style: TextStyle(
              fontSize: value == null ? 14 : 20,
              fontWeight: FontWeight.w700,
              color: value == null
                  ? analyticsSecondaryText(theme)
                  : analyticsAccentText(theme),
            ),
          ),
        ],
      ),
    );
  }

  ButtonStyle _textButtonStyle(ThemeData theme) =>
      TextButton.styleFrom(foregroundColor: analyticsAccentText(theme));

  Widget _pendingApiPanel(ThemeData theme,
      {required IconData icon, required String message}) {
    return _messageRow(
      theme,
      icon: icon,
      color: analyticsSecondaryText(theme),
      message: message,
    );
  }

  Widget _messageRow(
    ThemeData theme, {
    required IconData icon,
    required Color color,
    required String message,
    Widget? action,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: analyticsIsDark(theme)
                ? theme.canvasColor.withValues(alpha: 0.18)
                : theme.primaryColor.withValues(alpha: 0.15)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message,
                style: TextStyle(color: theme.canvasColor.withValues(alpha: 0.8))),
          ),
          if (action != null) action,
        ],
      ),
    );
  }
}
