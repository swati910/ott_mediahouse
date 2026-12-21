import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:universal_html/html.dart' as html;

import '../../config/routes/app_routes.dart';

class TrailerPage extends StatefulWidget {
  final String trailerUrl;

  /// Shows a Back button over the player. Pass true when the page is pushed
  /// full-screen; leave false where the player is embedded (tabs, dialogs).
  final bool showBackButton;

  const TrailerPage({
    super.key,
    required this.trailerUrl,
    this.showBackButton = false,
  });

  @override
  State<TrailerPage> createState() => _TrailerPageState();
}

class _TrailerPageState extends State<TrailerPage> with WidgetsBindingObserver {
  late final Player _player;
  late final VideoController _videoController;
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  bool _hasPlayer = false;
  bool _isMuted = false;
  bool _isReady = false;
  bool _wasPlayingBeforeBackground = false;
  String? _errorMessage;

  // HLS playlists returned by a just-completed upload are published only after
  // the backend finishes transcoding; until then the CDN answers 403 (an XML
  // body the browser cannot parse). While no media has loaded yet, a load
  // error on an HLS URL is treated as "still processing" and retried.
  static const int _maxProcessingRetries = 45; // ~14 minutes in total
  bool _isProcessing = false;
  bool _hasLoadedMedia = false;
  int _processingRetries = 0;
  int _loadGeneration = 0;
  Timer? _retryTimer;

  static bool _isHlsUrl(String url) =>
      (Uri.tryParse(url)?.path ?? url).toLowerCase().endsWith('.m3u8');

  static Duration _retryDelay(int attempt) =>
      Duration(seconds: (5 + 5 * attempt).clamp(5, 20));

  void _handleLoadError(String error) {
    if (!mounted) return;
    final url = widget.trailerUrl.trim();
    if (!_hasLoadedMedia &&
        _isHlsUrl(url) &&
        _processingRetries < _maxProcessingRetries) {
      final generation = _loadGeneration;
      final delay = _retryDelay(_processingRetries);
      _processingRetries++;
      debugPrint('[TrailerPage] HLS not available yet ($error); '
          'retry $_processingRetries/$_maxProcessingRetries in '
          '${delay.inSeconds}s');
      setState(() {
        _isProcessing = true;
        _errorMessage = null;
      });
      _retryTimer?.cancel();
      _retryTimer = Timer(delay, () {
        if (!mounted || generation != _loadGeneration) return;
        _openMedia(url);
      });
      return;
    }
    setState(() {
      _isProcessing = false;
      _errorMessage = _isHlsUrl(url) && !_hasLoadedMedia
          ? 'This video is not available yet. It may still be processing '
              'after upload. Please try again in a few minutes.'
          : error;
    });
  }

  Future<void> _openMedia(String url) async {
    try {
      await _player.open(Media(url), play: false);
      if (!mounted) return;
      setState(() => _isReady = true);
    } catch (_) {
      _handleLoadError('Unable to load the media. Please try again.');
    }
  }

  /// Restarts loading [url] from scratch (new source or manual retry).
  void _resetLoadState() {
    _retryTimer?.cancel();
    _loadGeneration++;
    _processingRetries = 0;
    _hasLoadedMedia = false;
    _isProcessing = false;
  }

  void _retryNow() {
    final url = widget.trailerUrl.trim();
    _resetLoadState();
    setState(() {
      _errorMessage = null;
      _isReady = false;
    });
    if (_hasPlayer) {
      _openMedia(url);
    } else {
      _initializePlayer();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializePlayer();
  }

  Future<void> _initializePlayer() async {
    final url = widget.trailerUrl.trim();
    if (url.isEmpty) {
      setState(() {
        _errorMessage = 'Video URL is not available.';
      });
      return;
    }

    try {
      _player = Player(
        configuration: const PlayerConfiguration(
          title: 'OTT Production House Player',
          bufferSize: 64 * 1024 * 1024,
        ),
      );
      _videoController = VideoController(
        _player,
        configuration: const VideoControllerConfiguration(
          enableHardwareAcceleration: true,
        ),
      );
      _hasPlayer = true;

      _subscriptions.add(
        _player.stream.error.listen(_handleLoadError),
      );

      _subscriptions.add(
        _player.stream.duration.listen((duration) {
          if (duration <= Duration.zero || !mounted) return;
          _hasLoadedMedia = true;
          if (_isProcessing) {
            _retryTimer?.cancel();
            setState(() => _isProcessing = false);
          }
        }),
      );

      _subscriptions.add(
        _player.stream.playing.listen((playing) {
          if (mounted) setState(() {});
        }),
      );

      // media_kit keeps compatibility with MP4, HLS (.m3u8), DASH, audio-only
      // URLs, embedded subtitle tracks, and remote HTTP/HTTPS media.
      await _player.setVolume(100);
      await _openMedia(url);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Unable to load the media. Please try again.';
      });
    }
  }

  /// A new URL (e.g. after a trailer was replaced) must load the new media
  /// instead of continuing to play the previous one.
  @override
  void didUpdateWidget(covariant TrailerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final url = widget.trailerUrl.trim();
    if (url == oldWidget.trailerUrl.trim()) return;
    _resetLoadState();
    if (!_hasPlayer) {
      setState(() => _errorMessage = null);
      _initializePlayer();
      return;
    }
    _reloadMedia(url);
  }

  Future<void> _reloadMedia(String url) async {
    if (url.isEmpty) {
      await _player.stop();
      if (!mounted) return;
      setState(() => _errorMessage = 'Video URL is not available.');
      return;
    }
    setState(() {
      _isReady = false;
      _errorMessage = null;
    });
    await _player.stop();
    await _openMedia(url);
  }

  /// Back to the previous screen (its state is preserved); when the page was
  /// opened without a previous screen, go to the content home instead.
  void _goBack() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      navigator.pushNamedAndRemoveUntil(AppRoutes.home, (_) => false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_isReady) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _wasPlayingBeforeBackground = _player.state.playing;
      _player.pause();
    } else if (state == AppLifecycleState.resumed &&
        _wasPlayingBeforeBackground) {
      _wasPlayingBeforeBackground = false;
      _player.play();
    }
  }

  Future<void> _seekForward() async {
    final position = _player.state.position;
    final duration = _player.state.duration;
    final target = position + const Duration(seconds: 10);
    await _player.seek(
        duration > Duration.zero && target > duration ? duration : target);
  }

  Future<void> _seekBackward() async {
    final position = _player.state.position;
    final target = position - const Duration(seconds: 10);
    await _player.seek(target.isNegative ? Duration.zero : target);
  }

  Future<void> _toggleMute() async {
    final muted = !_isMuted;
    await _player.setVolume(muted ? 0 : 100);
    if (!mounted) return;
    setState(() {
      _isMuted = muted;
    });
  }

  Future<void> _setPlaybackSpeed(double speed) async {
    await _player.setRate(speed);
    if (mounted) setState(() {});
  }

  void _downloadVideo() {
    html.AnchorElement(href: widget.trailerUrl)
      ..target = 'blank'
      ..download = widget.trailerUrl.split('/').last
      ..click();
  }

  Future<void> _enterFullscreen() async {
    await defaultEnterNativeFullscreen();
  }

  Future<void> _exitFullscreen() async {
    await defaultExitNativeFullscreen();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _retryTimer?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    if (_hasPlayer) {
      unawaited(_player.dispose());
    }
    unawaited(_exitFullscreen());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final body = Column(
      children: [
        Expanded(
          child: Center(
            child: _buildPlayerSurface(theme),
          ),
        ),
        Offstage(child: _buildControlBar(theme)),
      ],
    );

    return Scaffold(
      backgroundColor: Colors.black,
      body: widget.showBackButton
          ? Stack(
              // Every child is positioned, so the Stack takes the full body
              // size. (With the Back button as the only non-positioned
              // child, the Stack shrank to the button's ~106x56 and the
              // player was squeezed into it: black page + 56px overflow.)
              children: [
                Positioned.fill(child: body),
                Positioned(
                  top: 0,
                  left: 0,
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Material(
                        color: Colors.black.withValues(alpha: 0.55),
                        shape: const StadiumBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: _goBack,
                          child: const Padding(
                            padding: EdgeInsets.fromLTRB(10, 8, 16, 8),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.arrow_back, color: Colors.white),
                                SizedBox(width: 6),
                                Text(
                                  'Back',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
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
            )
          : body,
    );
  }

  Widget _buildPlayerSurface(ThemeData theme) {
    if (_errorMessage != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: _retryNow,
              icon: const Icon(Icons.refresh, color: Colors.white),
              label: const Text(
                'Try again',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      );
    }

    if (_isProcessing) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: theme.primaryColor),
            const SizedBox(height: 16),
            const Text(
              'Video is still processing after upload.\n'
              'It will start automatically when it is ready.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white),
            ),
          ],
        ),
      );
    }

    if (!_isReady) {
      return CircularProgressIndicator(color: theme.primaryColor);
    }

    return MaterialVideoControlsTheme(
      normal: MaterialVideoControlsThemeData(
        seekBarPositionColor: theme.primaryColor,
        seekBarThumbColor: theme.primaryColor,
        bufferingIndicatorBuilder: (_) => CircularProgressIndicator(
          color: theme.primaryColor,
        ),
      ),
      fullscreen: MaterialVideoControlsThemeData(
        seekBarPositionColor: theme.primaryColor,
        seekBarThumbColor: theme.primaryColor,
        bufferingIndicatorBuilder: (_) => CircularProgressIndicator(
          color: theme.primaryColor,
        ),
      ),
      child: Video(
        controller: _videoController,
        fit: BoxFit.contain,
        controls: AdaptiveVideoControls,
        wakelock: true,
        pauseUponEnteringBackgroundMode: true,
        resumeUponEnteringForegroundMode: false,
        onEnterFullscreen: _enterFullscreen,
        onExitFullscreen: _exitFullscreen,
        subtitleViewConfiguration: const SubtitleViewConfiguration(
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w600,
            shadows: [
              Shadow(color: Colors.black, blurRadius: 4),
            ],
          ),
          padding: EdgeInsets.only(bottom: 24),
        ),
      ),
    );
  }

  Widget _buildControlBar(ThemeData theme) {
    if (!_isReady || _errorMessage != null) {
      return const SizedBox.shrink();
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            IconButton(
              tooltip: 'Back 10 seconds',
              icon: const Icon(Icons.replay_10, color: Colors.blue),
              onPressed: _seekBackward,
            ),
            IconButton(
              tooltip: _isMuted ? 'Unmute' : 'Mute',
              icon: Icon(
                _isMuted ? Icons.volume_off : Icons.volume_up,
                color: Colors.blue,
              ),
              onPressed: _toggleMute,
            ),
            IconButton(
              tooltip: 'Forward 10 seconds',
              icon: const Icon(Icons.forward_10, color: Colors.blue),
              onPressed: _seekForward,
            ),
            Visibility(
              visible: false,
              maintainState: true,
              child: ElevatedButton.icon(
                onPressed: _downloadVideo,
                icon: const Icon(Icons.download),
                label: const Text("Download"),
              ),
            ),
            StreamBuilder<double>(
              stream: _player.stream.rate,
              initialData: _player.state.rate,
              builder: (context, snapshot) {
                final currentSpeed = _normalizedSpeed(snapshot.data ?? 1.0);
                return DropdownButton<double>(
                  dropdownColor: theme.cardColor,
                  value: currentSpeed,
                  items: const [0.5, 1.0, 1.5, 2.0].map((speed) {
                    return DropdownMenuItem(
                      value: speed,
                      child: Text(
                        "$speed",
                        style: TextStyle(color: theme.canvasColor),
                      ),
                    );
                  }).toList(),
                  onChanged: (speed) {
                    if (speed != null) {
                      _setPlaybackSpeed(speed);
                    }
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  double _normalizedSpeed(double speed) {
    const speeds = [0.5, 1.0, 1.5, 2.0];
    return speeds.contains(speed) ? speed : 1.0;
  }
}
