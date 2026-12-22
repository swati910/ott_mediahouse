import 'package:flutter/material.dart';
import 'package:media_house/app/ui/pages/uploadContent_page/component/upload_form_helpers.dart';
import 'package:media_house/app/ui/pages/uploadContent_page/component/upload_media_helpers.dart';
import 'package:media_house/app/ui/widget/multipart_upload_progress_widget.dart';
import 'package:media_house/app/widget/custom_textfield.dart';
import 'package:provider/provider.dart';
import '../../../../../device/utils/ResponsiveWidget.dart';
import '../../../domain/entities/content.dart';
import '../../provider/themeProvider.dart';
import '../../provider/videoProvider.dart';
import '../../widget/show_toast.dart';
import 'package:media_house/app/ui/pages/DisplayTrailer.dart';
import 'uploadContent_page/upload_video.dart';
import '../../core/content/content_type.dart';
import '../../core/upload/s3_multipart_upload_service.dart';
import '../../core/utils/image_validation_service.dart';
import '../dialog/discard_changes_dialog.dart';
import '../widget/cast_crew_edit_dialog.dart';
import '../../core/draft/movie_draft.dart';
import '../../core/draft/movie_draft_service.dart';

class EditVideoMovie extends StatefulWidget {
  final Content movie;
  const EditVideoMovie({super.key, required this.movie});

  @override
  State<EditVideoMovie> createState() => _EditVideoMovieState();
}

class _EditVideoMovieState extends State<EditVideoMovie> {
  final PageController _pageController = PageController();

  int _currentPage = 0;
  bool _isSubmitting = false;
  bool _isLoadingMovie = true;
  bool _hasError = false;
  String _errorMessage = '';
  MovieDraft? _availableDraft;
  bool _showDraftBanner = false;

  int get _totalSteps => 3;
  int get _lastPageIndex => _totalSteps - 1;
  bool get _isMobile => ResponsiveWidget.isMobile(context);
  EdgeInsets get _pagePadding =>
      EdgeInsets.symmetric(horizontal: _isMobile ? 12 : 24, vertical: 16);

  void _nextPage() {
    if (_currentPage < _lastPageIndex) {
      setState(() {
        _currentPage++;
      });
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _previousPage() {
    if (_currentPage > 0) {
      setState(() {
        _currentPage--;
      });
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  bool get _isMovie => ContentTypeValue.isMovieLike(widget.movie.type);
  bool get _isApproved =>
      (widget.movie.approvalStatus ?? '').toLowerCase() == "approved";

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // Loading resets shared providers (notifying their listeners), which
    // must not happen while the tree is building: start after this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) getMediaHouse();
    });
  }

  void getMediaHouse() async {
    setState(() {
      _isLoadingMovie = true;
      _hasError = false;
      _errorMessage = '';
    });
    try {
      final provider = Provider.of<VideoProvider>(context, listen: false);
      provider.disposeData();
      provider.setValu(widget.movie);
      await provider.fetchGroupedLanguages();
      final content = await provider.getContentById(widget.movie.id!);
      if (!mounted) return;
      if (content != null) {
        provider.setValu(content);
      } else {
        _hasError = true;
        _errorMessage = 'Unable to load complete movie details. Please try again.';
      }
      await provider.fetchCastByContentId(widget.movie.id!);

      // Check if a saved local draft exists for this content ID
      try {
        final existing = await provider.checkExistingDraftForContent(
          widget.movie.id!,
          formType: 'editMovie',
        );
        if (mounted && existing != null) {
          setState(() {
            _availableDraft = existing;
            _showDraftBanner = true;
          });
        }
      } catch (_) {}
    } catch (e) {
      if (mounted) {
        _hasError = true;
        // Show a readable message (not the raw exception); details go to
        // the debug log.
        debugPrint('Edit content load failed: $e');
        _errorMessage = 'Unable to load the content details. Please check '
            'your connection and try again.';
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingMovie = false;
        });
      }
    }
  }

  Future<void> _resumeAvailableDraft(VideoProvider provider) async {
    final draft = _availableDraft;
    if (draft == null) return;
    await provider.loadFromDraft(draft, context);
    await provider.fetchGroupedLanguages();
    if (!mounted) return;
    if (draft.currentStep > 0 && draft.currentStep < _totalSteps) {
      setState(() => _currentPage = draft.currentStep);
      _pageController.jumpToPage(draft.currentStep);
    }
    setState(() => _showDraftBanner = false);
    if (mounted) {
      CustomToast.show(context, "Draft restored successfully.",
          isSuccess: true);
    }
  }

  Future<void> _discardAvailableDraft(VideoProvider provider) async {
    if (_availableDraft != null) {
      await MovieDraftService.deleteDraft(_availableDraft!.draftId);
      if (!mounted) return;
      setState(() {
        _availableDraft = null;
        _showDraftBanner = false;
      });
      if (mounted) {
        CustomToast.show(context, "Saved draft discarded.", isSuccess: true);
      }
    }
  }

  Future<void> _handleCloseAttempt(VideoProvider provider) async {
    if (_isSubmitting) return;

    if (!provider.hasActiveOrIncompleteUploads && !provider.hasUnsavedChanges) {
      Navigator.pop(context);
      return;
    }

    final action = await DiscardChangesDialog.show(context);
    if (action == null || action == DiscardDialogAction.keepEditing) {
      return;
    }

    if (action == DiscardDialogAction.discard) {
      if (_availableDraft != null) {
        await MovieDraftService.deleteDraft(_availableDraft!.draftId);
      }
      if (provider.activeDraftId != null) {
        await MovieDraftService.deleteDraft(provider.activeDraftId!);
      }
      await provider.abortAllActiveMultipartUploads();
      if (mounted) {
        Navigator.pop(context);
      }
      return;
    }

    if (action == DiscardDialogAction.saveDraft) {
      final savedDraft = await provider.saveAsDraft(
        currentStep: _currentPage,
        formType: 'editMovie',
        editContentId: widget.movie.id!,
      );
      if (!mounted) return;
      if (savedDraft != null) {
        CustomToast.show(
          context,
          "Draft saved locally.",
          isSuccess: true,
        );
        Navigator.pop(context);
      } else {
        CustomToast.show(
          context,
          "Failed to save draft. Please try again.",
          isSuccess: false,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ThemeProvider themeProvider =
        Provider.of<ThemeProvider>(context, listen: false);
    var selectedThemeData = themeProvider.getTheme;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        final provider = context.read<VideoProvider>();
        _handleCloseAttempt(provider);
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Center(
          child: Container(
            constraints: BoxConstraints(
              maxWidth: _isMobile
                  ? MediaQuery.of(context).size.width - 8
                  : MediaQuery.of(context).size.width - 70,
              maxHeight: MediaQuery.of(context).size.height - 40,
            ),
            margin: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: selectedThemeData.cardColor,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Consumer<VideoProvider>(builder: (context, provider, child) {
              if (_isLoadingMovie) {
                return Column(
                  children: [
                    _buildHeader(selectedThemeData),
                    Expanded(
                      child: Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CircularProgressIndicator(
                                color: selectedThemeData.primaryColor),
                            const SizedBox(height: 16),
                            Text(
                              "Loading movie details...",
                              style: TextStyle(
                                color: selectedThemeData.canvasColor,
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              }

              if (_hasError) {
                return Column(
                  children: [
                    _buildHeader(selectedThemeData),
                    Expanded(
                      child: Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.error_outline,
                                color: Colors.red, size: 48),
                            const SizedBox(height: 16),
                            Text(
                              _errorMessage,
                              style: TextStyle(
                                color: selectedThemeData.canvasColor,
                                fontSize: 14,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton(
                              onPressed: getMediaHouse,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: selectedThemeData.primaryColor,
                                foregroundColor: Colors.white,
                              ),
                              child: const Text("Retry"),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              }

              return Column(
                children: [
                  _buildHeader(selectedThemeData),
                  _buildProgressIndicator(selectedThemeData),
                  if (_showDraftBanner && _availableDraft != null)
                    _buildDraftBanner(selectedThemeData, provider),
                  Expanded(
                    child: PageView(
                      controller: _pageController,
                      physics: const NeverScrollableScrollPhysics(),
                      children: _isMovie
                          ? _moviePages(selectedThemeData, provider)
                          : _seriesPages(selectedThemeData, provider),
                    ),
                  ),
                  _buildFooter(selectedThemeData, provider),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _buildDraftBanner(ThemeData theme, VideoProvider provider) {
    if (_availableDraft == null) return const SizedBox.shrink();
    final isDark = theme.brightness == Brightness.dark;
    final bannerBg = isDark ? const Color(0xFF1F2937) : const Color(0xFFEFF6FF);
    final borderColor =
        isDark ? const Color(0xFF374151) : const Color(0xFFBFDBFE);
    final textColor = isDark ? Colors.white : const Color(0xFF1E3A8A);

    final savedTime = _availableDraft!.lastModified;
    final timeStr =
        "${savedTime.day.toString().padLeft(2, '0')}/${savedTime.month.toString().padLeft(2, '0')}/${savedTime.year} ${savedTime.hour.toString().padLeft(2, '0')}:${savedTime.minute.toString().padLeft(2, '0')}";

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: bannerBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        children: [
          Icon(Icons.history_toggle_off_rounded,
              color: theme.primaryColor, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              "Saved draft changes available for this movie from $timeStr.",
              style: TextStyle(
                color: textColor,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 10),
          ElevatedButton(
            onPressed: () => _resumeAvailableDraft(provider),
            style: ElevatedButton.styleFrom(
              backgroundColor: theme.primaryColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle:
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6)),
            ),
            child: const Text("Resume Draft"),
          ),
          const SizedBox(width: 6),
          TextButton(
            onPressed: () => _discardAvailableDraft(provider),
            style: TextButton.styleFrom(
              foregroundColor: Colors.redAccent,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: const TextStyle(fontSize: 12),
            ),
            child: const Text("Discard"),
          ),
          const SizedBox(width: 6),
          IconButton(
            icon:
                Icon(Icons.close, size: 16, color: textColor.withOpacity(0.6)),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: () => setState(() => _showDraftBanner = false),
            tooltip: "Dismiss",
          ),
        ],
      ),
    );
  }

  List<Widget> _moviePages(ThemeData theme, VideoProvider provider) {
    return <Widget>[
      _moviePageOne(theme, provider),
      _moviePageTwo(theme, provider),
      _moviePageThree(theme, provider),
    ];
  }

  List<Widget> _seriesPages(ThemeData theme, VideoProvider provider) {
    return <Widget>[
      _seriesPageOne(theme, provider),
      _moviePageTwo(theme, provider),
      _seriesPageThree(theme, provider),
    ];
  }

  Widget _moviePageOne(ThemeData theme, VideoProvider provider) {
    return SingleChildScrollView(
      padding: _pagePadding,
      child: Column(
        children: [
          UploadFormHelpers.buildSectionCard(
            "Language & Basic Details",
            [
              UploadFormHelpers.buildModernMultiSelectDropdownField(
                'Languages',
                provider.languageOptions,
                context,
                theme,
                groupedItems: provider.groupedLanguageOptions,
              ),
              const SizedBox(height: 16),
              CustomTextField(
                controller: provider.titleController,
                hintText: "Enter movie title",
                label: "Title",
                showRequiredAsterisk: true,
                textInputType: TextInputType.text,
              ),
              CustomTextField(
                controller: provider.descriptionController,
                hintText: "Enter description",
                label: "Description",
                textInputType: TextInputType.text,
              ),
              UploadFormHelpers.buildModernDateField(
                context,
                provider,
                theme,
                (pickedDate) => provider.setDate(pickedDate),
              ),
              const SizedBox(height: 16),
              CustomTextField(
                controller: provider.runTimeController,
                hintText: "Enter runtime in minutes",
                label: "Runtime (min)",
                textInputType: TextInputType.number,
              ),
            ],
            theme,
          ),
          const SizedBox(height: 8),
          UploadFormHelpers.buildSectionCard(
            "Cast And Crew",
            [
              _castImageSection(theme, provider),
              const SizedBox(height: 8),
              _crewListSection(theme, provider),
            ],
            theme,
          ),
        ],
      ),
    );
  }

  Widget _moviePageTwo(ThemeData theme, VideoProvider provider) {
    return SingleChildScrollView(
      padding: _pagePadding,
      child: Column(
        children: [
          UploadFormHelpers.buildSectionCard(
            "Pricing & Media House",
            [
              CustomTextField(
                controller: provider.priceController,
                hintText: "Enter price in INR",
                label: "Price (INR)",
                showRequiredAsterisk: true,
                textInputType: TextInputType.number,
              ),
              UploadFormHelpers.buildModernDropdownField(
                'Rental Duration',
                rentalDurations,
                context,
                provider,
                theme,
              ),
              const SizedBox(height: 16),
              CustomTextField(
                controller: provider.numberOfAttemptController,
                hintText: "No Of Attempts",
                label: "No Of Attempts",
                textInputType: TextInputType.number,
              ),
            ],
            theme,
          ),
          const SizedBox(height: 8),
          UploadFormHelpers.buildSectionCard(
            "Content Formats & Configuration",
            [
              UploadFormHelpers.buildModernDropdownField(
                'Age Rating',
                ageRatings,
                context,
                provider,
                theme,
              ),
              const SizedBox(height: 16),
              UploadFormHelpers.buildModernMultiSelectDropdownField(
                'Genres',
                genres,
                context,
                theme,
              ),
              const SizedBox(height: 16),
              UploadFormHelpers.buildModernMultiSelectDropdownField(
                'Audio Formats',
                audioFormats,
                context,
                theme,
              ),
            ],
            theme,
          ),
        ],
      ),
    );
  }

  Widget _moviePageThree(ThemeData theme, VideoProvider provider) {
    final selectedLanguages = provider.audioLanguages;
    return SingleChildScrollView(
      padding: _pagePadding,
      child: Column(
        children: [
          UploadFormHelpers.buildSectionCard(
            "Common Upload Files",
            [
              UploadMediaHelpers.buildEnhancedUploadSection(
                  "Censor Certificate", theme, context),
            ],
            theme,
          ),
          const SizedBox(height: 12),
          if (selectedLanguages.isEmpty)
            UploadFormHelpers.buildSectionCard(
              "Language Variants",
              [
                Text(
                  "Select at least one language in step 1 to create upload sections.",
                  style: TextStyle(color: theme.canvasColor),
                ),
              ],
              theme,
            )
          else
            ...selectedLanguages.map(
              (language) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _movieLanguageVariantSection(
                  theme,
                  provider,
                  language,
                ),
              ),
            ),
          const SizedBox(height: 8),
          _audioSubtitleAndSettings(theme, provider),
        ],
      ),
    );
  }

  Widget _movieLanguageVariantSection(
    ThemeData theme,
    VideoProvider provider,
    String language,
  ) {
    return UploadFormHelpers.buildSectionCard(
      "$language Uploads",
      [
        _variantUploadTile(theme, provider, language, 'poster1', 'Poster 1'),
        const SizedBox(height: 12),
        _variantUploadTile(theme, provider, language, 'poster2', 'Poster 2'),
        const SizedBox(height: 12),
        _variantUploadTile(theme, provider, language, 'poster3', 'Poster 3'),
        const SizedBox(height: 12),
        _variantUploadTile(
          theme,
          provider,
          language,
          'teaser',
          'Teaser File',
          isVideo: true,
        ),
        const SizedBox(height: 12),
        _variantUploadTile(
          theme,
          provider,
          language,
          'trailer',
          'Trailer File',
          isVideo: true,
        ),
        if (_isMovie) ...[
          const SizedBox(height: 12),
          _variantUploadTile(
            theme,
            provider,
            language,
            'movie',
            'Movie File',
            isVideo: true,
          ),
          const SizedBox(height: 12),
          UploadMediaHelpers.buildAudioUploadSection(
            "$language Audio",
            theme,
            context,
          ),
          const SizedBox(height: 12),
          _variantUploadTile(
            theme,
            provider,
            language,
            'subtitle',
            'Subtitle File',
          ),
        ],
      ],
      theme,
    );
  }

  static String _formatUploadBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  Widget _variantUploadTile(
    ThemeData theme,
    VideoProvider provider,
    String language,
    String field,
    String label, {
    bool isVideo = false,
  }) {
    final controller = provider.movieVariantController(language, field);
    final imageUrl = controller.text.trim();
    final uploaded = imageUrl.isNotEmpty;
    final isUploading = provider.isMovieVariantUploading(language, field);
    final progress = provider.movieVariantUploadProgress(language, field);
    final isPosterImage = field.startsWith('poster');
    final localPreview =
        isPosterImage ? provider.variantLocalPreview(language, field) : null;
    final double containerHeight =
        ((uploaded || localPreview != null) && isPosterImage) ? 120.0 : 80.0;
    final uploadedBytes = provider.variantUploadedBytes(language, field);
    final totalBytes = provider.variantTotalBytes(language, field);

    final borderColor = uploaded
        ? Colors.green.withValues(alpha: 0.3)
        : theme.primaryColor.withValues(alpha: 0.3);
    final containerColor = uploaded
        ? Colors.green.withValues(alpha: 0.1)
        : theme.primaryColor.withValues(alpha: 0.1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: theme.canvasColor,
          ),
        ),
        if (isPosterImage) ...[
          const SizedBox(height: 4),
          Text(
            ImageValidationService.guidelineFor(ImageValidationType.poster),
            style: TextStyle(
              fontSize: 12,
              color: theme.canvasColor.withValues(alpha: 0.65),
            ),
          ),
        ],
        const SizedBox(height: 8),
        InkWell(
          onTap: isUploading
              ? null
              : (uploaded
                  ? null
                  : () => provider.pickMovieVariantFile(
                        context,
                        language,
                        field,
                        isVideo: isVideo,
                      )),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: double.infinity,
            height: containerHeight,
            decoration: BoxDecoration(
              color: containerColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor, width: 2),
            ),
            child: Stack(
              children: [
                if (isUploading)
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: LinearProgressIndicator(
                        value: progress.clamp(0.0, 1.0),
                        backgroundColor: Colors.transparent,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          Colors.green.withValues(alpha: 0.35),
                        ),
                        minHeight: containerHeight,
                      ),
                    ),
                  ),
                if (isPosterImage && localPreview != null)
                  Stack(
                    children: [
                      // The newly selected poster, shown while it uploads.
                      Positioned.fill(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.memory(localPreview, fit: BoxFit.cover),
                        ),
                      ),
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Center(
                            child: Text(
                              'Uploading new poster...',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                else if (uploaded && isPosterImage)
                  Stack(
                    children: [
                      // Replace uploads into this language's own field (the
                      // one this preview and the Save payload read).
                      UploadMediaHelpers.buildImagePreview(
                        imageUrl,
                        label,
                        theme,
                        context,
                        isBusy: isUploading,
                        onReplace: () => provider.pickMovieVariantFile(
                          context,
                          language,
                          field,
                          isVideo: false,
                        ),
                      ),
                      if (isUploading)
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Center(
                              child: SizedBox(
                                height: 26,
                                width: 26,
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  )
                else
                  Center(
                    child: isUploading
                        ? Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        progress <= 0 && uploadedBytes <= 0
                                            ? "Preparing upload..."
                                            : "Uploading $label...",
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: theme.primaryColor,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      "${(progress * 100).toStringAsFixed(0)}%",
                                      style: TextStyle(
                                        color: theme.primaryColor,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                    // Indeterminate until real bytes report.
                                    value: progress <= 0 && uploadedBytes <= 0
                                        ? null
                                        : progress.clamp(0.0, 1.0),
                                    minHeight: 7,
                                    color: theme.primaryColor,
                                    backgroundColor: theme.primaryColor
                                        .withValues(alpha: 0.15),
                                  ),
                                ),
                                if (totalBytes > 0) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    "${_formatUploadBytes(uploadedBytes)} / ${_formatUploadBytes(totalBytes)}",
                                    style: TextStyle(
                                      color: theme.canvasColor
                                          .withValues(alpha: 0.65),
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                uploaded
                                    ? Icons.check_circle_outline
                                    : Icons.cloud_upload_outlined,
                                color: uploaded
                                    ? Colors.green
                                    : theme.primaryColor,
                                size: 24,
                              ),
                              const SizedBox(width: 12),
                              Flexible(
                                child: Text(
                                  uploaded
                                      ? "$label Uploaded"
                                      : "Upload $label",
                                  style: TextStyle(
                                    color: uploaded
                                        ? Colors.green
                                        : theme.primaryColor,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                              if (uploaded) ...[
                                const SizedBox(width: 8),
                                if (imageUrl.isNotEmpty) ...[
                                  InkWell(
                                    onTap: () {
                                      if (isVideo) {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => TrailerPage(
                                                // Full CDN URLs (e.g. the
                                                // upload's HLS .m3u8) pass
                                                // through unchanged.
                                                trailerUrl: UploadMediaHelpers
                                                    .formatPlayableVideoUrl(
                                                        imageUrl),
                                                showBackButton: true),
                                          ),
                                        );
                                      } else {
                                        UploadMediaHelpers.showImagePreview(
                                          context,
                                          imageUrl,
                                          label,
                                          theme,
                                        );
                                      }
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: Colors.blue,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            isVideo
                                                ? Icons.play_arrow
                                                : Icons.visibility,
                                            color: Colors.white,
                                            size: 14,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            isVideo ? "Play" : "View",
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                InkWell(
                                  onTap: () => provider.pickMovieVariantFile(
                                    context,
                                    language,
                                    field,
                                    isVideo: isVideo,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: theme.primaryColor,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      "Replace",
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                InkWell(
                                  onTap: () async {
                                    final confirmed = await UploadMediaHelpers
                                        .confirmDeleteMedia(context, label);
                                    if (!confirmed || !mounted) return;
                                    // Subtitles are removed for this language
                                    // only; record-level media (posters,
                                    // teaser, trailer, movie) for the record.
                                    await provider.deleteMovieVariantMedia(
                                        language, field);
                                    if (!mounted) return;
                                    CustomToast.show(
                                      context,
                                      "$label removed",
                                      isSuccess: true,
                                    );
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: Colors.red,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      "Delete",
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                  ),
              ],
            ),
          ),
        ),
        if (isVideo &&
            uploaded &&
            !isUploading &&
            provider.variantUploadedFileName(language, field) != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.movie_outlined, size: 16, color: Colors.green),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  "New file: ${provider.variantUploadedFileName(language, field)}"
                  " (saved when you click Save Changes)",
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: theme.canvasColor.withValues(alpha: 0.75),
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ],
        if (isVideo &&
            provider.variantUploadProgressInfo(language, field) != null &&
            provider.variantUploadProgressInfo(language, field)!.state !=
                MultipartUploadState.idle) ...[
          const SizedBox(height: 12),
          MultipartUploadProgressWidget(
            info: provider.variantUploadProgressInfo(language, field)!,
            onPause: () => provider.pauseVariantUpload(language, field),
            onResume: () => provider.resumeVariantUpload(language, field),
            onRetry: () => provider.retryVariantUpload(language, field),
            onAbort: () => provider.abortVariantUpload(
              language,
              field,
              context: context,
            ),
          ),
        ],
      ],
    );
  }

  Widget _seriesPageOne(ThemeData theme, VideoProvider provider) {
    return _moviePageOne(theme, provider);
  }

  Widget _seriesPageThree(ThemeData theme, VideoProvider provider) {
    return _moviePageThree(theme, provider);
  }

  /// Edit icon of a cast/crew row. A stored member (with a castId) opens
  /// the Edit Cast & Crew dialog, which saves it at once with the existing
  /// Update API (image included); the row is then updated in place, so
  /// other unsaved form data is kept. An entry not saved yet is loaded into
  /// the Cast/Crew form above, as before.
  Future<void> _editCastMember(
    VideoProvider provider,
    Map<String, String> entry,
    int index, {
    required bool crew,
  }) async {
    final castId = int.tryParse(entry[VideoProvider.castMemberIdKey] ?? '');
    if (castId == null || castId <= 0) {
      if (crew) {
        provider.startEditingPendingCrewAt(index);
      } else {
        provider.startEditingPendingCastAt(index);
      }
      CustomToast.show(
        context,
        'Loaded into the ${crew ? 'Crew' : 'Cast'} form above. Click '
        '"Update ${crew ? 'Crew' : 'Cast'}" to apply.',
        isSuccess: true,
      );
      return;
    }
    final saved = await showCastCrewEditDialog(
      context,
      item: {
        ...entry,
        'contentId': '${widget.movie.id ?? 0}',
        'isCrew': crew ? 'true' : 'false',
      },
      provider: provider,
      fallbackContentId: widget.movie.id ?? 0,
    );
    if (saved != null && mounted) provider.applySavedCastMember(saved);
  }

  /// Delete icon of a cast/crew row: asks for confirmation first. A stored
  /// member is deleted with the existing delete API and removed from the
  /// list only when that succeeds; an unsaved entry is just removed.
  Future<void> _deleteCastMember(
    VideoProvider provider,
    Map<String, String> entry,
    int index, {
    required bool crew,
  }) async {
    final theme = Provider.of<ThemeProvider>(context, listen: false).getTheme;
    final name = (entry['name'] ?? '').trim();
    final castId = int.tryParse(entry[VideoProvider.castMemberIdKey] ?? '');
    final stored = castId != null && castId > 0;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: theme.cardColor,
        title: Text(
          'Remove ${crew ? 'crew' : 'cast'} member?',
          style: TextStyle(color: theme.canvasColor),
        ),
        content: Text(
          stored
              ? 'Remove "${name.isEmpty ? 'this member' : name}" from this '
                  'content? This cannot be undone.'
              : 'Remove "${name.isEmpty ? 'this member' : name}" from the '
                  'list? It has not been saved yet.',
          style: TextStyle(color: theme.canvasColor),
        ),
        actions: [
          TextButton(
            key: const Key('castDeleteCancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text('Cancel', style: TextStyle(color: theme.canvasColor)),
          ),
          ElevatedButton(
            key: const Key('castDeleteConfirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (!stored) {
      if (crew) {
        provider.removePendingCrewAt(index);
      } else {
        provider.removePendingCastAt(index);
      }
      return;
    }
    if (_deletingCastIds.contains(castId)) return;
    setState(() => _deletingCastIds.add(castId));
    final error = await provider.deleteCastRecord(castId);
    if (!mounted) return;
    setState(() => _deletingCastIds.remove(castId));
    CustomToast.show(
      context,
      error ?? '${crew ? 'Crew' : 'Cast'} member removed.',
      isSuccess: error == null,
    );
  }

  /// Stored members whose delete request is running (prevents repeats).
  final Set<int> _deletingCastIds = {};

  Widget _castImageSection(ThemeData theme, VideoProvider provider) {
    return UploadFormHelpers.buildSectionCard(
      "Cast",
      [
        CustomTextField(
          controller: provider.castNameController,
          hintText: "Enter cast name",
          label: "Cast Name",
          textInputType: TextInputType.text,
          showRequiredAsterisk: true,
        ),
        UploadMediaHelpers.buildEnhancedUploadSection(
          "Cast Image",
          theme,
          context,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () {
                  provider.addCurrentCastToQueue(context);
                },
                icon: Icon(provider.isEditingCast ? Icons.check : Icons.add),
                label:
                    Text(provider.isEditingCast ? "Update Cast" : "Add Cast"),
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.primaryColor,
                  side: BorderSide(
                      color: theme.primaryColor.withValues(alpha: 0.4)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: provider.clearCastDraft,
                icon: const Icon(Icons.clear),
                label: Text(
                    provider.isEditingCast ? "Cancel Edit" : "Clear Draft"),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  side: BorderSide(color: Colors.red.withValues(alpha: 0.4)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ],
        ),
        if (provider.pendingCasts.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            "Added Casts (${provider.pendingCasts.length})",
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: theme.canvasColor,
            ),
          ),
          const SizedBox(height: 8),
          ...List.generate(provider.pendingCasts.length, (index) {
            final cast = provider.pendingCasts[index];
            final imageUrl = (cast["image"] ?? "").trim();
            final roleText = (cast["role"] ?? "").trim();
            return Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: theme.cardColor.withValues(alpha: 0.5),
                border: Border.all(color: theme.dividerColor),
              ),
              child: Row(
                children: [
                  if (imageUrl.isNotEmpty)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Image.network(
                        imageUrl,
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => CircleAvatar(
                          radius: 20,
                          backgroundColor:
                              theme.primaryColor.withValues(alpha: 0.15),
                          child: Icon(Icons.person,
                              color: theme.primaryColor, size: 22),
                        ),
                      ),
                    )
                  else
                    CircleAvatar(
                      radius: 20,
                      backgroundColor:
                          theme.primaryColor.withValues(alpha: 0.15),
                      child: Icon(Icons.person,
                          color: theme.primaryColor, size: 22),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          cast["name"] ?? "",
                          style: TextStyle(
                            color: theme.canvasColor,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: Key('castEditButton:$index'),
                    onPressed: () =>
                        _editCastMember(provider, cast, index, crew: false),
                    icon: Icon(Icons.edit_outlined, color: theme.primaryColor),
                    tooltip: "Edit cast",
                  ),
                  IconButton(
                    key: Key('castDeleteButton:$index'),
                    onPressed: () =>
                        _deleteCastMember(provider, cast, index, crew: false),
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    tooltip: "Remove cast",
                  ),
                ],
              ),
            );
          }),
        ],
      ],
      theme,
    );
  }

  Widget _crewListSection(ThemeData theme, VideoProvider provider) {
    return UploadFormHelpers.buildSectionCard(
      "Crew",
      [
        CustomTextField(
          controller: provider.crewNameController,
          hintText: "Enter crew name",
          label: "Crew Name",
          textInputType: TextInputType.text,
          showRequiredAsterisk: true,
        ),
        CustomTextField(
          controller: provider.crewRoleController,
          hintText: "Enter crew role (Director/Writer/Producer)",
          label: "Crew Role",
          textInputType: TextInputType.text,
          showRequiredAsterisk: true,
        ),
        UploadMediaHelpers.buildEnhancedUploadSection(
          "Crew Image",
          theme,
          context,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () {
                  provider.addCurrentCrewToQueue(context);
                },
                icon: Icon(provider.isEditingCrew ? Icons.check : Icons.add),
                label:
                    Text(provider.isEditingCrew ? "Update Crew" : "Add Crew"),
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.primaryColor,
                  side: BorderSide(
                      color: theme.primaryColor.withValues(alpha: 0.4)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: provider.clearCrewDraft,
                icon: const Icon(Icons.clear),
                label: Text(
                    provider.isEditingCrew ? "Cancel Edit" : "Clear Draft"),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  side: BorderSide(color: Colors.red.withValues(alpha: 0.4)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ],
        ),
        if (provider.pendingCrews.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            "Added Crews (${provider.pendingCrews.length})",
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: theme.canvasColor,
            ),
          ),
          const SizedBox(height: 8),
          ...List.generate(provider.pendingCrews.length, (index) {
            final crew = provider.pendingCrews[index];
            final imageUrl = (crew["image"] ?? "").trim();
            final roleText = (crew["role"] ?? "").trim();
            return Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: theme.cardColor.withValues(alpha: 0.5),
                border: Border.all(color: theme.dividerColor),
              ),
              child: Row(
                children: [
                  if (imageUrl.isNotEmpty)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Image.network(
                        imageUrl,
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => CircleAvatar(
                          radius: 20,
                          backgroundColor:
                              theme.primaryColor.withValues(alpha: 0.15),
                          child: Icon(Icons.person,
                              color: theme.primaryColor, size: 22),
                        ),
                      ),
                    )
                  else
                    CircleAvatar(
                      radius: 20,
                      backgroundColor:
                          theme.primaryColor.withValues(alpha: 0.15),
                      child: Icon(Icons.person,
                          color: theme.primaryColor, size: 22),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          crew["name"] ?? "",
                          style: TextStyle(
                            color: theme.canvasColor,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        if (roleText.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            roleText,
                            style: TextStyle(
                              color: theme.canvasColor.withValues(alpha: 0.65),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    key: Key('crewEditButton:$index'),
                    onPressed: () =>
                        _editCastMember(provider, crew, index, crew: true),
                    icon: Icon(Icons.edit_outlined, color: theme.primaryColor),
                    tooltip: "Edit crew",
                  ),
                  IconButton(
                    key: Key('crewDeleteButton:$index'),
                    onPressed: () =>
                        _deleteCastMember(provider, crew, index, crew: true),
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    tooltip: "Remove crew",
                  ),
                ],
              ),
            );
          }),
        ],
      ],
      theme,
    );
  }

  Widget _audioSubtitleAndSettings(ThemeData theme, VideoProvider provider) {
    return Column(
      children: [
        UploadFormHelpers.buildSectionCard(
          "Content Settings",
          [
            UploadFormHelpers.buildModernToggleRow(
              'Downloadable Content',
              'Allow users to download this content',
              provider.isDownloadable,
              provider.toggleDownloadable,
              theme,
            ),
            const SizedBox(height: 16),
            UploadFormHelpers.buildModernToggleRow(
              'Featured Content',
              'Automatically controlled by release date logic',
              provider.isFeatured,
              (value) {
                CustomToast.show(
                  context,
                  provider.isFeatured
                      ? "Featured content is enabled for upcoming releases."
                      : "Featured content is disabled for already released content.",
                  isWarning: true,
                );
              },
              theme,
            ),
          ],
          theme,
        ),
      ],
    );
  }

  Widget _buildHeader(ThemeData themeData) {
    final List<String> stepTitles = _isMovie
        ? const [
            "Language, Details & Cast",
            "Release, Price & Rental",
            "Upload Files & Settings"
          ]
        : const [
            "Language, Details & Cast",
            "Release, Price & Rental",
            "Upload & Episodes"
          ];

    final currentTitle = (_currentPage >= 0 && _currentPage < stepTitles.length)
        ? stepTitles[_currentPage]
        : (stepTitles.isNotEmpty ? stepTitles.last : '');

    return Stack(
      children: [
        Container(
          padding: EdgeInsets.all(_isMobile ? 14 : 24),
          width: double.infinity,
          decoration: BoxDecoration(
            color: themeData.canvasColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Text(
                ContentTypeValue.isShortFilm(widget.movie.type)
                    ? "Edit Short Film"
                    : (_isMovie ? "Edit Movie" : "Edit Series"),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: themeData.primaryColor,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                currentTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: _isMobile ? 16 : 20,
                  fontWeight: FontWeight.w600,
                  color: themeData.canvasColor,
                ),
              ),
            ],
          ),
        ),
        Positioned(
          top: 5,
          right: 5,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: themeData.primaryColor,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              "Step ${_currentPage + 1}/$_totalSteps",
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ),
        ),
        Positioned(
          top: 5,
          left: 5,
          child: IconButton(
            onPressed: () => _handleCloseAttempt(context.read<VideoProvider>()),
            style: IconButton.styleFrom(
              backgroundColor:
                  themeData.scaffoldBackgroundColor.withValues(alpha: 0.35),
              foregroundColor: themeData.canvasColor,
            ),
            icon: const Icon(Icons.close, size: 20),
          ),
        ),
      ],
    );
  }

  Widget _buildProgressIndicator(ThemeData themeData) {
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: _isMobile ? 14 : 24, vertical: _isMobile ? 12 : 16),
      child: Row(
        children: List.generate(_totalSteps, (index) {
          final isActive = index <= _currentPage;
          return Expanded(
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: isActive
                          ? themeData.primaryColor
                          : themeData.dividerColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                if (index < _lastPageIndex) const SizedBox(width: 8),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _buildFooter(ThemeData themeData, VideoProvider provider) {
    return Container(
      padding: EdgeInsets.all(_isMobile ? 14 : 24),
      decoration: BoxDecoration(
        color: themeData.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(20),
          bottomRight: Radius.circular(20),
        ),
      ),
      child: Row(
        children: [
          if (_currentPage > 0)
            Expanded(
              child: OutlinedButton(
                onPressed: _previousPage,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  side: BorderSide(color: themeData.primaryColor),
                  foregroundColor: themeData.primaryColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text("Previous"),
              ),
            ),
          if (_currentPage > 0) const SizedBox(width: 16),
          TextButton.icon(
            onPressed: _isSubmitting
                ? null
                : () async {
                    final saved = await provider.saveAsDraft(
                      currentStep: _currentPage,
                      formType: 'editMovie',
                      editContentId: widget.movie.id!,
                    );
                    if (!mounted) return;
                    if (saved != null) {
                      CustomToast.show(
                        context,
                        "Draft saved locally.",
                        isSuccess: true,
                      );
                    }
                  },
            icon: const Icon(Icons.bookmark_outline, size: 18),
            label: const Text("Save Draft"),
            style: TextButton.styleFrom(
              foregroundColor: themeData.canvasColor.withOpacity(0.8),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton(
              onPressed: _isSubmitting
                  ? null
                  : () => _handleButtonPress(provider, themeData),
              style: ElevatedButton.styleFrom(
                backgroundColor: themeData.primaryColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _isSubmitting && _currentPage == _lastPageIndex
                  ? const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(width: 8),
                        Text("Saving changes..."),
                      ],
                    )
                  : Text(
                      _currentPage == _lastPageIndex ? "Save Changes" : "Next"),
            ),
          ),
        ],
      ),
    );
  }

  void _handleButtonPress(VideoProvider provider, ThemeData themeData) {
    if (_currentPage == 0) {
      if (!_validatePageOne(provider)) return;
      _nextPage();
      return;
    }

    if (_currentPage == 1) {
      if (!_validatePageTwo(provider)) return;
      _syncFeaturedFlag(provider);
      _nextPage();
      return;
    }

    if (!_validatePageThree(provider)) return;
    _handleAdd(provider, themeData, widget.movie.id!);
  }

  bool _validatePageOne(VideoProvider provider) {
    if (provider.titleController.text.trim().isEmpty) {
      CustomToast.show(context, "Please enter movie title", isSuccess: false);
      return false;
    }
    return true;
  }

  bool _validatePageTwo(VideoProvider provider) {
    final priceText = provider.priceController.text.trim();
    if (priceText.isEmpty || (double.tryParse(priceText) ?? -1) < 0) {
      CustomToast.show(context, "Please enter a valid price", isSuccess: false);
      return false;
    }
    return true;
  }

  bool _validatePageThree(VideoProvider provider) {
    if (_isMovie) {
      final movieUrl = provider.movieUrlController.text.trim();
      if (movieUrl.isEmpty) {
        CustomToast.show(context, "Please upload movie file", isSuccess: false);
        return false;
      }
    }
    return true;
  }

  void _syncFeaturedFlag(VideoProvider provider) {
    try {
      final releaseDate = provider.releaseDateController.text.trim();
      if (releaseDate.isNotEmpty) {
        final targetDate = DateTime.parse(releaseDate);
        provider.toggleFeatured(targetDate.isAfter(DateTime.now()));
      }
    } catch (_) {}
  }

  Future<void> _handleAdd(
      VideoProvider provider, ThemeData selectedThemeData, int movieId) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      Content? content = await provider.editContent(context, movieId);
      if (!mounted) return;
      if (content != null) {
        final contentId = content.id ?? movieId;
        // Updates existing members, deletes removed ones and inserts only
        // new ones (always run: removing every member must also be saved).
        final castSaved = await provider.syncCastAndCrewForContent(context,
            contentId: contentId);
        if (!mounted) return;
        if (!castSaved) return;
        CustomToast.show(
          context,
          "${ContentTypeValue.displayLabel(widget.movie.type)} updated successfully.",
          isSuccess: true,
        );
        Navigator.of(context).pop(true);
      } else {
        CustomToast.show(
          context,
          "Failed to update movie.",
          isSuccess: false,
        );
      }
    } catch (e) {
      if (mounted) {
        CustomToast.show(
          context,
          "Error saving changes: $e",
          isSuccess: false,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }
}
