import 'dart:math' as math;

import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../core/content/content_type.dart';
import '../../../widget/show_toast.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/utils/currency_formatter.dart';

import '../../../../domain/entities/content.dart';
import '../../../provider/themeProvider.dart';
import '../../../provider/videoProvider.dart';
import '../DisplayTrailer.dart';
import '../editMovie.dart';
import '../secure_content_page.dart';
import '../../../../data/models/response/signed_playback.dart';
import 'component/movieRevenueGraph.dart';
import 'component/pending_agreement_tab.dart';
import 'component/content_revenue_breakdown_tab.dart';
import 'component/purchased_users_tab.dart';
import 'component/purchase_gift_activity_tab.dart';
import 'component/audience_analytics_tab.dart';
import 'component/MovieSalesTable.dart';
import '../../widget/cast_crew_edit_dialog.dart';
import '../../widget/content_details_kit.dart';

class MovieDetailsPage extends StatefulWidget {
  final int movieId;
  final int initialTab;

  const MovieDetailsPage({
    super.key,
    required this.movieId,
    this.initialTab = 0,
  });

  @override
  State<MovieDetailsPage> createState() => _MovieDetailsPageState();
}

class _MovieDetailsPageState extends State<MovieDetailsPage>
    with SingleTickerProviderStateMixin {
  static const int _overviewTab = 0;
  static const int _trailersTab = 1;
  static const int _reviewsTab = 2;
  static const int _agreementTab = 3;
  static const int _revenueTab = 4;
  static const int _purchasedUsersTab = 5;
  static const int _analyticsTab = 6;
  static const int _purchaseGiftTab = 7;
  static const int _transactionsTab = 8;

  /// True until the first content request for [widget.movieId] finishes.
  bool isLoading = true;

  /// User-facing error when the content itself could not be loaded.
  String? _loadError;

  static const int _reviewPageSize = 10;
  int _visibleReviews = _reviewPageSize;
  int _selectedTab = _overviewTab;
  int _currentPosterIndex = 0;
  int _posterCount = 0;
  int? _pendingPosterCount;
  final PageController _posterPageController = PageController();
  Timer? _posterAutoSlideTimer;

  AnimationController? _entryController;
  Animation<double> _fadeAnimation = const AlwaysStoppedAnimation<double>(1);
  Animation<Offset> _slideAnimation =
      const AlwaysStoppedAnimation<Offset>(Offset.zero);

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab;
    _initAnimations();
    // Provider fetches notify listeners synchronously, which is not allowed
    // while this widget is being built, so start after the first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fetchData();
    });
  }

  @override
  void didUpdateWidget(covariant MovieDetailsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.movieId != widget.movieId) {
      _visibleReviews = _reviewPageSize;
      _loadError = null;
      isLoading = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fetchData();
      });
    }
  }

  void _initAnimations() {
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 720),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _entryController!,
      curve: Curves.easeOutCubic,
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.04),
      end: Offset.zero,
    ).animate(_fadeAnimation);

    _entryController?.forward();
  }

  @override
  void dispose() {
    _posterAutoSlideTimer?.cancel();
    _posterPageController.dispose();
    _entryController?.dispose();
    super.dispose();
  }

  void _configurePosterAutoSlide(int count) {
    if (_posterCount == count) return;

    _posterCount = count;
    _posterAutoSlideTimer?.cancel();
    _posterAutoSlideTimer = null;

    if (count <= 1) {
      _currentPosterIndex = 0;
      return;
    }

    _posterAutoSlideTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted || !_posterPageController.hasClients) return;
      final nextIndex = (_currentPosterIndex + 1) % _posterCount;
      _posterPageController.animateToPage(
        nextIndex,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeInOut,
      );
    });
  }

  void _schedulePosterAutoSlideConfig(int count) {
    if (_posterCount == count || _pendingPosterCount == count) return;
    _pendingPosterCount = count;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _pendingPosterCount = null;
      _configurePosterAutoSlide(count);
    });
  }

  /// Loads the content (`api/ContentList/getById`), its cast
  /// (`api/Cast/getByContentId`) and its reviews (`api/content/{id}`) in
  /// parallel. A failing cast/review request never blocks the page; a failing
  /// content request shows an error with Retry instead of a endless spinner.
  Future<void> _fetchData() async {
    final provider = Provider.of<VideoProvider>(context, listen: false);
    final requestedId = widget.movieId;
    String? error;
    await Future.wait<void>([
      provider.getContentById(requestedId).then<void>((content) {
        if (content == null) {
          error = 'This content could not be found.';
        }
      }).catchError((Object _) {
        error = 'Unable to load content details. Please retry.';
      }),
      provider
          .fetchCastByContentId(requestedId)
          .catchError((Object e) => debugPrint('Cast load failed: $e')),
      provider
          .fetchRatingReviewByContentId(requestedId)
          .catchError((Object e) => debugPrint('Review load failed: $e')),
    ]);
    if (!mounted || requestedId != widget.movieId) return;
    setState(() {
      isLoading = false;
      _loadError = error;
    });
  }

  void _retry() {
    setState(() {
      isLoading = true;
      _loadError = null;
    });
    _fetchData();
  }

  @override
  Widget build(BuildContext context) {
    final selectedThemeData = Provider.of<ThemeProvider>(context).getTheme;
    final colorScheme = selectedThemeData.colorScheme;

    if (isLoading) {
      return Scaffold(
        backgroundColor: selectedThemeData.scaffoldBackgroundColor,
        body: Center(
          child: CircularProgressIndicator(
            color: selectedThemeData.primaryColor,
          ),
        ),
      );
    }

    return Consumer<VideoProvider>(
      builder: (context, provider, child) {
        // Only render the requested content: the provider may still hold the
        // previously opened title while this one loads.
        final current = provider.content;
        final movie = current?.id == widget.movieId ? current : null;

        if (movie == null) {
          if (_loadError != null) {
            return Scaffold(
              backgroundColor: selectedThemeData.scaffoldBackgroundColor,
              appBar: AppBar(
                backgroundColor: selectedThemeData.primaryColor,
                iconTheme: const IconThemeData(color: Colors.white),
                title: const Text('Content Details',
                    style: TextStyle(color: Colors.white)),
              ),
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.error_outline,
                          size: 44,
                          color: selectedThemeData.canvasColor
                              .withValues(alpha: 0.5)),
                      const SizedBox(height: 12),
                      Text(
                        _loadError!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: selectedThemeData.canvasColor),
                      ),
                      const SizedBox(height: 14),
                      ElevatedButton.icon(
                        onPressed: _retry,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: selectedThemeData.primaryColor,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }
          return Scaffold(
            backgroundColor: selectedThemeData.scaffoldBackgroundColor,
            body: Center(
              child: CircularProgressIndicator(
                color: selectedThemeData.primaryColor,
              ),
            ),
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final isDesktop = width >= 1100;
            final isTablet = width >= 760 && width < 1100;
            final horizontalPadding =
                isDesktop ? 28.0 : (isTablet ? 18.0 : 12.0);

            return Scaffold(
              backgroundColor: selectedThemeData.scaffoldBackgroundColor,
              appBar: AppBar(
                elevation: 0,
                backgroundColor: selectedThemeData.primaryColor,
                iconTheme: IconThemeData(color: Colors.white),
                title: Text(
                  movie.title ?? 'Movie Details',
                  style: TextStyle(
                      fontWeight: FontWeight.w700, color: Colors.white),
                ),
                centerTitle: true,
                actions: [
                  IconButton(
                    tooltip: 'Delete Content',
                    icon: Icon(Icons.delete_outline, color: Colors.white),
                    onPressed: () => _confirmDelete(movie),
                  ),
                ],
              ),
              body: Stack(
                fit: StackFit.expand,
                children: [
                  //  _darkOverlay(),
                  SafeArea(
                    child: FadeTransition(
                      opacity: _fadeAnimation,
                      child: SlideTransition(
                        position: _slideAnimation,
                        child: SingleChildScrollView(
                          padding: EdgeInsets.symmetric(
                            horizontal: horizontalPadding,
                            vertical: 14,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1360),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _staggeredSection(
                                    index: 0,
                                    child: _heroSection(
                                      context,
                                      movie,
                                      provider,
                                      isDesktop: isDesktop,
                                      isTablet: isTablet,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  _staggeredSection(
                                    index: 1,
                                    child: _tabSelector(),
                                  ),
                                  const SizedBox(height: 14),
                                  _staggeredSection(
                                    index: 2,
                                    child: AnimatedSwitcher(
                                      duration:
                                          const Duration(milliseconds: 260),
                                      switchInCurve: Curves.easeOut,
                                      switchOutCurve: Curves.easeIn,
                                      child: _tabContent(
                                        key: ValueKey<int>(_selectedTab),
                                        movie: movie,
                                        provider: provider,
                                        selectedThemeData: selectedThemeData,
                                        isDesktop: isDesktop,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _heroSection(
    BuildContext context,
    Content movie,
    VideoProvider provider, {
    required bool isDesktop,
    required bool isTablet,
  }) {
    final theme = Provider.of<ThemeProvider>(context).getTheme;
    final languageNames = detailsList(
      (movie.languageList ?? const []).map((e) => e.language),
    );
    final description = detailsText(movie.description);
    final rating = movie.ratings;
    return ContentDetailsHero(
      theme: theme,
      backdropUrl: _moviePoster(movie),
      poster: _heroPosterCard(movie),
      posterFlex: 5,
      infoFlex: 6,
      badges: [
        _statusPill(_displayValue(movie.approvalStatus)),
        HeroPill(
          ContentTypeValue.displayLabel(movie.type).toUpperCase(),
          icon: Icons.local_movies_outlined,
        ),
        if (detailsText(movie.ageRating) != null)
          HeroPill(movie.ageRating!.trim(),
              icon: Icons.workspace_premium_outlined),
        if (movie.isFeatured == true)
          const HeroPill('FEATURED', icon: Icons.auto_awesome),
      ],
      title: _displayValue(movie.title),
      subtitle: detailsText(movie.mediaHouseName),
      meta: [
        HeroMeta(detailsText(movie.releaseDate), icon: Icons.event_outlined),
        HeroMeta(detailsText(movie.runtime), icon: Icons.schedule),
        HeroMeta(
          movie.price == null ? null : _formatPrice(movie.price),
          icon: Icons.currency_rupee,
        ),
        HeroMeta('${_compactNum(movie.totalPurchase ?? 0)} Purchases',
            icon: Icons.shopping_cart_outlined),
        HeroMeta(
          rating == null || rating <= 0
              ? null
              : '${rating.toStringAsFixed(1)}'
                  '${(movie.ratingCount ?? 0) > 0 ? ' (${_compactNum(movie.ratingCount)})' : ''}',
          icon: Icons.star_rounded,
        ),
        HeroMeta(
          languageNames.isEmpty ? null : languageNames.join(', '),
          icon: Icons.translate,
        ),
      ],
      genres: movie.genreList ?? const [],
      description: description == null ? null : Text(description),
      actions: _adminActionsRow(context, movie, provider),
    );
  }

  Widget _heroPosterCard(Content movie) {
    final posters = (movie.posterUrlList ?? const [])
        .map((url) => url.trim())
        .where((url) => url.isNotEmpty)
        .toList();
    _schedulePosterAutoSlideConfig(posters.length);

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (posters.isNotEmpty)
            PageView.builder(
              controller: _posterPageController,
              itemCount: posters.length,
              onPageChanged: (index) {
                if (!mounted) return;
                setState(() => _currentPosterIndex = index);
              },
              itemBuilder: (context, index) {
                return Image.network(
                  posters[index],
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _posterFallback(),
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return _posterFallback();
                  },
                );
              },
            )
          else
            _posterFallback(),
          if (posters.length > 1)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.only(top: 18, bottom: 10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.55),
                    ],
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(posters.length, (index) {
                    final isActive = index == _currentPosterIndex;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      height: 6,
                      width: isActive ? 18 : 6,
                      decoration: BoxDecoration(
                        color: isActive ? Colors.white : Colors.white38,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    );
                  }),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tabSelector() {
    final selectedThemeData = Provider.of<ThemeProvider>(context).getTheme;
    final movie = Provider.of<VideoProvider>(context, listen: false).content;
    final normalizedStatus = (movie?.approvalStatus ?? '').toLowerCase();
    final showAgreementTab = movie?.isAggrement != null ||
        normalizedStatus == 'agreement_pending' ||
        normalizedStatus == 'pending';
    final tabs = [
      ('Overview', _overviewTab),
      ('Revenue Breakdown', _revenueTab),
      ('Transactions', _transactionsTab),
      ('Purchased Users', _purchasedUsersTab),
      ('Purchase & Gift Activity', _purchaseGiftTab),
      ('Audience Analytics', _analyticsTab),
      ('Trailers & More', _trailersTab),
      ('User Reviews', _reviewsTab),
      if (showAgreementTab)
        (
          movie?.isAggrement == true ? 'Agreement' : 'Pending Agreement',
          _agreementTab
        ),
    ];

    return _surfaceCard(
      padding: const EdgeInsets.all(8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: tabs.map((entry) {
          final label = entry.$1;
          final index = entry.$2;
          final selected = _selectedTab == index;
          return InkWell(
            borderRadius: BorderRadius.circular(30),
            onTap: () => setState(() => _selectedTab = index),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(30),
                color: selected
                    ? selectedThemeData.primaryColor
                    : Colors.transparent,
                border: Border.all(
                  color: selected
                      ? selectedThemeData.primaryColor
                      : selectedThemeData.canvasColor.withValues(alpha: 0.14),
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: selectedThemeData.primaryColor
                              .withValues(alpha: 0.35),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Text(
                label,
                style: TextStyle(
                  color: selected
                      ? Colors.white
                      : selectedThemeData.canvasColor.withValues(alpha: 0.8),
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _tabContent({
    required Key key,
    required Content movie,
    required VideoProvider provider,
    required ThemeData selectedThemeData,
    required bool isDesktop,
  }) {
    if (_selectedTab == _revenueTab) {
      return KeyedSubtree(
        key: key,
        child: ContentRevenueBreakdownTab(
          movie: movie,
          theme: selectedThemeData,
        ),
      );
    }

    if (_selectedTab == _transactionsTab) {
      final contentId = movie.id ?? widget.movieId;
      return KeyedSubtree(
        key: key,
        child: MovieSalesTable(
          key: ValueKey<String>('transactions:$contentId'),
          contentId: contentId,
          theme: selectedThemeData,
        ),
      );
    }

    if (_selectedTab == _purchasedUsersTab) {
      return KeyedSubtree(
        key: key,
        child: PurchasedUsersTab(
          movie: movie,
          theme: selectedThemeData,
        ),
      );
    }

    if (_selectedTab == _purchaseGiftTab) {
      return KeyedSubtree(
        key: key,
        child: PurchaseGiftActivityTab(
          movie: movie,
          theme: selectedThemeData,
        ),
      );
    }

    if (_selectedTab == _analyticsTab) {
      return KeyedSubtree(
        key: key,
        child: AudienceAnalyticsTab(
          movie: movie,
          theme: selectedThemeData,
        ),
      );
    }

    if (_selectedTab == _trailersTab) {
      return _trailersTabContent(key, movie, provider);
    }

    if (_selectedTab == _reviewsTab) {
      return _reviewsTabContent(key, movie, provider);
    }

    if (_selectedTab == _agreementTab) {
      return KeyedSubtree(
        key: key,
        child: PendingAgreementTab(
          movie: movie,
          theme: selectedThemeData,
        ),
      );
    }

    return _overviewTabContent(
      key: key,
      movie: movie,
      provider: provider,
      selectedThemeData: selectedThemeData,
      isDesktop: isDesktop,
    );
  }

  Widget _overviewTabContent({
    required Key key,
    required Content movie,
    required VideoProvider provider,
    required ThemeData selectedThemeData,
    required bool isDesktop,
  }) {
    final leftColumn = Column(
      children: [
        _surfaceCard(
          child: _isPending(movie, selectedThemeData)
              ? _pendingStatusContainer(movie, selectedThemeData)
              : _analysisContainer(movie, selectedThemeData),
        ),
        const SizedBox(height: 14),
        _surfaceCard(child: _castPanel(movie, provider, selectedThemeData)),
        const SizedBox(height: 14),
        _surfaceCard(child: _censorCertificateCard(movie)),
      ],
    );

    final rightColumn = Column(
      children: [
        /*   _surfaceCard(child: _actionContainer(context, movie, provider)),
        const SizedBox(height: 14), */
        _detailsSection(movie, selectedThemeData),
      ],
    );

    return KeyedSubtree(
      key: key,
      child: isDesktop
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: leftColumn),
                const SizedBox(width: 14),
                Expanded(flex: 7, child: rightColumn),
              ],
            )
          : Column(
              children: [
                rightColumn,
                const SizedBox(height: 14),
                leftColumn,
              ],
            ),
    );
  }

  Widget _trailersTabContent(Key key, Content movie, VideoProvider provider) {
    return KeyedSubtree(
      key: key,
      child: Column(
        children: [
          _surfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DetailsHeading(
                  theme: Provider.of<ThemeProvider>(context).getTheme,
                  title: 'Trailers & Streams',
                  icon: Icons.ondemand_video_outlined,
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final previews = [
                      _mediaPreviewCard(
                        title: 'Movie Trailer',
                        url: movie.trailerUrl,
                      ),
                      _mediaPreviewCard(
                        title: 'Movie Teaser',
                        url: movie.teaserUrl,
                      ),
                    ];
                    if (constraints.maxWidth >= 900) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: previews[0]),
                          const SizedBox(width: 12),
                          Expanded(child: previews[1]),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        previews[0],
                        const SizedBox(height: 12),
                        previews[1],
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          /*  _surfaceCard(child: _actionContainer(context, movie, provider)), */
        ],
      ),
    );
  }

  /// Reviews come from `GET api/content/{contentId}` (getReviewsByContentId,
  /// `data.reviewRating.{ratingAvg, reviews}`) via
  /// [VideoProvider.fetchRatingReviewByContentId].
  Widget _reviewsTabContent(Key key, Content movie, VideoProvider provider) {
    final theme = Provider.of<ThemeProvider>(context).getTheme;
    final reviews = [...provider.ratingReviews]
      ..sort((a, b) => (b.createdAt ?? 0).compareTo(a.createdAt ?? 0));
    final rated = reviews.where((r) => r.rating > 0).toList();
    final average = provider.ratingAvg > 0
        ? provider.ratingAvg
        : (rated.isEmpty
            ? 0.0
            : rated.fold<int>(0, (sum, r) => sum + r.rating) / rated.length);
    final visible = reviews.take(_visibleReviews).toList(growable: false);

    return KeyedSubtree(
      key: key,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DetailsSection(
            theme: theme,
            title: 'User Reviews & Ratings',
            subtitle: 'What viewers say about this title',
            icon: Icons.reviews_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DetailsStatGrid(
                  theme: theme,
                  stats: [
                    DetailsStat(
                      Icons.star_rounded,
                      'Average Rating',
                      average > 0 ? '${average.toStringAsFixed(1)} / 5' : '—',
                    ),
                    DetailsStat(Icons.rate_review_outlined, 'Reviews',
                        '${reviews.length}'),
                    DetailsStat(Icons.how_to_vote_outlined, 'Rating Count',
                        _compactNum(movie.ratingCount)),
                    DetailsStat(Icons.shopping_cart_outlined,
                        'Total Purchases', _compactNum(movie.totalPurchase ?? 0)),
                    DetailsStat(Icons.visibility_outlined, 'Views',
                        _compactNum(movie.views)),
                    DetailsStat(Icons.replay, 'Watch Attempts',
                        _compactNum(movie.fullAttempt ?? movie.numberOfAttempt)),
                  ],
                ),
                if (rated.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _ratingDistribution(theme, rated),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          DetailsSection(
            theme: theme,
            title: 'Reviews',
            subtitle: reviews.isEmpty
                ? null
                : 'Newest first · ${reviews.length} total',
            icon: Icons.forum_outlined,
            child: provider.isLoadingRatingReviews
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: theme.primaryColor),
                    ),
                  )
                : reviews.isEmpty
                    ? Container(
                        key: const Key('reviewsEmpty'),
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            vertical: 28, horizontal: 16),
                        decoration: BoxDecoration(
                          color: theme.canvasColor.withValues(alpha: 0.03),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            Icon(Icons.rate_review_outlined,
                                size: 40,
                                color:
                                    theme.canvasColor.withValues(alpha: 0.35)),
                            const SizedBox(height: 10),
                            Text(
                              'No reviews yet for this content.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color:
                                    theme.canvasColor.withValues(alpha: 0.7),
                              ),
                            ),
                          ],
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ...visible.map((r) => _reviewCard(r)),
                          if (reviews.length > visible.length)
                            Align(
                              child: TextButton.icon(
                                onPressed: () => setState(
                                    () => _visibleReviews += _reviewPageSize),
                                style: TextButton.styleFrom(
                                    foregroundColor: theme.primaryColor),
                                icon: const Icon(Icons.expand_more),
                                label: Text(
                                    'Show more (${reviews.length - visible.length} remaining)'),
                              ),
                            ),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _ratingDistribution(ThemeData theme, List<RatingReviewItem> rated) {
    final counts = List<int>.filled(6, 0);
    for (final r in rated) {
      counts[r.rating.clamp(1, 5)]++;
    }
    return Column(
      children: [
        for (var star = 5; star >= 1; star--)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                SizedBox(
                  width: 34,
                  child: Text('$star ★',
                      style: TextStyle(
                          fontSize: 12,
                          color: theme.canvasColor,
                          fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      minHeight: 8,
                      value: counts[star] / rated.length,
                      color: Colors.amber,
                      backgroundColor:
                          theme.canvasColor.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                SizedBox(
                  width: 40,
                  child: Text('${counts[star]}',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                          fontSize: 12,
                          color: theme.canvasColor.withValues(alpha: 0.7))),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _reviewCard(RatingReviewItem review) {
    final theme = Provider.of<ThemeProvider>(context).getTheme;
    final username = review.username.trim().isEmpty
        ? (review.userId == null ? 'Anonymous' : 'User #${review.userId}')
        : review.username.trim();
    final title = review.title.trim();
    final comment = review.comment.trim();
    final dateLabel = _formatReviewDate(review.createdAt);
    final initial = username.substring(0, 1);
    final rating = review.rating.clamp(0, 5);
    final avatarUrl = review.userProfile.trim();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.canvasColor.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.canvasColor.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: theme.primaryColor.withValues(alpha: 0.18),
                foregroundImage: avatarUrl.startsWith('http')
                    ? NetworkImage(avatarUrl)
                    : null,
                onForegroundImageError:
                    avatarUrl.startsWith('http') ? (_, __) {} : null,
                child: Text(
                  initial.toUpperCase(),
                  style: TextStyle(
                    color: theme.canvasColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      username,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: theme.canvasColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (dateLabel.isNotEmpty)
                      Text(
                        dateLabel,
                        style: TextStyle(
                          color: theme.canvasColor.withValues(alpha: 0.6),
                          fontSize: 11,
                        ),
                      ),
                  ],
                ),
              ),
              Wrap(
                spacing: 1,
                children: List.generate(
                  5,
                  (i) => Icon(
                    i < rating ? Icons.star_rounded : Icons.star_border_rounded,
                    size: 16,
                    color: Colors.amber,
                  ),
                ),
              ),
            ],
          ),
          if (title.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              title,
              style: TextStyle(
                color: theme.canvasColor,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            comment.isEmpty ? 'No written comment.' : comment,
            style: TextStyle(
              color: theme.canvasColor
                  .withValues(alpha: comment.isEmpty ? 0.5 : 0.85),
              fontStyle: comment.isEmpty ? FontStyle.italic : null,
              height: 1.4,
              fontSize: 12.5,
            ),
          ),
        ],
      ),
    );
  }

  String _formatReviewDate(int? createdAt) {
    if (createdAt == null || createdAt <= 0) return '';
    try {
      final dt = DateTime.fromMillisecondsSinceEpoch(createdAt).toLocal();
      return DateFormat('dd MMM yyyy, hh:mm a').format(dt);
    } catch (_) {
      return '';
    }
  }

  Widget _analysisContainer(Content movie, ThemeData selectedThemeData) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DetailsHeading(
          theme: selectedThemeData,
          title: 'Analytics Snapshot',
          icon: Icons.insights_outlined,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _metricChip(
              'Gross Revenue',
              _compactNum(movie.effectiveMediaHouseGrossRevenue),
            ),
            _metricChip(
              'Net Revenue',
              _compactNum(movie.effectiveMediaHouseNetRevenue),
            ),
            _metricChip(
              'Total Purchases',
              _compactNum(movie.totalPurchase ?? 0),
            ),
            _metricChip('Views', _compactNum(movie.views)),
            // `ratingCount` is the number of ratings (was labelled "Likes"),
            // and the attempt counters are watch attempts (was "Comments").
            _metricChip('Rating Count', _compactNum(movie.ratingCount)),
            _metricChip(
              'Watch Attempts',
              _compactNum(movie.fullAttempt ?? movie.numberOfAttempt),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 460,
          child: MovieRevenueGraph(
            title: 'MovieDetailsGraph',
            yAxisLabel: 'sales',
            graphNumber: 0,
            contentId: movie,
            metrics: const ['revenue'],
          ),
        ),
      ],
    );
  }

  Widget _pendingStatusContainer(Content movie, ThemeData selectedThemeData) {
    final reason = (movie.reason ?? '').trim();
    final normalizedStatus = (movie.approvalStatus ?? '').toLowerCase();
    final isAgreementPending = normalizedStatus == 'agreement_pending';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DetailsHeading(
          theme: selectedThemeData,
          title: 'Review Status',
          icon: Icons.hourglass_top_outlined,
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: isAgreementPending
                ? const Color(0xFF7C3AED)
                : const Color(0xFFF5A524),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            isAgreementPending ? 'APPROVED' : 'PENDING',
            style: TextStyle(
              color: isAgreementPending ? Colors.white : Colors.black,
              fontWeight: FontWeight.w800,
              fontSize: 12,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          reason.isEmpty
              ? (isAgreementPending
                  ? 'This content is waiting for signed agreement submission and onboarding charges before admin approval.'
                  : 'This content is pending for approval.')
              : 'Review Note: $reason',
          style: TextStyle(
            color: selectedThemeData.canvasColor.withValues(alpha: 0.75),
            fontSize: 13,
            height: 1.35,
          ),
        ),
      ],
    );
  }

  Widget _castPanel(
      Content movie, VideoProvider provider, ThemeData selectedThemeData) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: DetailsHeading(
                theme: selectedThemeData,
                title: 'Cast And Crew',
                icon: Icons.groups_2_outlined,
              ),
            ),
            ElevatedButton.icon(
              onPressed: () => _showAddCastCrewDialog(context, movie, provider),
              icon: const Icon(Icons.add, size: 16),
              label:
                  const Text('Add Cast & Crew', style: TextStyle(fontSize: 12)),
              style: ElevatedButton.styleFrom(
                backgroundColor: selectedThemeData.primaryColor,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _castList(movie, provider),
      ],
    );
  }

  Widget _adminActionsRow(
    BuildContext context,
    Content movie,
    VideoProvider provider,
  ) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        _actionButton(
          label: 'Play Trailer',
          icon: Icons.play_circle_fill,
          color: const Color(0xFFD81F26),
          onTap: () {
            provider.setValu(movie);
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => TrailerPage(
                  trailerUrl: movie.trailerUrl ?? '',
                  showBackButton: true,
                ),
              ),
            );
          },
        ),
        if ((movie.teaserUrl ?? '').trim().isNotEmpty)
          _actionButton(
            label: 'Play Teaser',
            icon: Icons.play_circle_outline,
            color: const Color(0xFFE65100),
            onTap: () {
              provider.setValu(movie);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => TrailerPage(
                    trailerUrl: movie.teaserUrl!,
                    showBackButton: true,
                  ),
                ),
              );
            },
          ),
        _actionButton(
          label: 'Watch Movie',
          icon: Icons.movie_filter,
          color: const Color(0xFF125B50),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => SecureContentPage(
                  contentId: (movie.id ?? widget.movieId).toString(),
                  contentUrl: movie.contentUrl ?? '',
                  contentType: secureContentType(movie.type),
                ),
              ),
            );
          },
        ),
        _actionButton(
          label: ContentTypeValue.isShortFilm(movie.type)
              ? 'Edit Short Film'
              : 'Edit Movie',
          icon: Icons.edit,
          color: const Color(0xFF1D4ED8),
          onTap: () async {
            provider.setValu(movie);
            final updated = await Navigator.push<bool>(
              context,
              MaterialPageRoute(
                builder: (context) => EditVideoMovie(movie: movie),
              ),
            );
            if (updated == true && mounted) {
              await _fetchData();
            }
          },
        ),
        _actionButton(
          label: 'Delete',
          icon: Icons.delete_outline,
          color: const Color(0xFF8B1E1E),
          onTap: () => _confirmDelete(movie),
        ),
      ],
    );
  }

  Widget _actionButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    final selectedThemeData = Provider.of<ThemeProvider>(context).getTheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 17),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailsSection(Content movie, ThemeData selectedThemeData) {
    final theme = selectedThemeData;
    final languageNames = detailsList(
      (movie.languageList ?? const []).map((e) => e.language),
    );
    final directors = detailsList(movie.directorList);
    final cast = detailsList(movie.castList);
    String? money(dynamic v) => v == null ? null : _formatPrice(v);
    String? percent(dynamic v) {
      final t = detailsText(v);
      return t == null ? null : '$t%';
    }

    final isShortFilm = ContentTypeValue.isShortFilm(movie.type);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _statusInfoBanner(movie),
        DetailsSection(
          theme: theme,
          title: isShortFilm ? 'Short Film Details' : 'Movie Details',
          icon: Icons.info_outline,
          child: DetailsInfoGrid(
            theme: theme,
            fields: [
              DetailsField('Title', detailsText(movie.title),
                  icon: Icons.title),
              DetailsField(
                  'Content Type', ContentTypeValue.displayLabel(movie.type),
                  icon: Icons.local_movies_outlined),
              DetailsField('Approval Status', detailsText(movie.approvalStatus),
                  icon: Icons.verified_user_outlined),
              DetailsField('Release Date', detailsText(movie.releaseDate),
                  icon: Icons.event_outlined),
              DetailsField('Runtime', detailsText(movie.runtime),
                  icon: Icons.schedule),
              DetailsField('Age Rating', detailsText(movie.ageRating),
                  icon: Icons.workspace_premium_outlined),
              DetailsField(
                'Rating',
                movie.ratings == null ? null : '${movie.ratings} *',
                icon: Icons.star_outline,
              ),
              DetailsField('Rating Count', detailsText(movie.ratingCount),
                  icon: Icons.reviews_outlined),
              DetailsField(
                  'Production House', detailsText(movie.mediaHouseName),
                  icon: Icons.business_outlined),
              DetailsField('Edit Request Reason', detailsText(movie.reason),
                  icon: Icons.edit_note_outlined),
            ],
          ),
        ),
        const SizedBox(height: 14),
        DetailsSection(
          theme: theme,
          title: 'Genres, Languages & Formats',
          icon: Icons.translate,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DetailsChipGroup(
                  theme: theme,
                  label: 'Genres',
                  values: movie.genreList ?? const [],
                  icon: Icons.category_outlined),
              DetailsChipGroup(
                  theme: theme,
                  label: 'Languages',
                  values: languageNames,
                  icon: Icons.translate),
              DetailsChipGroup(
                  theme: theme,
                  label: 'Audio Formats',
                  values: movie.audioFormatList ?? const [],
                  icon: Icons.graphic_eq),
              DetailsChipGroup(
                  theme: theme,
                  label: 'Subtitles',
                  values: movie.subtitleLanguageList ?? const [],
                  icon: Icons.subtitles_outlined),
              if (detailsList(movie.genreList).isEmpty &&
                  languageNames.isEmpty &&
                  detailsList(movie.audioFormatList).isEmpty &&
                  detailsList(movie.subtitleLanguageList).isEmpty)
                Text(
                  'No genres, languages or formats added yet.',
                  style: TextStyle(
                      color: theme.canvasColor.withValues(alpha: 0.6)),
                ),
            ],
          ),
        ),
        if (directors.isNotEmpty || cast.isNotEmpty) ...[
          const SizedBox(height: 14),
          DetailsSection(
            theme: theme,
            title: 'Directors & Cast',
            icon: Icons.movie_creation_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DetailsChipGroup(
                    theme: theme,
                    label: directors.length > 1 ? 'Directors' : 'Director',
                    values: directors,
                    icon: Icons.videocam_outlined),
                DetailsChipGroup(
                    theme: theme,
                    label: 'Cast',
                    values: cast,
                    icon: Icons.person_outline),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        DetailsSection(
          theme: theme,
          title: 'Pricing & Access',
          icon: Icons.sell_outlined,
          child: DetailsInfoGrid(
            theme: theme,
            fields: [
              DetailsField('Price', money(movie.price),
                  icon: Icons.currency_rupee),
              DetailsField('Rental Duration', detailsText(movie.rentlDuration),
                  icon: Icons.timelapse),
              DetailsField(
                  'Total Purchases', _compactNum(movie.totalPurchase ?? 0),
                  icon: Icons.shopping_cart_outlined),
              DetailsField('Total Revenue', money(movie.totalRevenue),
                  icon: Icons.account_balance_wallet_outlined),
              DetailsField(
                  'No. of Attempts', detailsText(movie.numberOfAttempt),
                  icon: Icons.replay),
              DetailsField('Full Attempts', detailsText(movie.fullAttempt),
                  icon: Icons.repeat),
              DetailsField('Paid', detailsBool(movie.isPaid),
                  icon: Icons.paid_outlined),
              DetailsField('Downloadable', detailsBool(movie.isDownloadable),
                  icon: Icons.download_outlined),
              DetailsField('Featured', detailsBool(movie.isFeatured),
                  icon: Icons.auto_awesome_outlined),
              DetailsField('Active', detailsBool(movie.active),
                  icon: Icons.toggle_on_outlined),
            ],
          ),
        ),
        const SizedBox(height: 14),
        DetailsSection(
          theme: theme,
          title: 'Revenue Share & Registration',
          icon: Icons.pie_chart_outline,
          child: DetailsInfoGrid(
            theme: theme,
            emptyText: 'No revenue share or registration details yet.',
            fields: [
              DetailsField(
                  'Platform Percentage', percent(movie.adminIncentivePecentage),
                  icon: Icons.account_balance_outlined),
              DetailsField('MediaHouse Percentage',
                  percent(movie.mediaHouseIncentivePecentage),
                  icon: Icons.business_center_outlined),
              DetailsField(
                  'Media House Revenue', money(movie.mediaHouseRevenue),
                  icon: Icons.payments_outlined),
              DetailsField('Media House Gross Revenue',
                  money(movie.mediaHouseGrossRevenue),
                  icon: Icons.trending_up),
              DetailsField(
                  'Media House Net Revenue', money(movie.mediaHouseNetRevenue),
                  icon: Icons.savings_outlined),
              DetailsField('Registration Fee Paid',
                  detailsBool(movie.registrationFeePaid),
                  icon: Icons.receipt_long_outlined),
              DetailsField('Registration Fee Details',
                  detailsText(movie.registrationFeeDetails),
                  icon: Icons.description_outlined),
              DetailsField('Agreement Signed', detailsBool(movie.isAggrement),
                  icon: Icons.handshake_outlined),
            ],
          ),
        ),
        if (detailsList(movie.availability?.regions).isNotEmpty ||
            detailsList(movie.availability?.platforms).isNotEmpty) ...[
          const SizedBox(height: 14),
          DetailsSection(
            theme: theme,
            title: 'Availability',
            icon: Icons.public,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DetailsChipGroup(
                    theme: theme,
                    label: 'Regions',
                    values: movie.availability?.regions ?? const [],
                    icon: Icons.place_outlined),
                DetailsChipGroup(
                    theme: theme,
                    label: 'Platforms',
                    values: movie.availability?.platforms ?? const [],
                    icon: Icons.devices_outlined),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        DetailsSection(
          theme: theme,
          title: 'Record',
          icon: Icons.history,
          child: DetailsInfoGrid(
            theme: theme,
            fields: [
              DetailsField('Content ID', detailsText(movie.id),
                  icon: Icons.tag),
              DetailsField(
                  'Production House ID', detailsText(movie.mediaHouseId),
                  icon: Icons.badge_outlined),
              DetailsField('Uploaded On',
                  detailsText(_formatEpoch(movie.uploadDateTime)),
                  icon: Icons.cloud_upload_outlined),
              DetailsField('Approved On',
                  detailsText(_formatEpoch(movie.approvedDateTime)),
                  icon: Icons.task_alt),
              DetailsField('Views', detailsText(movie.views),
                  icon: Icons.visibility_outlined),
            ],
          ),
        ),
      ],
    );
  }

  Widget _statusInfoBanner(Content movie) {
    final status = (movie.approvalStatus ?? '').toLowerCase();
    final reason = (movie.reason ?? '').trim();
    if (status != 'pending' && status != 'rejected') {
      return const SizedBox();
    }

    final isRejected = status == 'rejected';
    final title = isRejected ? 'Rejected' : 'Pending Approval';
    final notePrefix = isRejected ? 'Reason For Rejection' : 'Review Note';

    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color:
            (isRejected ? Colors.red : Colors.orange).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        reason.isEmpty ? title : '$title\n$notePrefix : $reason',
        style: TextStyle(
          color: isRejected ? Colors.redAccent : Colors.orangeAccent,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _censorCertificateCard(Content movie) {
    final certUrl = movie.sensorCertificate;
    final selectedThemeData = Provider.of<ThemeProvider>(context).getTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DetailsHeading(
          theme: selectedThemeData,
          title: 'Censor Certificate',
          icon: Icons.verified_outlined,
        ),
        const SizedBox(height: 10),
        if (certUrl != null && certUrl.trim().isNotEmpty)
          GestureDetector(
            onTap: () {
              showDialog(
                context: context,
                builder: (_) => Dialog(
                  backgroundColor: Colors.black,
                  child: InteractiveViewer(
                    child: Image.network(
                      certUrl,
                      errorBuilder: (_, __, ___) => const Padding(
                        padding: EdgeInsets.all(32),
                        child: Text(
                          'Certificate unavailable',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(
                certUrl,
                height: 180,
                width: double.infinity,
                fit: BoxFit.cover,
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  return Container(
                    height: 180,
                    alignment: Alignment.center,
                    child: const CircularProgressIndicator(),
                  );
                },
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    height: 180,
                    alignment: Alignment.center,
                    child: Text(
                      'Image not available',
                      style: TextStyle(color: selectedThemeData.canvasColor),
                    ),
                  );
                },
              ),
            ),
          )
        else
          Container(
            height: 140,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selectedThemeData.cardColor,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Certificate not available',
              style: TextStyle(color: selectedThemeData.canvasColor),
            ),
          ),
      ],
    );
  }

  Widget _mediaPreviewCard({
    required String title,
    required String? url,
  }) {
    final selectedThemeData = Provider.of<ThemeProvider>(context).getTheme;
    final mediaUrl = url?.trim() ?? '';
    if (mediaUrl.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selectedThemeData.cardColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                color: selectedThemeData.canvasColor,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 96,
              child: Center(
                child: Text(
                  '$title not available',
                  style: TextStyle(
                    color:
                        selectedThemeData.canvasColor.withValues(alpha: 0.65),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: selectedThemeData.canvasColor,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 320,
            width: double.infinity,
            child: TrailerPage(trailerUrl: mediaUrl),
          ),
        ],
      ),
    );
  }

  Widget _castList(Content movie, VideoProvider provider) {
    final selectedThemeData = Provider.of<ThemeProvider>(context).getTheme;
    final apiCast = provider.contentCastList;
    if (apiCast.isNotEmpty) {
      return SizedBox(
        height: 125,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: apiCast.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (context, index) {
            final item = apiCast[index];
            final name =
                (item['name'] ?? item['castName'] ?? '').toString().trim();
            final role =
                (item['role'] ?? item['castRole'] ?? '').toString().trim();
            final image =
                (item['image'] ?? item['imageUrl'] ?? item['castImage'] ?? '')
                    .toString()
                    .trim();
            return SizedBox(
              width: 84,
              child: Column(
                children: [
                  Stack(
                    children: [
                      CircleAvatar(
                        radius: 30,
                        backgroundColor: _avatarColor(index),
                        // Photo in front; the initials underneath show when
                        // there is no photo or it fails to load.
                        foregroundImage:
                            image.isNotEmpty ? NetworkImage(image) : null,
                        onForegroundImageError:
                            image.isNotEmpty ? (_, __) {} : null,
                        child: Text(
                          _initials(name),
                          // White on the coloured avatar in both themes
                          // (cardColor was invisible in dark mode).
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: InkWell(
                          key: Key('castEditButton:$index'),
                          onTap: () => _showEditCastCrewDialog(
                              context, item, movie, provider),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: selectedThemeData.primaryColor,
                              shape: BoxShape.circle,
                              border:
                                  Border.all(color: Colors.white, width: 1.5),
                            ),
                            child: const Icon(
                              Icons.edit,
                              size: 12,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    name.isEmpty ? 'N/A' : name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: selectedThemeData.canvasColor, fontSize: 11),
                  ),
                  Text(
                    role.isEmpty ? '-' : role,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: selectedThemeData.canvasColor, fontSize: 10),
                  ),
                ],
              ),
            );
          },
        ),
      );
    }

    final cast =
        (movie.castList ?? []).where((e) => e.trim().isNotEmpty).toList();
    if (cast.isEmpty) {
      return Text('N/A',
          style: TextStyle(
              color: selectedThemeData.canvasColor.withValues(alpha: 0.7)));
    }

    return SizedBox(
      height: 115,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: cast.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final name = cast[index];
          final fallbackItem = {
            'castId': 0,
            'contentId': widget.movieId,
            'name': name,
            'role': '',
            'description': '',
            'image': '',
          };
          return SizedBox(
            width: 76,
            child: Column(
              children: [
                Stack(
                  children: [
                    CircleAvatar(
                      radius: 30,
                      backgroundColor: _avatarColor(index),
                      child: Text(
                        _initials(name),
                        style: TextStyle(
                          color: selectedThemeData.canvasColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: InkWell(
                        key: Key('castEditButton:legacy:$index'),
                        onTap: () => _showEditCastCrewDialog(
                            context, fallbackItem, movie, provider),
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: selectedThemeData.primaryColor,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                          child: const Icon(
                            Icons.edit,
                            size: 12,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: selectedThemeData.canvasColor, fontSize: 11),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showAddCastCrewDialog(
    BuildContext pageContext,
    Content movie,
    VideoProvider provider,
  ) {
    final selectedThemeData =
        Provider.of<ThemeProvider>(context, listen: false).getTheme;
    final nameController = TextEditingController();
    final roleController = TextEditingController();
    final descriptionController = TextEditingController();

    PlatformFile? selectedImageFile;
    String uploadedImageUrl = '';
    bool isUploadingImage = false;
    bool isSaving = false;

    showDialog(
      context: pageContext,
      barrierDismissible: !isSaving,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> pickImage() async {
              try {
                final result = await FilePicker.platform.pickFiles(
                  type: FileType.custom,
                  allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
                  withData: true,
                );
                if (result != null && result.files.isNotEmpty) {
                  setDialogState(() {
                    selectedImageFile = result.files.single;
                    isUploadingImage = true;
                  });
                  final url =
                      await provider.uploadSingleImageFile(selectedImageFile!);
                  setDialogState(() {
                    if (url != null && url.isNotEmpty) {
                      uploadedImageUrl = url;
                    }
                    isUploadingImage = false;
                  });
                }
              } catch (e) {
                setDialogState(() {
                  isUploadingImage = false;
                });
                CustomToast.show(dialogContext, 'Failed to pick image: $e',
                    isSuccess: false);
              }
            }

            Future<void> onAddPressed() async {
              final name = nameController.text.trim();
              final role = roleController.text.trim();
              if (name.isEmpty || role.isEmpty) {
                CustomToast.show(dialogContext, 'Please enter name and role.',
                    isSuccess: false);
                return;
              }

              setDialogState(() {
                isSaving = true;
              });

              if (selectedImageFile != null && uploadedImageUrl.isEmpty) {
                final url =
                    await provider.uploadSingleImageFile(selectedImageFile!);
                if (url != null && url.isNotEmpty) {
                  uploadedImageUrl = url;
                }
              }

              final success = await provider.addDirectCastMember(
                dialogContext,
                contentId: widget.movieId,
                name: name,
                role: role,
                description: descriptionController.text.trim(),
                image: uploadedImageUrl,
              );

              if (success) {
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
                await _fetchData();
              } else {
                setDialogState(() {
                  isSaving = false;
                });
              }
            }

            return Dialog(
              backgroundColor: selectedThemeData.cardColor,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              child: Container(
                width: 420,
                padding: const EdgeInsets.all(20),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Add Cast & Crew',
                            style: TextStyle(
                              color: selectedThemeData.primaryColor,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          IconButton(
                            icon: Icon(Icons.close,
                                color: selectedThemeData.canvasColor),
                            onPressed: isSaving
                                ? null
                                : () => Navigator.of(dialogContext).pop(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Center(
                        child: Stack(
                          children: [
                            CircleAvatar(
                              radius: 40,
                              backgroundColor: selectedThemeData.primaryColor
                                  .withOpacity(0.15),
                              backgroundImage: uploadedImageUrl.isNotEmpty
                                  ? NetworkImage(uploadedImageUrl)
                                  : (selectedImageFile != null &&
                                          selectedImageFile!.bytes != null
                                      ? MemoryImage(selectedImageFile!.bytes!)
                                      : null) as ImageProvider?,
                              child: isUploadingImage
                                  ? const CircularProgressIndicator(
                                      strokeWidth: 2)
                                  : (uploadedImageUrl.isEmpty &&
                                          selectedImageFile == null
                                      ? Icon(Icons.person,
                                          size: 40,
                                          color: selectedThemeData.primaryColor)
                                      : null),
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: InkWell(
                                onTap: (isSaving || isUploadingImage)
                                    ? null
                                    : pickImage,
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: selectedThemeData.primaryColor,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                        color: Colors.white, width: 2),
                                  ),
                                  child: const Icon(Icons.camera_alt,
                                      size: 14, color: Colors.white),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      TextField(
                        controller: nameController,
                        enabled: !isSaving,
                        style: TextStyle(color: selectedThemeData.canvasColor),
                        decoration: InputDecoration(
                          labelText: 'Name *',
                          labelStyle: TextStyle(
                              color: selectedThemeData.canvasColor
                                  .withOpacity(0.7)),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: roleController,
                        enabled: !isSaving,
                        style: TextStyle(color: selectedThemeData.canvasColor),
                        decoration: InputDecoration(
                          labelText: 'Role / Designation *',
                          labelStyle: TextStyle(
                              color: selectedThemeData.canvasColor
                                  .withOpacity(0.7)),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: descriptionController,
                        enabled: !isSaving,
                        maxLines: 2,
                        style: TextStyle(color: selectedThemeData.canvasColor),
                        decoration: InputDecoration(
                          labelText: 'Description (Optional)',
                          labelStyle: TextStyle(
                              color: selectedThemeData.canvasColor
                                  .withOpacity(0.7)),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: isSaving
                                ? null
                                : () => Navigator.of(dialogContext).pop(),
                            child: Text('Cancel',
                                style: TextStyle(
                                    color: selectedThemeData.canvasColor)),
                          ),
                          const SizedBox(width: 12),
                          ElevatedButton(
                            onPressed: (isSaving || isUploadingImage)
                                ? null
                                : onAddPressed,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: selectedThemeData.primaryColor,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 20, vertical: 12),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8)),
                            ),
                            child: isSaving
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: Colors.white),
                                  )
                                : const Text('Add'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showEditCastCrewDialog(
    BuildContext pageContext,
    Map<String, dynamic> item,
    Content movie,
    VideoProvider provider,
  ) async {
    final saved = await showCastCrewEditDialog(
      pageContext,
      item: item,
      provider: provider,
      fallbackContentId: widget.movieId,
    );
    if (saved != null && mounted) await _fetchData();
  }

  Widget _surfaceCard({Widget? child, EdgeInsets? padding}) {
    final selectedThemeData = Provider.of<ThemeProvider>(context).getTheme;
    return DetailsSurface(
      theme: selectedThemeData,
      padding: padding ?? const EdgeInsets.all(18),
      child: child ?? const SizedBox.shrink(),
    );
  }

  Widget _staggeredSection({required int index, required Widget child}) {
    final start = math.min(0.16 * index, 0.68);
    final animation = CurvedAnimation(
      parent: _fadeAnimation,
      curve: Interval(start, 1, curve: Curves.easeOutCubic),
    );
    final slide = Tween<Offset>(
      begin: const Offset(0, 0.05),
      end: Offset.zero,
    ).animate(animation);

    return FadeTransition(
      opacity: animation,
      child: SlideTransition(position: slide, child: child),
    );
  }

  Widget _statusPill(String label) {
    final normalized = label.toLowerCase();
    final isPending = normalized == 'pending';
    final isRejected = normalized == 'rejected';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isPending
            ? const Color(0xFFF5A524)
            : (isRejected ? const Color(0xFF8B1E1E) : const Color(0xFF1F9D55)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          color: isPending ? Colors.black : Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 11,
        ),
      ),
    );
  }

  Widget _metricChip(String label, String value) {
    final selectedThemeData = Provider.of<ThemeProvider>(context).getTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
      decoration: BoxDecoration(
        color: selectedThemeData.splashColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: RichText(
        text: TextSpan(
          children: [
            TextSpan(
              text: '$label: ',
              style: TextStyle(
                color: selectedThemeData.canvasColor,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
            TextSpan(
              text: value,
              style: TextStyle(
                color: selectedThemeData.primaryColor,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _posterFallback() {
    final selectedThemeData = Provider.of<ThemeProvider>(context).getTheme;
    return Container(
      color: selectedThemeData.cardColor,
      alignment: Alignment.center,
      child: Icon(
        Icons.movie_creation_outlined,
        color: selectedThemeData.canvasColor.withValues(alpha: 0.38),
        size: 52,
      ),
    );
  }

  void _confirmDelete(Content movie) {
    final theme = Provider.of<ThemeProvider>(context, listen: false).getTheme;
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: theme.cardColor,
        title: Text('Do you want to delete ${movie.title}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Provider.of<VideoProvider>(context, listen: false)
                  .deleteVideo(movie.id!, context);
              Navigator.pop(dialogContext);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  bool _isPending(Content movie, ThemeData selectedThemeData) =>
      (movie.approvalStatus ?? '').toLowerCase() == 'pending' ||
      (movie.approvalStatus ?? '').toLowerCase() == 'agreement_pending';

  String _moviePoster(Content movie) {
    final list = movie.posterUrlList ?? const [];
    for (final url in list) {
      if (url.trim().isNotEmpty) return url.trim();
    }
    return '';
  }

  String _displayValue(dynamic value) {
    if (value == null) return 'N/A';
    final text = value.toString().trim();
    if (text.isEmpty || text.toLowerCase() == 'null') return 'N/A';
    return text;
  }

  String _formatPrice(dynamic price) {
    if (price == null) return 'N/A';
    return formatCurrency(price, symbol: 'Rs ');
  }

  String _formatEpoch(int? epoch) {
    if (epoch == null || epoch <= 0) return 'N/A';
    final isMilliseconds = epoch > 9999999999;
    final date = DateTime.fromMillisecondsSinceEpoch(
      isMilliseconds ? epoch : epoch * 1000,
    );
    final dd = date.day.toString().padLeft(2, '0');
    final mm = date.month.toString().padLeft(2, '0');
    final yyyy = date.year.toString();
    final hh = date.hour.toString().padLeft(2, '0');
    final min = date.minute.toString().padLeft(2, '0');
    return '$dd-$mm-$yyyy $hh:$min';
  }

  String _compactNum(dynamic value) {
    if (value == null) return '0';
    final n = double.tryParse(value.toString()) ?? 0;
    if (n >= 1000000000) return '${(n / 1000000000).toStringAsFixed(1)}B';
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    if (n % 1 == 0) return n.toInt().toString();
    return n.toStringAsFixed(1);
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty);
    final list = parts.toList();
    if (list.isEmpty) return 'NA';
    if (list.length == 1) return list.first.substring(0, 1).toUpperCase();
    return (list.first.substring(0, 1) + list.last.substring(0, 1))
        .toUpperCase();
  }

  Color _avatarColor(int index) {
    const palette = [
      Color(0xFF315C8A),
      Color(0xFF7B4B94),
      Color(0xFF5A7D3F),
      Color(0xFF8A5A31),
      Color(0xFF2F7C7B),
    ];
    return palette[index % palette.length];
  }

  Widget _darkOverlay() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: 0.52),
            Colors.black.withValues(alpha: 0.9),
          ],
        ),
      ),
    );
  }
}
