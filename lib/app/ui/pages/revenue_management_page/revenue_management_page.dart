import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../../data/models/response/production_house_revenue.dart';
import '../../../core/revenue/production_house_revenue_service.dart';
import '../../../provider/themeProvider.dart';
import '../analytics_page/analytics_colors.dart';
import '../../../core/utils/file_download_helper.dart';
import 'revenue_excel_export.dart';
import 'revenue_report_controller.dart';
import 'revenue_statement.dart';
import 'revenue_widgets.dart';

final _fieldDate = DateFormat('yyyy-MM-dd');

/// Revenue Management: one page for the logged-in production house.
///
/// * No content type, no content → production house revenue
///   (by-production-house, the session's production house ID).
/// * A content type → revenue of that content type only (by-content-type).
/// * A content → that content's row of by-content-type (by-content/{id} is
///   not used).
///
/// Download Excel exports exactly what is shown.
///
/// Selecting a content type or a content loads at once; date changes are
/// applied with Apply Filters.
class RevenueManagementPage extends StatefulWidget {
  const RevenueManagementPage({super.key, this.service, this.clock});

  /// Injectable for tests; defaults to the session-scoped service.
  final ProductionHouseRevenueService? service;
  final DateTime Function()? clock;

  @override
  State<RevenueManagementPage> createState() => _RevenueManagementPageState();
}

class _RevenueManagementPageState extends State<RevenueManagementPage> {
  late final RevenueReportController _controller = RevenueReportController(
    service: widget.service,
    clock: widget.clock,
  );

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
    _controller.initialLoad();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _controller.dispose();
    super.dispose();
  }

  void _apply() {
    final invalid = _controller.validateDraft();
    if (invalid != null) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(invalid)));
      return;
    }
    _controller.apply();
  }

  void _setTypeAndApply(String? type) {
    final d = _controller.draft;
    _controller.setDraft(type == null
        ? d.copyWith(clearContentType: true)
        : d.copyWith(contentType: type));
    _apply();
  }

  void _setContentAndApply(PhRevenueContentRow? row) {
    final d = _controller.draft;
    _controller.setDraft(
        row == null ? d.copyWith(clearContent: true) : d.copyWith(content: row));
    _apply();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Provider.of<ThemeProvider>(context).getTheme;
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _header(theme),
            const SizedBox(height: 18),
            _filters(context, theme),
            const SizedBox(height: 10),
            Text(
              'Showing: ${describeRange(_controller.applied)}',
              key: const Key('revenueAppliedRange'),
              style: TextStyle(
                  color: analyticsSecondaryText(theme), fontSize: 13),
            ),
            const SizedBox(height: 16),
            _buildBody(theme),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- header

  Widget _header(ThemeData theme) {
    final accent = analyticsAccentText(theme);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: revenueHighlightFill(theme),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(Icons.table_chart_outlined, color: accent, size: 28),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Revenue Management',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: theme.canvasColor,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Your production house revenue with GST, gateway fee, '
                'production share and TDS. Select a content type or a '
                'content to see its revenue.',
                style: TextStyle(color: analyticsSecondaryText(theme)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // --------------------------------------------------------------- filters

  Future<void> _pickDate(BuildContext context, {required bool isFrom}) async {
    final today = _controller.today;
    final last = DateTime(today.year, today.month, today.day);
    final draft = _controller.draft;
    var initial = (isFrom ? draft.fromDate : draft.toDate) ?? last;
    if (initial.isAfter(last)) initial = last;
    final first = DateTime(2020);
    if (initial.isBefore(first)) initial = first;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (picked == null) return;
    _controller.setDraft(isFrom
        ? draft.copyWith(fromDate: picked)
        : draft.copyWith(toDate: picked));
  }

  Widget _filters(BuildContext context, ThemeData theme) {
    final draft = _controller.draft;
    final busy = _controller.loading;
    final accent = analyticsAccentText(theme);

    Widget dateField(String label, DateTime? value, bool isFrom) => SizedBox(
          width: 200,
          child: InkWell(
            key: Key(isFrom ? 'revenueFromDate' : 'revenueToDate'),
            borderRadius: BorderRadius.circular(8),
            onTap: busy ? null : () => _pickDate(context, isFrom: isFrom),
            child: InputDecorator(
              decoration: revenueInputDecoration(theme, label).copyWith(
                floatingLabelBehavior: FloatingLabelBehavior.always,
                suffixIcon: Icon(Icons.calendar_month_outlined,
                    color: theme.canvasColor.withValues(alpha: 0.7)),
              ),
              child: Text(
                value == null ? 'yyyy-MM-dd' : _fieldDate.format(value),
                style: TextStyle(
                  fontSize: 15,
                  color: value == null
                      ? analyticsSecondaryText(theme)
                      : theme.canvasColor,
                ),
              ),
            ),
          ),
        );

    Widget dropdown<T>({
      required Key key,
      required String label,
      required double width,
      required T value,
      required List<DropdownMenuItem<T>> items,
      required ValueChanged<T?>? onChanged,
    }) =>
        SizedBox(
          width: width,
          child: KeyedSubtree(
            // Keyed by the value so programmatic changes re-sync the field.
            key: ValueKey('$key:$value:${items.length}'),
            child: DropdownButtonFormField<T>(
              key: key,
              initialValue: value,
              isExpanded: true,
              dropdownColor: theme.cardColor,
              iconEnabledColor: theme.canvasColor.withValues(alpha: 0.7),
              iconDisabledColor: theme.canvasColor.withValues(alpha: 0.3),
              style: TextStyle(color: theme.canvasColor, fontSize: 15),
              decoration: revenueInputDecoration(theme, label).copyWith(
                floatingLabelBehavior: FloatingLabelBehavior.always,
              ),
              items: items,
              onChanged: onChanged,
            ),
          ),
        );

    final options = _controller.optionsFor(draft.contentType);
    final selectedContent = draft.content?.key;

    return Wrap(
      spacing: 14,
      runSpacing: 14,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        dateField('From Date', draft.fromDate, true),
        dateField('To Date', draft.toDate, false),
        dropdown<String?>(
          key: const Key('revenueContentTypeFilter'),
          label: 'Content Type',
          width: 220,
          value: draft.contentType,
          items: [
            const DropdownMenuItem<String?>(
                value: null, child: Text('All types')),
            for (final type in RevenueContentType.values)
              DropdownMenuItem<String?>(
                value: type,
                child: Text(RevenueContentType.labelOf(type)),
              ),
          ],
          onChanged: busy ? null : _setTypeAndApply,
        ),
        dropdown<String?>(
          key: const Key('revenueContentFilter'),
          label: 'Content',
          width: 300,
          value: options.any((o) => o.key == selectedContent)
              ? selectedContent
              : null,
          items: [
            const DropdownMenuItem<String?>(
                value: null, child: Text('All content')),
            for (final row in options)
              DropdownMenuItem<String?>(
                value: row.key,
                child: Text(
                  '${row.displayTitle} · ${row.contentTypeLabel}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: busy || options.isEmpty
              ? null
              : (key) {
                  PhRevenueContentRow? row;
                  for (final o in options) {
                    if (o.key == key) row = o;
                  }
                  _setContentAndApply(row);
                },
        ),
        ElevatedButton.icon(
          key: const Key('revenueApplyFilters'),
          onPressed: busy ? null : _apply,
          style: ElevatedButton.styleFrom(
            backgroundColor: theme.primaryColor,
            foregroundColor: Colors.white,
            shape: const StadiumBorder(),
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          ),
          icon: const Icon(Icons.filter_alt_outlined, size: 20),
          label: const Text('Apply Filters', style: TextStyle(fontSize: 15)),
        ),
        OutlinedButton.icon(
          key: const Key('revenueResetFilters'),
          onPressed: busy ? null : _controller.reset,
          style: OutlinedButton.styleFrom(
            foregroundColor: accent,
            side: BorderSide(color: accent),
            shape: const StadiumBorder(),
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          ),
          icon: const Icon(Icons.restart_alt, size: 20),
          label: const Text('Reset Filters', style: TextStyle(fontSize: 15)),
        ),
        OutlinedButton.icon(
          key: const Key('revenueDownloadExcel'),
          onPressed: busy || _downloading || _viewData == null
              ? null
              : _download,
          style: OutlinedButton.styleFrom(
            foregroundColor: theme.canvasColor,
            side: BorderSide(color: theme.canvasColor.withValues(alpha: 0.5)),
            shape: const StadiumBorder(),
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          ),
          icon: _downloading
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: theme.canvasColor),
                )
              : const Icon(Icons.download_outlined, size: 20),
          label: const Text('Download Excel', style: TextStyle(fontSize: 15)),
        ),
      ],
    );
  }

  // ------------------------------------------------------------------ body

  /// What the applied filters show (null while loading, on error or when
  /// there is nothing to show). Used for the screen and the Excel export.
  _RevenueViewData? get _viewData {
    if (_controller.loading || _controller.error != null) return null;
    final applied = _controller.applied;
    if (_controller.view == RevenueView.content) {
      final row = _controller.contentDetail;
      if (row == null || !row.figures.hasAnyValue) return null;
      final pct = RevenuePercents.of(row.figures);
      return _RevenueViewData(
        title: '${row.displayTitle} (${row.contentTypeLabel}) - Transaction '
            '& Revenue Summary',
        scope: row.displayTitle,
        figures: row.figures,
        rows: [row],
        currency: row.figures.currency ?? _controller.report?.currency,
        percents: pct,
      );
    }
    final report = _controller.report;
    if (report == null || report.isEmpty) return null;
    final house = report.productionHouseName;
    final scope = applied.contentType == null
        ? 'All Content'
        : RevenueContentType.labelOf(applied.contentType);
    return _RevenueViewData(
      title: '$scope Consolidated - Transaction & Revenue Summary'
          '${house == null ? '' : ' ($house)'}',
      scope: scope,
      figures: report.summary,
      rows: report.content,
      currency: report.currency,
      percents: RevenuePercents.of(report.summary, report.content),
      house: house,
    );
  }

  bool _downloading = false;

  Future<void> _download() async {
    final data = _viewData;
    if (data == null || _downloading) return;
    setState(() => _downloading = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final applied = _controller.applied;
    try {
      final bytes = buildRevenueWorkbook(
        title: data.title,
        filters: 'Filters: ${describeRange(applied)}',
        summary: data.figures,
        rows: data.rows,
        currency: data.currency,
      );
      await saveFile(
        bytes,
        revenueExcelFileName(
            scope: data.scope, from: applied.fromDate, to: applied.toDate),
        revenueExcelMimeType,
      );
    } catch (e) {
      messenger?.showSnackBar(SnackBar(
          content: Text('Unable to download the Excel file: $e')));
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Widget _buildBody(ThemeData theme) {
    if (_controller.loading) return RevenueLoading(theme: theme);
    final error = _controller.error;
    if (error != null) {
      final canRetry = _controller.errorKind != RevenueErrorKind.session &&
          _controller.errorKind != RevenueErrorKind.ownership;
      return RevenueMessage(
        key: const Key('revenueError'),
        theme: theme,
        icon: _controller.errorKind == RevenueErrorKind.ownership
            ? Icons.gpp_maybe_outlined
            : Icons.error_outline,
        message: error,
        isError: true,
        onRetry: canRetry ? _controller.retry : null,
      );
    }

    final isContent = _controller.view == RevenueView.content;
    final data = _viewData;
    if (data == null) {
      return _empty(
          theme,
          isContent
              ? 'No revenue was recorded for this content in the selected '
                  'period.'
              : 'No revenue was recorded for the selected filters.');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isContent)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('revenueBackToAll'),
              onPressed: () => _setContentAndApply(null),
              style: TextButton.styleFrom(
                  foregroundColor: analyticsAccentText(theme)),
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text('Back to all content'),
            ),
          ),
        if (data.figures.hasAnyValue)
          RevenueStatement(
            key: const Key('revenueStatement'),
            theme: theme,
            title: data.title,
            figures: data.figures,
            currency: data.currency,
            gstPercent: data.percents.gst,
            gatewayPercent: data.percents.gateway,
            sharePercent: data.percents.share,
            payoutPercent: data.percents.payout,
            tdsPercent: data.percents.tds,
          ),
        if (data.rows.isNotEmpty) ...[
          const SizedBox(height: 28),
          if (!isContent) ...[
            Text(
              'Select a content (or View) to see its own revenue statement.',
              style: TextStyle(color: analyticsSecondaryText(theme)),
            ),
            const SizedBox(height: 8),
          ],
          RevenueContentTable(
            key: const Key('revenueContentTable'),
            theme: theme,
            title: isContent
                ? 'Content-wise Revenue - ${data.rows.first.displayTitle}'
                : 'Content-wise Revenue - ${data.scope}'
                    '${data.house == null ? '' : ' (${data.house})'}',
            rows: data.rows,
            currency: data.currency,
            onSelect: isContent || _controller.loading
                ? null
                : _setContentAndApply,
          ),
        ],
      ],
    );
  }

  Widget _empty(ThemeData theme, String message) => RevenueMessage(
        key: const Key('revenueEmpty'),
        theme: theme,
        icon: Icons.insights_outlined,
        message: message,
      );
}

class _RevenueViewData {
  const _RevenueViewData({
    required this.title,
    required this.scope,
    required this.figures,
    required this.rows,
    required this.percents,
    this.currency,
    this.house,
  });

  final String title;
  final String scope;
  final PhRevenueFigures figures;
  final List<PhRevenueContentRow> rows;
  final RevenuePercents percents;
  final String? currency;
  final String? house;
}
