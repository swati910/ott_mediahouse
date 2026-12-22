import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:media_house/app/ui/pages/DisplayTrailer.dart';
import 'package:media_house/app/ui/pages/secure_content_page.dart';
import 'package:media_house/app/ui/pages/sereis/components/season_details.dart';
import 'package:media_house/data/models/response/series_detail_response.dart';
import 'package:media_house/data/models/response/signed_playback.dart';
import 'package:media_house/domain/entities/content.dart';
import 'package:provider/provider.dart';
import '../../../../core/utils/currency_formatter.dart';

import '../../../../../device/utils/ResponsiveWidget.dart';
import '../../../../provider/series_provider.dart';
import '../../../../provider/themeProvider.dart';
import '../../../../provider/videoProvider.dart';
import '../../editMovie.dart';
import '../../movie details page/component/movieRevenueGraph.dart';
import '../../movie details page/component/actionButtonWidget.dart';
import 'create_season_page.dart';
import 'edit_episode_dialog.dart';
import '../../../../core/analytics/series_buyers_service.dart';
import '../../../../core/content/content_type.dart';
import '../../../widget/content_details_kit.dart';
import 'series_buyers_section.dart';

class SeriesDetailsPage extends StatefulWidget {
  final int seriesId;
  final Content content;
  final SeriesBuyersService? buyersService;

  const SeriesDetailsPage({
    super.key,
    required this.seriesId,
    required this.content,
    this.buyersService,
  });

  @override
  State<SeriesDetailsPage> createState() => _SeriesDetailsPageState();
}

class _SeriesDetailsPageState extends State<SeriesDetailsPage> {
  int selectedSeasonIndex = 0;
  int _posterIndex = 0;
  bool _showFullDescription = false;
  final PageController _posterController = PageController();
  final SeriesBuyersController _buyersController = SeriesBuyersController();
  final GlobalKey _buyersSectionKey = GlobalKey();

  void _scrollToBuyers() {
    final ctx = _buyersSectionKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }
  }

  String get _seriesLanguage {
    final languageList = widget.content.languageList ?? const [];
    final language =
        languageList.isEmpty ? '' : (languageList.first.language ?? '').trim();
    return language.isEmpty ? 'NA' : language;
  }

  @override
  void initState() {
    super.initState();
    // loadSeries notifies listeners right away; doing that while the tree
    // is building throws, so start after the first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Provider.of<SeriesProvider>(context, listen: false)
          .loadSeries(widget.seriesId);
    });
  }

  @override
  void dispose() {
    _posterController.dispose();
    _buyersController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Provider.of<ThemeProvider>(context).getTheme;
    final isDesktop = ResponsiveWidget.isDesktop(context);

    return Consumer<SeriesProvider>(
      builder: (context, provider, _) {
        if (provider.loading) {
          return Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            body: _loadingSkeleton(theme),
          );
        }

        final data = provider.data;
        if (data == null) {
          return Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            body: Center(
              child: Text(
                provider.error ?? "No data",
                style: TextStyle(color: theme.canvasColor),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        final series = data.series;
        final seasons = [...data.seasons]..sort(
            (a, b) => (a.season.seasonNumber ?? 0).compareTo(
              b.season.seasonNumber ?? 0,
            ),
          );
        if (seasons.isNotEmpty && selectedSeasonIndex >= seasons.length) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            setState(() => selectedSeasonIndex = seasons.length - 1);
          });
        }
        final safeIndex = selectedSeasonIndex.clamp(
          0,
          seasons.isEmpty ? 0 : seasons.length - 1,
        );
        final currentSeason = seasons.isEmpty ? null : seasons[safeIndex];
        final contentId = widget.content.id;
        final currentSeasonId = currentSeason?.season.id;
        if (contentId != null && contentId > 0 && currentSeasonId != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            Provider.of<SeriesProvider>(context, listen: false)
                .ensureCastCrewLoaded(
              contentId: contentId,
              seasonId: currentSeasonId,
            );
          });
        } else if (contentId != null && contentId > 0 && seasons.isEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            Provider.of<SeriesProvider>(context, listen: false)
                .ensureCastCrewLoadedByContent(
              contentId: contentId,
            );
          });
        }

        return Scaffold(
          backgroundColor: theme.scaffoldBackgroundColor,
          appBar: AppBar(
            backgroundColor: theme.primaryColor,
            elevation: 0,
            centerTitle: true,
            title: Text(
              series.title,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          body: SafeArea(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    theme.scaffoldBackgroundColor,
                    theme.cardColor.withValues(alpha: 0.2),
                    theme.scaffoldBackgroundColor,
                  ],
                ),
              ),
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: isDesktop ? 24 : 14,
                  vertical: 14,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1360),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 280),
                          child: isDesktop
                              ? _topDesktopLayout(theme, series, seasons,
                                  currentSeason, provider)
                              : _topMobileLayout(
                                  theme,
                                  series,
                                  seasons,
                                  currentSeason,
                                  provider,
                                ),
                        ),
                        const SizedBox(height: 18),
                        _seasonSection(theme, seasons),
                        const SizedBox(height: 18),
                        _episodeSection(theme, currentSeason),
                        const SizedBox(height: 18),
                        KeyedSubtree(
                          key: _buyersSectionKey,
                          child: SeriesBuyersSection(
                            seriesId: widget.seriesId,
                            contentId: widget.content.id,
                            seasons: seasons,
                            controller: _buyersController,
                            service: widget.buyersService,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _topDesktopLayout(
    ThemeData theme,
    Series series,
    List<SeasonBundle> seasons,
    SeasonBundle? currentSeason,
    SeriesProvider provider,
  ) {
    return _seriesTop(theme, series, seasons, provider,
        key: const ValueKey('series-top-desktop'));
  }

  Widget _topMobileLayout(
    ThemeData theme,
    Series series,
    List<SeasonBundle> seasons,
    SeasonBundle? currentSeason,
    SeriesProvider provider,
  ) {
    return _seriesTop(theme, series, seasons, provider,
        key: const ValueKey('series-top-mobile'));
  }

  Widget _seriesTop(
    ThemeData theme,
    Series series,
    List<SeasonBundle> seasons,
    SeriesProvider provider, {
    Key? key,
  }) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _seriesHero(theme, series, seasons),
        const SizedBox(height: 16),
        _castCrewSection(theme, series, provider),
        const SizedBox(height: 16),
        _seriesInfoSection(theme, series, seasons),
        const SizedBox(height: 16),
        DetailsSection(
          theme: theme,
          title: "Performance",
          icon: Icons.insights_outlined,
          child: _analyticsSection(theme, series, seasons),
        ),
      ],
    );
  }

  Widget _seriesHero(
    ThemeData theme,
    Series series,
    List<SeasonBundle> seasons,
  ) {
    final content = widget.content;
    final languages = detailsList(
      (content.languageList ?? const []).map((e) => e.language),
    );
    final episodeCount = seasons.fold<int>(0, (n, s) => n + s.episodes.length);
    final description = detailsText(series.description);
    final typeLabel = ContentTypeValue.displayLabel(
      detailsText(series.type) ?? content.type,
    );
    return ContentDetailsHero(
      theme: theme,
      backdropUrl:
          series.posterUrlList.isEmpty ? null : series.posterUrlList.first,
      poster: _seriesPosterSlider(theme, series),
      posterFlex: 3,
      infoFlex: 7,
      narrowPosterMaxWidth: 300,
      badges: [
        if (detailsText(content.approvalStatus) != null)
          HeroPill(content.approvalStatus!.trim().toUpperCase(),
              icon: Icons.verified_user_outlined),
        HeroPill(typeLabel.toUpperCase(), icon: Icons.live_tv_outlined),
        if (detailsText(series.ageRating) != null)
          HeroPill(series.ageRating!.trim(),
              icon: Icons.workspace_premium_outlined),
      ],
      title: series.title,
      subtitle: detailsText(content.mediaHouseName),
      meta: [
        HeroMeta("Rent ${_formatPrice(series.price)}",
            icon: Icons.currency_rupee),
        HeroMeta(
          languages.isEmpty ? null : languages.join(', '),
          icon: Icons.translate,
        ),
        HeroMeta(
          series.ratings > 0
              ? "${series.ratings.toStringAsFixed(1)}"
                  "${series.ratingCount > 0 ? ' (${series.ratingCount})' : ''}"
              : null,
          icon: Icons.star_rounded,
        ),
        HeroMeta(
          seasons.isEmpty
              ? null
              : "${seasons.length} Season${seasons.length == 1 ? '' : 's'}"
                  " • $episodeCount Episode${episodeCount == 1 ? '' : 's'}",
          icon: Icons.video_library_outlined,
        ),
        HeroMeta(detailsText(content.releaseDate), icon: Icons.event_outlined),
      ],
      genres: series.genreList,
      description: description == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  description,
                  maxLines: _showFullDescription ? null : 4,
                  overflow: _showFullDescription
                      ? TextOverflow.visible
                      : TextOverflow.ellipsis,
                ),
                if (description.length > 150)
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.zero,
                    ),
                    onPressed: () {
                      setState(
                          () => _showFullDescription = !_showFullDescription);
                    },
                    child:
                        Text(_showFullDescription ? "Show less" : "Read more"),
                  ),
              ],
            ),
      actions: _seriesActions(theme, series),
    );
  }

  Widget _seriesPosterSlider(ThemeData theme, Series series) {
    final posters = series.posterUrlList;
    return AspectRatio(
      aspectRatio: 2 / 3,
      child: Stack(
        fit: StackFit.expand,
        children: [
          posters.isEmpty
              ? _posterFallback(theme)
              : PageView.builder(
                  controller: _posterController,
                  itemCount: posters.length,
                  onPageChanged: (index) {
                    if (!mounted) return;
                    setState(() => _posterIndex = index);
                  },
                  itemBuilder: (_, i) {
                    return Image.network(
                      posters[i],
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _posterFallback(theme),
                    );
                  },
                ),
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
                    final isActive = _posterIndex == index;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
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

  /// The series' existing actions (same handlers as before), laid out as a
  /// responsive button row inside the hero.
  Widget _seriesActions(ThemeData theme, Series series) {
    Widget sized(Widget child) => SizedBox(width: 190, child: child);
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        sized(_dashboardButton(
          theme,
          label: "Rent ${_formatPrice(series.price)}",
          icon: Icons.currency_rupee,
          backgroundColor: theme.primaryColor,
          onTap: () {
            showDialog(
              context: context,
              builder: (_) => _buildConfirmationBox(context, series),
            );
          },
        )),
        if (series.trailerURL.trim().isNotEmpty)
          sized(_dashboardButton(
            theme,
            label: "Watch Trailer",
            icon: Icons.play_circle_fill,
            backgroundColor: const Color(0xFF0F4C81),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => TrailerPage(
                    trailerUrl: series.trailerURL,
                    showBackButton: true,
                  ),
                ),
              );
            },
          )),
        if (series.teaserURL.trim().isNotEmpty)
          sized(_dashboardButton(
            theme,
            label: "Watch Teaser",
            icon: Icons.play_circle_outline,
            backgroundColor: const Color(0xFFE65100),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => TrailerPage(
                    trailerUrl: series.teaserURL,
                    showBackButton: true,
                  ),
                ),
              );
            },
          )),
        sized(_dashboardButton(
          theme,
          label: "Edit Series",
          icon: Icons.edit,
          backgroundColor: const Color(0xFF155EEF),
          onTap: () async {
            final updated = await Navigator.push<bool>(
              context,
              MaterialPageRoute(
                builder: (context) => EditVideoMovie(movie: widget.content),
              ),
            );
            if (updated == true && mounted) {
              Provider.of<SeriesProvider>(context, listen: false)
                  .loadSeries(widget.seriesId);
            }
          },
        )),
        sized(_dashboardButton(
          theme,
          label: "Delete Series",
          icon: Icons.delete_outline,
          backgroundColor: const Color(0xFFB42318),
          onTap: () => _confirmDelete(widget.content),
        )),
      ],
    );
  }

  Widget _castCrewSection(
    ThemeData theme,
    Series series,
    SeriesProvider provider,
  ) {
    final fetchedCastCrew = provider.activeCastCrewList
        .where((e) => e.name.trim().isNotEmpty)
        .toList(growable: false);
    final castToShow = fetchedCastCrew.isNotEmpty
        ? fetchedCastCrew
            .map((e) => _CastAvatarItem(name: e.name, image: e.image))
            .toList(growable: false)
        : series.castList
            .where((e) => e.trim().isNotEmpty)
            .map((e) => _CastAvatarItem(name: e, image: ''))
            .toList(growable: false);
    final directors = detailsList(series.directorList);
    return DetailsSection(
      theme: theme,
      title: "Cast & Crew",
      icon: Icons.groups_2_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DetailsChipGroup(
            theme: theme,
            label: directors.length > 1 ? "Directors" : "Director",
            values: directors,
            icon: Icons.videocam_outlined,
          ),
          if (directors.isEmpty) ...[
            _sectionLabel(theme, "Directors"),
            const SizedBox(height: 6),
            Text(
              _joinOrNA(series.directorList),
              style: TextStyle(color: theme.canvasColor.withValues(alpha: 0.7)),
            ),
            const SizedBox(height: 14),
          ],
          _sectionLabel(theme, "Cast And Crew"),
          const SizedBox(height: 10),
          _castRow(theme, castToShow),
        ],
      ),
    );
  }

  Widget _seriesInfoSection(
    ThemeData theme,
    Series series,
    List<SeasonBundle> seasons,
  ) {
    final content = widget.content;
    final languages = detailsList(
      (content.languageList ?? const []).map((e) => e.language),
    );
    final episodeCount = seasons.fold<int>(0, (n, s) => n + s.episodes.length);
    return DetailsSection(
      theme: theme,
      title: "Series Information",
      icon: Icons.info_outline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DetailsInfoGrid(
            theme: theme,
            fields: [
              DetailsField(
                "Type",
                ContentTypeValue.displayLabel(
                    detailsText(series.type) ?? content.type),
                icon: Icons.live_tv_outlined,
              ),
              DetailsField(
                  "Approval Status", detailsText(content.approvalStatus),
                  icon: Icons.verified_user_outlined),
              DetailsField("Price / Rent", _formatPrice(series.price),
                  icon: Icons.currency_rupee),
              DetailsField(
                  "Rental Duration", detailsText(content.rentlDuration),
                  icon: Icons.timelapse),
              DetailsField("Age Rating", detailsText(series.ageRating),
                  icon: Icons.workspace_premium_outlined),
              DetailsField(
                "Rating",
                series.ratings > 0 ? "${series.ratings} *" : null,
                icon: Icons.star_outline,
              ),
              DetailsField(
                "Rating Count",
                series.ratingCount > 0 ? "${series.ratingCount}" : null,
                icon: Icons.reviews_outlined,
              ),
              DetailsField("Release Date", detailsText(content.releaseDate),
                  icon: Icons.event_outlined),
              DetailsField("Seasons", "${seasons.length}",
                  icon: Icons.layers_outlined),
              DetailsField("Episodes", "$episodeCount",
                  icon: Icons.video_library_outlined),
              DetailsField(
                  "Production House", detailsText(content.mediaHouseName),
                  icon: Icons.business_outlined),
              DetailsField("Downloadable", detailsBool(content.isDownloadable),
                  icon: Icons.download_outlined),
              DetailsField("Featured", detailsBool(content.isFeatured),
                  icon: Icons.auto_awesome_outlined),
              DetailsField("Uploaded On", detailsEpoch(content.uploadDateTime),
                  icon: Icons.cloud_upload_outlined),
              DetailsField("Series ID", series.id > 0 ? "${series.id}" : null,
                  icon: Icons.tag),
            ],
          ),
          const SizedBox(height: 14),
          DetailsChipGroup(
            theme: theme,
            label: "Languages",
            values: languages,
            icon: Icons.translate,
          ),
          DetailsChipGroup(
            theme: theme,
            label: "Audio Formats",
            values: content.audioFormatList ?? const [],
            icon: Icons.graphic_eq,
          ),
          DetailsChipGroup(
            theme: theme,
            label: "Subtitles",
            values: content.subtitleLanguageList ?? const [],
            icon: Icons.subtitles_outlined,
          ),
        ],
      ),
    );
  }

  Widget _analyticsSection(
    ThemeData theme,
    Series series,
    List<SeasonBundle> seasons,
  ) {
    final allEpisodes = seasons.expand((s) => s.episodes).toList();
    final totalEpisodes = allEpisodes.length;
    final totalViews = allEpisodes.fold<int>(
      0,
      (sum, e) => sum + (e.viewCount ?? 0),
    );
    final totalLikes = widget.content.ratingCount ?? 0;
    final grossRevenue = widget.content.effectiveMediaHouseGrossRevenue;
    final totalRevenue = widget.content.effectiveMediaHouseNetRevenue;

    return LayoutBuilder(
      builder: (context, constraints) {
        final cross = constraints.maxWidth > 900
            ? 5
            : constraints.maxWidth > 620
                ? 3
                : 2;

        final cards = [
          _analyticsCard(theme, Icons.account_balance_wallet_outlined,
              "Gross Revenue", "$grossRevenue"),
          _analyticsCard(
              theme, Icons.currency_rupee, "Net Revenue", "$totalRevenue"),
          _analyticsCard(theme, Icons.remove_red_eye_outlined, "Total Views",
              "$totalViews"),
          _analyticsCard(
              theme, Icons.favorite_border, "Total Likes", "$totalLikes"),
          _analyticsCard(theme, Icons.movie_creation_outlined, "Total Episodes",
              "$totalEpisodes"),
          _analyticsCard(
            theme,
            Icons.sell_outlined,
            "Price / Rent",
            _formatPrice(series.price),
          ),
        ];
        final cardWidgets = cards
            .map((card) => SizedBox(
                  width: (constraints.maxWidth - (12 * (cross - 1))) / cross,
                  child: card,
                ))
            .toList(growable: false);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: cardWidgets,
            ),
            const SizedBox(height: 14),
            _seriesAnalyticsGraph(theme),
          ],
        );
      },
    );
  }

  Widget _seriesAnalyticsGraph(ThemeData theme) {
    final contentId = widget.content.id;
    if (contentId == null || contentId <= 0) {
      return _surfaceCard(
        theme,
        child: Text(
          "Graph analytics unavailable for this series.",
          style: TextStyle(
            color: theme.canvasColor.withValues(alpha: 0.7),
            fontSize: 13,
          ),
        ),
      );
    }

    return _surfaceCard(
      theme,
      child: SizedBox(
        height: 460,
        child: MovieRevenueGraph(
          title: 'SeriesDetailsGraph',
          yAxisLabel: 'sales',
          graphNumber: 0,
          contentId: widget.content,
          metrics: const ['revenue'],
        ),
      ),
    );
  }

  Widget _analyticsCard(
    ThemeData theme,
    IconData icon,
    String label,
    String value,
  ) {
    return _surfaceCard(
      theme,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 32,
            width: 32,
            decoration: BoxDecoration(
              color: theme.primaryColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: theme.primaryColor, size: 18),
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: TextStyle(
              color: theme.canvasColor,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              color: theme.canvasColor.withValues(alpha: 0.7),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _seasonSection(ThemeData theme, List<SeasonBundle> seasons) {
    return _surfaceCard(
      theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(theme, "Seasons"),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 520;

              final button = ActionButtonWidget(
                label: "Add Season",
                icon: Icons.add,
                onTap: () {
                  showDialog(
                    context: context,
                    barrierDismissible: false,
                    builder: (_) => AddSeasonDialog(
                      seriesId: widget.seriesId,
                      seriesLanguage: _seriesLanguage,
                      onSuccess: () {
                        Provider.of<SeriesProvider>(context, listen: false)
                            .loadSeries(widget.seriesId);
                      },
                    ),
                  );
                },
              );

              final title = Text(
                "Manage seasons",
                style: TextStyle(
                  color: theme.canvasColor.withValues(alpha: 0.6),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              );

              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    title,
                    const SizedBox(height: 8),
                    button,
                  ],
                );
              }

              return Row(
                children: [
                  title,
                  const Spacer(),
                  SizedBox(height: 34, child: button),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          if (seasons.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                "No seasons available",
                style: TextStyle(
                  color: theme.canvasColor.withValues(alpha: 0.55),
                  fontSize: 13,
                ),
              ),
            )
          else
            _seasonCardList(theme, seasons),
        ],
      ),
    );
  }

  Widget _seasonCardList(ThemeData theme, List<SeasonBundle> seasons) {
    return LayoutBuilder(
      builder: (context, constraints) {
        /// 📱 Mobile
        if (constraints.maxWidth < 560) {
          return Column(
            children: List.generate(seasons.length, (index) {
              return Padding(
                padding: EdgeInsets.only(
                  bottom: index == seasons.length - 1 ? 0 : 8,
                ),
                child: _seasonCard(theme, seasons[index], index),
              );
            }),
          );
        }

        /// 💻 Tablet (compact horizontal)
        if (constraints.maxWidth <= 960) {
          return SizedBox(
            height: 110, // 🔥 reduced from 150
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: seasons.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, index) => SizedBox(
                width: 200,
                child: _seasonCard(theme, seasons[index], index),
              ),
            ),
          );
        }

        /// 🖥 Desktop grid (tight)
        final columns = (constraints.maxWidth / 260).floor().clamp(1, 4);
        final cardWidth =
            (constraints.maxWidth - ((columns - 1) * 10)) / columns;

        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: List.generate(seasons.length, (index) {
            return SizedBox(
              width: cardWidth,
              child: _seasonCard(theme, seasons[index], index),
            );
          }),
        );
      },
    );
  }

  Widget _seasonCard(ThemeData theme, SeasonBundle bundle, int index) {
    final selected = index == selectedSeasonIndex;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => setState(() => selectedSeasonIndex = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          constraints: const BoxConstraints(minHeight: 90),
          decoration: BoxDecoration(
            color: selected
                ? theme.primaryColor.withValues(alpha: 0.1)
                : theme.cardColor.withValues(alpha: 0.8),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? theme.primaryColor.withValues(alpha: 0.4)
                  : theme.dividerColor.withValues(alpha: 0.2),
            ),
          ),
          child: Row(
            children: [
              /// LEFT CONTENT
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      [
                        "S${bundle.season.seasonNumber ?? '-'}",
                        if (detailsText(bundle.season.title) != null)
                          bundle.season.title!.trim(),
                      ].join(" • "),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: theme.canvasColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        "${bundle.episodes.length} eps",
                        if ((bundle.season.viewCount ?? 0) > 0)
                          "${bundle.season.viewCount} views",
                        if (detailsEpoch(bundle.season.releaseDate) != null)
                          detailsEpoch(bundle.season.releaseDate)!,
                      ].join(" • "),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: theme.canvasColor.withValues(alpha: 0.65),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),

              /// RIGHT BUTTONS (View Buyers + View)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (bundle.season.id != null)
                    IconButton(
                      key: Key('seasonViewBuyers-${bundle.season.id}'),
                      tooltip: 'View Buyers',
                      icon: Icon(Icons.people_outline_rounded,
                          size: 19, color: theme.primaryColor),
                      onPressed: () {
                        _buyersController.openSeasonBuyers(bundle.season.id!);
                        _scrollToBuyers();
                      },
                    ),
                  SizedBox(
                    height: 30,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 0),
                        backgroundColor: theme.primaryColor,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => SeasonDetailPage(
                              seriesId: widget.seriesId,
                              seasonBundle: bundle,
                              seriesLanguage: _seriesLanguage,
                              onViewSeasonBuyers: bundle.season.id == null
                                  ? null
                                  : () {
                                      _buyersController.openSeasonBuyers(
                                          bundle.season.id!);
                                      _scrollToBuyers();
                                    },
                              onViewEpisodeBuyers: bundle.season.id == null
                                  ? null
                                  : (episodeId) {
                                      _buyersController.openEpisodeBuyers(
                                        seasonId: bundle.season.id!,
                                        episodeId: episodeId,
                                      );
                                      _scrollToBuyers();
                                    },
                            ),
                          ),
                        );
                      },
                      child: const Text(
                        "View",
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _episodeSection(ThemeData theme, SeasonBundle? selectedSeason) {
    return _surfaceCard(
      theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(theme, "Episode List"),
          const SizedBox(height: 12),
          if (selectedSeason == null)
            Text(
              "No season selected",
              style: TextStyle(
                color: theme.canvasColor.withValues(alpha: 0.7),
              ),
            )
          else
            _seasonEpisodesGroup(theme, selectedSeason),
        ],
      ),
    );
  }

  Widget _seasonEpisodesGroup(ThemeData theme, SeasonBundle seasonBundle) {
    final episodes = [...seasonBundle.episodes]..sort(
        (a, b) => (a.episodeNumber ?? 0).compareTo(b.episodeNumber ?? 0),
      );

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Season ${seasonBundle.season.seasonNumber ?? '-'}",
            style: TextStyle(
              color: theme.primaryColor,
              fontWeight: FontWeight.w700,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 10),
          if (episodes.isEmpty)
            Text(
              "No episodes",
              style: TextStyle(
                color: theme.canvasColor.withValues(alpha: 0.65),
              ),
            )
          else
            ...episodes.map((ep) => _episodeCard(theme, ep)),
        ],
      ),
    );
  }

  Widget _episodeCard(ThemeData theme, Episode ep) {
    final isPublished = ep.active == true;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        final content = compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _episodePoster(theme, ep),
                      const SizedBox(width: 12),
                      Expanded(child: _episodeInfo(theme, ep, isPublished)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: _episodeActions(theme, ep),
                  ),
                ],
              )
            : Row(
                children: [
                  _episodePoster(theme, ep),
                  const SizedBox(width: 12),
                  Expanded(child: _episodeInfo(theme, ep, isPublished)),
                  const SizedBox(width: 8),
                  _episodeActions(theme, ep),
                ],
              );

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.cardColor.withValues(alpha: 0.82),
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.14),
                blurRadius: 10,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: content,
        );
      },
    );
  }

  Widget buildSeasonAnalyticsDashboard(ThemeData theme, SeasonBundle season) {
    final cards = [
      _seasonSmallCard(theme, "Revenue", "Rs 0"),
      _seasonSmallCard(
        theme,
        "Views",
        "${season.episodes.fold<int>(0, (s, e) => s + (e.viewCount ?? 0))}",
      ),
      _seasonSmallCard(theme, "Episodes", "${season.episodes.length}"),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 540;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Selected Season Highlights",
              style: TextStyle(
                color: theme.canvasColor,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            if (isCompact)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: cards
                    .map((card) => SizedBox(
                          width: (constraints.maxWidth - 8) / 2,
                          child: card,
                        ))
                    .toList(),
              )
            else
              Row(
                children: cards
                    .map((card) => Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: card,
                          ),
                        ))
                    .toList(),
              ),
          ],
        );
      },
    );
  }

  Widget _seasonSmallCard(ThemeData theme, String title, String value) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.cardColor.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              color: theme.canvasColor,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: TextStyle(
              color: theme.canvasColor.withValues(alpha: 0.7),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _episodePoster(ThemeData theme, Episode ep) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 110,
        height: 68,
        child: Image.network(
          ep.posterUrl ?? '',
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            color: theme.scaffoldBackgroundColor.withValues(alpha: 0.5),
            child: const Icon(Icons.image_not_supported_outlined),
          ),
        ),
      ),
    );
  }

  Widget _episodeInfo(ThemeData theme, Episode ep, bool isPublished) {
    final hasVideo = (ep.videoUrl ?? '').trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _episodeDisplayTitle(ep),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: theme.canvasColor,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            _metaChip(theme, Icons.timer, "${ep.runtime ?? 0} min"),
            _metaChip(theme, Icons.visibility, "${ep.viewCount ?? 0} views"),
            _metaChip(
              theme,
              hasVideo ? Icons.check_circle_outline : Icons.cloud_off_outlined,
              hasVideo ? "Uploaded" : "Not Uploaded",
              textColor: hasVideo ? Colors.green : Colors.orange,
              iconColor: hasVideo ? Colors.green : Colors.orange,
            ),
            _metaChip(
              theme,
              Icons.circle,
              isPublished ? "Published" : "Draft",
              textColor: isPublished ? Colors.green : Colors.redAccent,
              iconColor: isPublished ? Colors.green : Colors.redAccent,
            ),
            if (ep.free == true)
              _metaChip(theme, Icons.lock_open, "Free")
            else if ((ep.amount ?? 0) > 0)
              _metaChip(theme, Icons.currency_rupee, _formatPrice(ep.amount)),
            if (detailsEpoch(ep.releaseDate) != null)
              _metaChip(
                  theme, Icons.event_outlined, detailsEpoch(ep.releaseDate)!),
            if (detailsText(ep.uploadStatus) != null)
              _metaChip(
                  theme, Icons.cloud_queue_outlined, ep.uploadStatus!.trim()),
          ],
        ),
        if (detailsText(ep.description) != null) ...[
          const SizedBox(height: 8),
          Text(
            ep.description!.trim(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: theme.canvasColor.withValues(alpha: 0.7),
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
        ],
      ],
    );
  }

  Widget _episodeActions(ThemeData theme, Episode ep) {
    final hasVideo = (ep.videoUrl ?? '').trim().isNotEmpty;
    final seasonId = _resolveSeasonId(ep);
    return Wrap(
      spacing: 2,
      runSpacing: 2,
      children: [
        if (ep.id != null && seasonId != null)
          IconButton(
            key: Key('episodeViewBuyers-${ep.id}'),
            tooltip: "View Buyers",
            icon: Icon(
              Icons.people_outline_rounded,
              color: theme.primaryColor,
            ),
            onPressed: () {
              _buyersController.openEpisodeBuyers(
                seasonId: seasonId,
                episodeId: ep.id!,
              );
              _scrollToBuyers();
            },
          ),
        IconButton(
          tooltip: "View Episode",
          icon: Icon(
            Icons.visibility_outlined,
            color: hasVideo ? theme.primaryColor : Colors.grey,
          ),
          onPressed: () {
            if (!hasVideo) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text("No video uploaded for this episode"),
                ),
              );
              return;
            }
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => SecureContentPage(
                  contentId: ep.id?.toString() ?? '',
                  contentUrl: ep.videoUrl ?? '',
                  contentType: secureContentType(null, episode: true),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Future<void> _deleteEpisode(Episode ep) async {
    final episodeId = ep.id;
    final seasonId = _resolveSeasonId(ep);
    if (episodeId == null || seasonId == null) return;

    final confirmed = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text("Delete Episode"),
            content:
                const Text("Are you sure you want to delete this episode?"),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text("Cancel"),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text("Delete"),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return;

    final provider = Provider.of<SeriesProvider>(context, listen: false);
    final success = await provider.deleteEpisodeApi(
      seasonId,
      episodeId,
      seriesId: widget.seriesId,
    );
    await provider.loadSeries(widget.seriesId);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success ? "Episode deleted successfully" : "Failed to delete episode",
        ),
      ),
    );
  }

  Future<void> _editEpisode(Episode ep) async {
    final episodeId = ep.id;
    final seasonId = _resolveSeasonId(ep);
    if (episodeId == null || seasonId == null) return;

    final body = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => EditEpisodeDialog(
        episode: ep,
        seasonPrice: _resolveSeasonAmount(ep),
      ),
    );
    if (body == null) return;

    final provider = Provider.of<SeriesProvider>(context, listen: false);
    final response = await provider.updateEpisodeApiResponse(
      body,
      seasonId,
      episodeId,
      seriesId: widget.seriesId,
    );
    final success = response != null &&
        response.statusCode >= 200 &&
        response.statusCode < 300;
    await provider.loadSeries(widget.seriesId);

    if (mounted) {
      await _showEpisodeUpdateDialog(
        success: success,
        message: _episodeResponseMessage(
          response?.body ?? '',
          success
              ? "Episode updated successfully."
              : "Failed to update episode.",
        ),
      );
    }
  }

  String _episodeResponseMessage(String body, String fallback) {
    if (body.trim().isEmpty) return fallback;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        for (final key in const ['message', 'error', 'details']) {
          final value = decoded[key]?.toString().trim();
          if (value != null && value.isNotEmpty) return value;
        }
      }
    } catch (_) {}
    return fallback;
  }

  Future<void> _showEpisodeUpdateDialog({
    required bool success,
    required String message,
  }) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(success ? "Episode Updated" : "Episode Update Failed"),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text("OK"),
            ),
          ],
        );
      },
    );
  }

  int? _resolveSeasonId(Episode ep) {
    if (ep.seasonId != null) return ep.seasonId;
    final data = Provider.of<SeriesProvider>(context, listen: false).data;
    if (data == null || ep.id == null) return null;
    for (final bundle in data.seasons) {
      final hasEpisode = bundle.episodes.any((e) => e.id == ep.id);
      if (hasEpisode) return bundle.season.id;
    }
    return null;
  }

  num _resolveSeasonAmount(Episode ep) {
    final data = Provider.of<SeriesProvider>(context, listen: false).data;
    if (data == null || ep.id == null) return ep.amount ?? 0;
    for (final bundle in data.seasons) {
      final hasEpisode = bundle.episodes.any((e) => e.id == ep.id);
      if (hasEpisode) return bundle.season.amount ?? ep.amount ?? 0;
    }
    return ep.amount ?? 0;
  }

  Widget _castRow(ThemeData theme, List<_CastAvatarItem> cast) {
    if (cast.isEmpty) {
      return Text(
        "NA",
        style: TextStyle(color: theme.canvasColor.withValues(alpha: 0.75)),
      );
    }

    return SizedBox(
      height: 78,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: cast.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, index) {
          final item = cast[index];
          final name = item.name;
          final imageUrl = item.image.trim();
          return Column(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: _avatarColor(index),
                backgroundImage:
                    imageUrl.isNotEmpty ? NetworkImage(imageUrl) : null,
                child: imageUrl.isEmpty
                    ? Text(
                        _initials(name),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      )
                    : null,
                onBackgroundImageError: imageUrl.isNotEmpty ? (_, __) {} : null,
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: 60,
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: theme.canvasColor,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _dashboardButton(
    ThemeData theme, {
    required String label,
    required IconData icon,
    required Color backgroundColor,
    required VoidCallback onTap,
  }) {
    return _HoverButton(
      onTap: onTap,
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              backgroundColor,
              backgroundColor.withValues(alpha: 0.9),
            ],
          ),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 10,
              offset: const Offset(0, 4),
            )
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            )
          ],
        ),
      ),
    );
  }

  Widget _metaChip(
    ThemeData theme,
    IconData icon,
    String text, {
    Color? textColor,
    Color? iconColor,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 14,
          color: iconColor ?? theme.canvasColor.withValues(alpha: 0.72),
        ),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            color: textColor ?? theme.canvasColor.withValues(alpha: 0.75),
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _surfaceCard(
    ThemeData theme, {
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(16),
  }) {
    return DetailsSurface(theme: theme, padding: padding, child: child);
  }

  Widget _posterFallback(ThemeData theme) {
    return Container(
      color: theme.scaffoldBackgroundColor.withValues(alpha: 0.4),
      alignment: Alignment.center,
      child: Icon(
        Icons.movie_creation_outlined,
        color: theme.canvasColor.withValues(alpha: 0.6),
        size: 44,
      ),
    );
  }

  Widget _loadingSkeleton(ThemeData theme) {
    return Center(
      child: SizedBox(
        width: 1200,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              _skeletonBlock(theme, height: 280),
              const SizedBox(height: 14),
              _skeletonBlock(theme, height: 160),
              const SizedBox(height: 14),
              _skeletonBlock(theme, height: 220),
            ],
          ),
        ),
      ),
    );
  }

  Widget _skeletonBlock(ThemeData theme, {required double height}) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: theme.cardColor.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(16),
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

  String _joinOrNA(List<String> values) {
    if (values.isEmpty) return "NA";
    return values.join(', ');
  }

  Widget _sectionTitle(ThemeData theme, String title) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 18,
          decoration: BoxDecoration(
            color: theme.primaryColor,
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            color: theme.canvasColor,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  Widget _sectionLabel(ThemeData theme, String title) {
    return Text(
      title,
      style: TextStyle(
        color: theme.canvasColor,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.2,
      ),
    );
  }

  String _episodeDisplayTitle(Episode episode) {
    final number = episode.episodeNumber;
    final title = (episode.title ?? '').trim();
    if (number == null && title.isEmpty) return "Untitled Episode";
    if (number == null) return title;
    if (title.isEmpty) return "Episode $number";
    return "E$number - $title";
  }

  String _initials(String input) {
    final parts =
        input.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Color _avatarColor(int index) {
    const palette = [
      Color(0xFF2F80ED),
      Color(0xFF9B51E0),
      Color(0xFF27AE60),
      Color(0xFFF2994A),
      Color(0xFFEB5757),
      Color(0xFF56CCF2),
    ];
    return palette[index % palette.length];
  }

  Widget _buildConfirmationBox(BuildContext context, Series series) {
    final theme = Provider.of<ThemeProvider>(context).getTheme;

    return AlertDialog(
      backgroundColor: theme.cardColor,
      title: Center(
        child: Text(
          series.title,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: theme.primaryColor,
          ),
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Price: ${_formatPrice(series.price)}'),
          const SizedBox(height: 10),
          const Text('Do you want to rent this series?'),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          style: TextButton.styleFrom(
            backgroundColor: theme.primaryColor,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(context),
          child: const Text('Continue'),
        ),
      ],
    );
  }

  String _formatPrice(dynamic price) {
    if (price == null) return 'N/A';
    return formatCurrency(price, symbol: 'Rs ');
  }
}

class _HoverButton extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;

  const _HoverButton({required this.child, required this.onTap});

  @override
  State<_HoverButton> createState() => _HoverButtonState();
}

class _CastAvatarItem {
  final String name;
  final String image;

  const _CastAvatarItem({
    required this.name,
    required this.image,
  });
}

class _HoverButtonState extends State<_HoverButton> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final enableHover = kIsWeb;
    return MouseRegion(
      onEnter: (_) {
        if (!enableHover) return;
        setState(() => _hovering = true);
      },
      onExit: (_) {
        if (!enableHover) return;
        setState(() => _hovering = false);
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedScale(
          duration: const Duration(milliseconds: 150),
          scale: _hovering ? 1.02 : 1,
          child: widget.child,
        ),
      ),
    );
  }
}
