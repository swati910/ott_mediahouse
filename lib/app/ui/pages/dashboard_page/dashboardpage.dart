import 'package:media_house/app/ui/pages/dashboard_page/components/financial_breakdown_card.dart';
import 'package:media_house/app/ui/pages/dashboard_page/components/movie_transactions_table.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:media_house/app/provider/mediaHouseProvider.dart';
import 'package:media_house/app/provider/themeProvider.dart';
import 'package:media_house/app/provider/user_provider.dart';
import 'package:media_house/app/ui/pages/analytics_page/analytics_colors.dart';
import 'package:media_house/app/ui/pages/dashboard_page/components/settlementCards.dart';
import 'package:media_house/app/ui/pages/dashboard_page/components/buildSummaryCard.dart';
import 'package:media_house/app/ui/pages/dashboard_page/components/contentUploadCrad.dart';
import 'package:media_house/app/ui/pages/profile%20page/ProfilePage.dart';
import 'package:media_house/app/ui/pages/uploadContent_page/select_upload_type.dart';
import 'package:media_house/app/widget/CustomLineGraph.dart';
import 'package:media_house/app/widget/TopMoviesLineGraph.dart';
import 'package:media_house/app/widget/show_toast.dart';
import 'package:media_house/device/utils/ResponsiveWidget.dart';
import 'package:provider/provider.dart';
import '../../../core/utils/sharepreferences.dart';

class DashboardPage extends StatefulWidget {
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  /// Spacing between dashboard sections, and between a heading and its body.
  static const double _sectionGap = 32;
  static const double _titleGap = 14;

  /// Corner radius shared by every dashboard card.
  static const double _radius = 16;

  ImageProvider? _logoImage(String? value) {
    final url = value?.trim();
    if (url == null || url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) return null;
    return NetworkImage(url);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      getData();
    });
  }

  Future<void> getData() async {
    final mediaHouseProvider =
        Provider.of<MediaHouseProvider>(context, listen: false);
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final localSharePreferences = LocalSharePreferences();
    final user = await localSharePreferences.getUser();
    final userId = user?.id;
    // No stored session user: nothing can be loaded (the session handling
    // redirects to login); never crash on a missing value.
    if (userId == null) return;

    // Each request is independent: one failing (e.g. the user profile)
    // must not stop the dashboard's own data from loading. The calls and
    // their order are unchanged.
    Future<void> guarded(String what, Future<void> Function() call) async {
      try {
        await call();
      } catch (e) {
        debugPrint('Dashboard: $what failed: $e');
      }
    }

    if (mounted) {
      await guarded('user', () => userProvider.getUserById(userId));
    }
    if (mounted) {
      await guarded('production house (user)',
          () => userProvider.fetchMediaHouseByUserId(userId, context));
    }
    await guarded('production house',
        () => mediaHouseProvider.fetchMediaHouseByUserId(userId));
    final mediaHouseId = mediaHouseProvider.mediaHouse.id;
    if (mediaHouseId != null && mediaHouseId > 0) {
      await Future.wait([
        guarded('dashboard data',
            () => mediaHouseProvider.fetchMediaHouseDashboardData(mediaHouseId)),
        guarded('transactions',
            () => mediaHouseProvider.fetchMovieTransactions(mediaHouseId)),
      ]);
    } else {
      mediaHouseProvider.reportDashboardUnavailable();
    }
  }

  /// Shown instead of figures that have not loaded (spinner) or failed to
  /// load (message + Retry).
  Widget _figuresPlaceholder(
      ThemeData theme, MediaHouseProvider provider, String section) {
    final error = provider.dashboardError;
    return Container(
      key: Key('dashboard${section}${error == null ? 'Loading' : 'Error'}'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.dividerColor.withValues(alpha: .25)),
      ),
      child: error == null
          ? Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                    strokeWidth: 2.5, color: theme.primaryColor),
              ),
            )
          : Column(
              children: [
                Icon(Icons.error_outline, color: theme.primaryColor),
                const SizedBox(height: 8),
                Text(error,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: theme.canvasColor)),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: getData,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedThemeData =
        Provider.of<ThemeProvider>(context, listen: true).getTheme;
    Provider.of<UserProvider>(context);

    return Consumer<MediaHouseProvider>(builder: (context, provider, child) {
      return Scaffold(
        backgroundColor: selectedThemeData.scaffoldBackgroundColor,
        body: RefreshIndicator(
          onRefresh: getData,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding:
                EdgeInsets.all(ResponsiveWidget.isMobile(context) ? 12 : 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1500),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _dashboardHeader(selectedThemeData, provider, context),
                    const SizedBox(height: _sectionGap),
                    _sectionTitle(
                      selectedThemeData,
                      'Overview',
                      'A snapshot of revenue, audience and content activity.',
                      icon: Icons.dashboard_outlined,
                    ),
                    const SizedBox(height: _titleGap),
                    // Never show the all-zero defaults as real figures:
                    // loading / error state until figures are loaded.
                    if (provider.dashboardLoaded)
                      _summaryGrid(selectedThemeData, provider)
                    else
                      _figuresPlaceholder(
                          selectedThemeData, provider, 'Overview'),
                    const SizedBox(height: _sectionGap),
                    _sectionTitle(
                      selectedThemeData,
                      'Financial Breakdown',
                      'Detailed revenue split across taxes, platform fees, and net creator earnings.',
                      icon: Icons.account_balance_wallet_outlined,
                    ),
                    const SizedBox(height: _titleGap),
                    if (provider.dashboardLoaded)
                      FinancialBreakdownCard(
                          data: provider.mediaHouseDashboardData)
                    else
                      _figuresPlaceholder(
                          selectedThemeData, provider, 'Financial'),
                    const SizedBox(height: _sectionGap),
                    _sectionTitle(
                      selectedThemeData,
                      'Performance',
                      'Upload content and review your top-performing titles.',
                      icon: Icons.insights_outlined,
                    ),
                    const SizedBox(height: _titleGap),
                    _performanceSection(selectedThemeData, provider),
                    // Purchase Transactions: after all performance sections.
                    const SizedBox(height: _sectionGap),
                    _sectionTitle(
                      selectedThemeData,
                      'Purchase Transactions',
                      'Individual purchase orders and earnings per movie title.',
                      icon: Icons.receipt_long_outlined,
                    ),
                    const SizedBox(height: _titleGap),
                    MovieTransactionsTable(
                      transactions: provider.movieTransactions,
                      isLoading: provider.isLoadingMovieTransactions,
                      error: provider.movieTransactionsError,
                    ),
                    const SizedBox(height: _sectionGap),
                    _sectionTitle(
                      selectedThemeData,
                      'Weekly settlements',
                      'Review settlement batches and open their reports.',
                      icon: Icons.event_repeat_outlined,
                    ),
                    const SizedBox(height: _titleGap),
                    const SettlementCard(),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    });
  }

  Widget _dashboardHeader(
      ThemeData theme, MediaHouseProvider provider, BuildContext context) {
    final approved =
        (provider.mediaHouse.status ?? 'PENDING').toUpperCase() == 'APPROVED';
    final logo = _logoImage(provider.mediaHouse.logo);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(_radius),
        border: Border.all(color: theme.dividerColor.withValues(alpha: .25)),
      ),
      child: Row(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(40),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => ProfilePage())),
            child: Stack(
              children: [
                CircleAvatar(
                  radius: ResponsiveWidget.isMobile(context) ? 25 : 31,
                  backgroundImage: logo,
                  child: logo == null ? const Icon(Icons.business) : null,
                ),
                if (approved)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: theme.cardColor,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.verified,
                          color: Colors.blue, size: 16),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  provider.mediaHouse.mediaHouseName ?? 'Production House',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: theme.canvasColor,
                    fontSize: ResponsiveWidget.isMobile(context) ? 18 : 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  provider.mediaHouse.email ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: theme.canvasColor.withValues(alpha: .65)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          _buildActionButton(theme, Icons.file_upload_outlined,
              'Upload Content', context, provider),
        ],
      ),
    );
  }

  Widget _sectionTitle(ThemeData theme, String title, String subtitle,
      {required IconData icon}) {
    final accent = analyticsAccentText(theme);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: theme.primaryColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 20, color: accent),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: TextStyle(
                      color: theme.canvasColor,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2)),
              const SizedBox(height: 2),
              Text(subtitle,
                  style: TextStyle(
                      fontSize: 13,
                      color: theme.canvasColor.withValues(alpha: .62))),
            ],
          ),
        ),
      ],
    );
  }

  Widget _summaryGrid(ThemeData theme, MediaHouseProvider provider) {
    final d = provider.mediaHouseDashboardData;
    final finalRevenue = d.finalProductionHouseRevenue ??
        d.productionHouseRevenue ??
        d.mediaHouseNetRevenue ??
        0.0;
    final grossCustPayment =
        d.customerPayment ?? d.mediaHouseGrossRevenue ?? 0.0;

    final cards = <Widget>[
      BuildSummaryCard(
        icon: Icons.currency_rupee_sharp,
        title: 'Final Net Share',
        value: formatCurrency(finalRevenue),
        onTap: () => _showGraphDialog(
          theme: theme,
          title: 'Revenue Graph',
          yAxisLabel: 'sales',
          graphNumber: 0,
          metrics: const ['revenue'],
        ),
      ),
      BuildSummaryCard(
        icon: Icons.payments_outlined,
        title: 'Customer Payment',
        value: formatCurrency(grossCustPayment),
        onTap: null,
      ),
      BuildSummaryCard(
        icon: Icons.visibility_outlined,
        title: 'Total Views',
        value: '${d.totalViews ?? 0}',
        onTap: () => _showGraphDialog(
          theme: theme,
          title: 'Views Graph',
          yAxisLabel: 'views',
          graphNumber: 1,
          metrics: const ['views'],
        ),
      ),
      BuildSummaryCard(
        icon: Icons.play_circle_outline_sharp,
        title: 'Live Content',
        value: '${d.liveContent ?? d.approvedContent ?? 0}',
        onTap: () => _showGraphDialog(
          theme: theme,
          title: 'Released Content',
          yAxisLabel: 'Released',
          graphNumber: 2,
          metrics: const ['Released'],
        ),
      ),
      BuildSummaryCard(
        icon: Icons.hourglass_top_outlined,
        title: 'Pending Content',
        value: '${d.pendingContent ?? d.pendingContentCount ?? 0}',
        onTap: null,
      ),
      BuildSummaryCard(
        icon: Icons.schedule,
        title: 'Upcoming Content',
        value: '${d.upcomingContent ?? d.upcomingContentCount ?? 0}',
        onTap: null,
      ),
    ];
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth >= 1200
          ? 6
          : constraints.maxWidth >= 800
              ? 3
              : 2;
      final cardHeight = constraints.maxWidth < 500 ? 128.0 : 142.0;
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: cards.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          mainAxisExtent: cardHeight,
        ),
        itemBuilder: (_, index) => cards[index],
      );
    });
  }

  Widget _performanceSection(ThemeData theme, MediaHouseProvider provider) {
    final graph = Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_radius)),
      color: theme.cardColor,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_radius),
          border: Border.all(color: theme.dividerColor.withValues(alpha: .25)),
        ),
        padding: const EdgeInsets.all(14),
        child: const TopMoviesLineGraph(isRevenue: true),
      ),
    );
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth < 900) {
        return Column(
          children: [
            SizedBox(
                height: 250, child: ContentUploadCard(provider.mediaHouse)),
            const SizedBox(height: 12),
            SizedBox(
                height: constraints.maxWidth < 500 ? 480 : 420, child: graph),
          ],
        );
      }
      return SizedBox(
        height: 430,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: ContentUploadCard(provider.mediaHouse)),
            const SizedBox(width: 12),
            Expanded(flex: 3, child: graph),
          ],
        ),
      );
    });
  }

  void _showGraphDialog({
    required ThemeData theme,
    required String title,
    required String yAxisLabel,
    required int graphNumber,
    required List<String> metrics,
  }) {
    final size = MediaQuery.of(context).size;
    final dialogWidth = math.min(size.width * 0.95, 1100.0);
    final dialogHeight = math.min(size.height * 0.9, 760.0);

    showDialog(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: theme.cardColor,
          insetPadding: EdgeInsets.symmetric(
            horizontal: ResponsiveWidget.isMobile(context) ? 10 : 24,
            vertical: ResponsiveWidget.isMobile(context) ? 16 : 24,
          ),
          child: SizedBox(
            width: dialogWidth,
            height: dialogHeight,
            child: CustomLineGraph(
              title: title,
              yAxisLabel: yAxisLabel,
              canPop: true,
              graphNumber: graphNumber,
              metrics: metrics,
            ),
          ),
        );
      },
    );
  }

  Widget _buildActionButton(ThemeData theme, IconData icon, String tooltip,
      BuildContext context, MediaHouseProvider provider) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: theme.cardColor,
      ),
      child: Padding(
        padding: const EdgeInsets.all(2.0),
        child: IconButton(
          highlightColor: theme.primaryColor,
          tooltip: tooltip,
          onPressed: () {
            (provider.mediaHouse.status ?? 'PENDING').toUpperCase() ==
                    "APPROVED"
                ? showDialog(
                    context: context,
                    barrierDismissible: false,
                    builder: (_) => SelectUploadTypeDialog(),
                  )
                : CustomToast.show(
                    context, "First you need to get approval from admin",
                    isSuccess: false);
          },
          icon: Icon(
            icon,
            color: theme.canvasColor,
          ),
        ),
      ),
    );
  }
}
