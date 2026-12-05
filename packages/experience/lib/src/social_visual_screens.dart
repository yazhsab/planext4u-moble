import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'social_creator.dart';
import 'social_creator_tracking.dart';
import 'package:video_player/video_player.dart';
import 'social_visual.dart';

abstract class SocialVisualPlayback {
  Future<void> initialize();
  Future<void> play();
  Future<void> pause();
  bool get playing;
  Duration get duration;
  Size get size;
  Widget view();
  void dispose();
}

abstract interface class SocialVisualPlaybackPosition {
  Duration get position;
}

final class _NetworkVisualPlayback
    implements SocialVisualPlayback, SocialVisualPlaybackPosition {
  _NetworkVisualPlayback(Uri url)
    : _controller = VideoPlayerController.networkUrl(url);
  final VideoPlayerController _controller;
  bool _disposed = false;
  @override
  Future<void> initialize() => _controller.initialize();
  @override
  Future<void> play() => _controller.play();
  @override
  Future<void> pause() => _controller.pause();
  @override
  bool get playing => _controller.value.isPlaying;
  @override
  Duration get position => _controller.value.position;
  @override
  Duration get duration => _controller.value.duration;
  @override
  Size get size => _controller.value.size;
  @override
  Widget view() => VideoPlayer(_controller);
  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_controller.dispose());
  }
}

/// No URL is resolved until the viewer is foreground, visible, and opened by
/// the user. A route/lifecycle/expiry change invalidates all in-flight results.
final class SocialVisualMedia extends StatefulWidget {
  const SocialVisualMedia({
    required this.remote,
    required this.assetId,
    this.postId = '',
    this.ephemeralId = '',
    this.sourceKind = '',
    this.telemetry,
    this.visible = true,
    this.autoOpen = false,
    this.playbackFactory,
    this.clock,
    super.key,
  });
  final SocialVisualRemote? remote;
  final String assetId, postId, ephemeralId, sourceKind;
  final SocialQualifiedViewRemote? telemetry;
  final bool visible, autoOpen;
  final SocialVisualPlayback Function(Uri)? playbackFactory;
  final DateTime Function()? clock;
  @override
  State<SocialVisualMedia> createState() => _SocialVisualMediaState();
}

class _SocialVisualMediaState extends State<SocialVisualMedia>
    with WidgetsBindingObserver {
  SocialVisualPresentation? _presentation;
  SocialQualifiedViewTracker? _viewTracker;
  bool _imageReady = false;
  final _visualBounds = GlobalKey();
  SocialVisualPlayback? _player;
  final Expando<bool> _released = Expando<bool>();
  Timer? _expiry;
  int _generation = 0;
  bool _foreground = true, _busy = false, _autoAttempted = false;
  String? _message;
  DateTime get _now => widget.clock?.call().toUtc() ?? DateTime.now().toUtc();
  bool get _visible =>
      widget.visible &&
      _foreground &&
      TickerMode.valuesOf(context).enabled &&
      (ModalRoute.of(context)?.isCurrent ?? true);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_visible) {
      _clear();
    } else {
      _scheduleAutoOpen();
    }
  }

  @override
  void didUpdateWidget(covariant SocialVisualMedia oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.visible ||
        oldWidget.assetId != widget.assetId ||
        oldWidget.postId != widget.postId ||
        oldWidget.ephemeralId != widget.ephemeralId ||
        oldWidget.remote != widget.remote) {
      _clear();
    }
    if (!widget.visible) {
      _autoAttempted = false;
    }
    _scheduleAutoOpen();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) _clear();
    if (mounted) setState(() {});
  }

  void _disposePlayer(SocialVisualPlayback? player) {
    if (player != null && _released[player] != true) {
      _released[player] = true;
      player.dispose();
    }
  }

  void _clear({String? message}) {
    _generation++;
    _viewTracker?.dispose();
    _viewTracker = null;
    _imageReady = false;
    _expiry?.cancel();
    _expiry = null;
    final old = _presentation;
    _presentation = null;
    _busy = false;
    _message = message;
    _disposePlayer(_player);
    _player = null;
    if (old != null && !old.isVideo) {
      unawaited(NetworkImage(old.url.toString()).evict());
    }
  }

  void _scheduleAutoOpen() {
    if (!widget.autoOpen || _autoAttempted || !_visible) return;
    _autoAttempted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _visible) unawaited(_open());
    });
  }

  Future<void> _open() async {
    final remote = widget.remote;
    if (!_visible ||
        _busy ||
        remote == null ||
        widget.assetId.isEmpty ||
        widget.postId.isEmpty == widget.ephemeralId.isEmpty) {
      return;
    }
    _clear();
    final generation = _generation;
    setState(() {
      _busy = true;
      _message = null;
    });
    SocialVisualPlayback? player;
    try {
      final value = widget.postId.isNotEmpty
          ? await remote.resolvePostVisual(widget.postId, widget.assetId)
          : await remote.resolveEphemeralVisual(
              widget.ephemeralId,
              widget.assetId,
            );
      if (!mounted || generation != _generation || !_visible) return;
      if (value.assetId != widget.assetId || !value.usableAt(_now)) {
        throw const FormatException('This media has expired.');
      }
      _presentation = value;
      _expiry = Timer(value.expiresAt.difference(_now), () {
        if (!mounted || generation != _generation) return;
        setState(
          () => _clear(
            message: 'Media access expired. Open it again to continue.',
          ),
        );
      });
      if (value.isVideo) {
        player = (widget.playbackFactory ?? _NetworkVisualPlayback.new)(
          value.url,
        );
        _player = player;
        await player.initialize();
        if (!mounted ||
            generation != _generation ||
            !_visible ||
            !value.usableAt(_now)) {
          _disposePlayer(player);
          return;
        }
        if (player.size.width.round() != value.width ||
            player.size.height.round() != value.height ||
            player.duration <= Duration.zero ||
            player.duration > const Duration(seconds: 121) ||
            (player.duration.inMilliseconds - value.durationMs).abs() > 1500) {
          throw const FormatException('This video could not be verified.');
        }
      }
      if (mounted && generation == _generation) setState(() => _busy = false);
    } catch (_) {
      _disposePlayer(player);
      if (mounted && generation == _generation) {
        setState(
          () => _clear(
            message: 'This media is unavailable. Try opening it again.',
          ),
        );
      }
    }
  }

  Future<void> _togglePlayback() async {
    final player = _player, value = _presentation;
    if (player == null || value == null || !_visible || !value.usableAt(_now)) {
      setState(
        () =>
            _clear(message: 'Media access expired. Open it again to continue.'),
      );
      return;
    }
    try {
      if (player.playing) {
        await player.pause();
      } else {
        await player.play();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _clear(message: 'Video playback is unavailable.'));
      }
      return;
    }
    if (player.playing) {
      _activateTelemetry();
    } else {
      _viewTracker?.suspend();
    }
    if (mounted) setState(() {});
  }

  bool _actuallyVisible() {
    if (!mounted || !_visible) return false;
    final box = _visualBounds.currentContext?.findRenderObject();
    if (box is! RenderBox ||
        !box.attached ||
        !box.hasSize ||
        box.size.isEmpty) {
      return false;
    }
    try {
      final bounds = box.localToGlobal(Offset.zero) & box.size;
      final size = MediaQuery.sizeOf(context);
      var clip = Offset.zero & size;
      RenderObject? ancestor = box.parent;
      while (ancestor != null) {
        final candidate = ancestor;
        if (candidate is RenderBox &&
            candidate.hasSize &&
            ancestor is RenderAbstractViewport) {
          clip = clip.intersect(
            candidate.localToGlobal(Offset.zero) & candidate.size,
          );
        }
        ancestor = ancestor.parent;
      }
      final seen = bounds.intersect(clip);
      return !seen.isEmpty &&
          seen.width * seen.height >= bounds.width * bounds.height * .5;
    } catch (_) {
      return false;
    }
  }

  SocialViewEvidence? _viewEvidence() {
    final value = _presentation;
    if (value == null ||
        _busy ||
        !value.usableAt(_now) ||
        !_actuallyVisible()) {
      return null;
    }
    if (!value.isVideo) {
      return _imageReady
          ? const SocialViewEvidence(
              visible: true,
              video: false,
              playing: false,
              positionMs: 0,
            )
          : null;
    }
    final player = _player;
    if (player is! SocialVisualPlaybackPosition ||
        player == null ||
        !player.playing) {
      return null;
    }
    return SocialViewEvidence(
      visible: true,
      video: true,
      playing: player.playing,
      positionMs:
          (player as SocialVisualPlaybackPosition).position.inMilliseconds,
    );
  }

  void _activateTelemetry() {
    final sourceKind = widget.postId.isNotEmpty ? 'POST' : widget.sourceKind;
    final sourceId = widget.postId.isNotEmpty
        ? widget.postId
        : widget.ephemeralId;
    final remote =
        widget.telemetry ??
        (widget.remote is SocialTelemetryProvider
            ? (widget.remote as SocialTelemetryProvider).socialTelemetry
            : null);
    if (remote == null ||
        !const {'POST', 'REEL', 'STORY'}.contains(sourceKind) ||
        _viewEvidence()?.usable != true) {
      return;
    }
    _viewTracker ??= SocialQualifiedViewTracker(
      remote: remote,
      sourceKind: sourceKind,
      sourceId: sourceId,
      evidence: _viewEvidence,
      clock: () => _now,
    );
    _viewTracker!.activate();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    final value = _presentation;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_busy)
          const Padding(
            padding: EdgeInsets.all(24),
            child: CircularProgressIndicator(),
          ),
        if (!_busy && value != null)
          AspectRatio(
            key: _visualBounds,
            aspectRatio: value.width / value.height,
            child: value.isVideo
                ? _player!.view()
                : Image.network(
                    value.url.toString(),
                    fit: BoxFit.contain,
                    semanticLabel: 'Post photo',
                    frameBuilder: (context, child, frame, synchronous) {
                      if ((frame != null || synchronous) && !_imageReady) {
                        final generation = _generation;
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!mounted || generation != _generation) return;
                          _imageReady = true;
                          _activateTelemetry();
                        });
                      }
                      return child;
                    },
                    errorBuilder: (_, _, _) {
                      _imageReady = false;
                      _viewTracker?.suspend();
                      return const Center(
                        child: Text('This photo is unavailable.'),
                      );
                    },
                  ),
          ),
        if (value?.isVideo == true && !_busy)
          IconButton(
            key: const ValueKey('social-visual-play'),
            tooltip: _player!.playing ? 'Pause video' : 'Play video',
            onPressed: _togglePlayback,
            icon: Icon(
              _player!.playing ? Icons.pause_circle : Icons.play_circle,
            ),
          ),
        if (_message != null)
          Padding(padding: const EdgeInsets.all(12), child: Text(_message!)),
        if (value == null && !_busy)
          OutlinedButton.icon(
            key: const ValueKey('social-visual-open'),
            onPressed: widget.remote == null ? null : _open,
            icon: const Icon(Icons.perm_media_outlined),
            label: const Text('Open photo or video'),
          ),
      ],
    );
  }
}

final class SocialPostMediaButton extends StatelessWidget {
  const SocialPostMediaButton({
    required this.remote,
    required this.postId,
    required this.assetIds,
    super.key,
  });
  final SocialVisualRemote? remote;
  final String postId;
  final List<String> assetIds;
  @override
  Widget build(BuildContext context) => assetIds.isEmpty
      ? const SizedBox.shrink()
      : OutlinedButton.icon(
          icon: const Icon(Icons.perm_media_outlined),
          label: Text(
            assetIds.length == 1
                ? 'View photo or video'
                : 'View ${assetIds.length} photos and videos',
          ),
          onPressed: remote == null
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SocialVisualGallery(
                      remote: remote!,
                      postId: postId,
                      assetIds: assetIds,
                    ),
                  ),
                ),
        );
}

final class SocialVisualGallery extends StatefulWidget {
  const SocialVisualGallery({
    required this.remote,
    required this.assetIds,
    this.postId = '',
    this.ephemeralId = '',
    this.sourceKind = '',
    super.key,
  });
  final SocialVisualRemote remote;
  final List<String> assetIds;
  final String postId, ephemeralId, sourceKind;
  @override
  State<SocialVisualGallery> createState() => _SocialVisualGalleryState();
}

class _SocialVisualGalleryState extends State<SocialVisualGallery> {
  int _selected = 0;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('Media ${_selected + 1} of ${widget.assetIds.length}'),
    ),
    body: PageView.builder(
      itemCount: widget.assetIds.length,
      onPageChanged: (value) => setState(() => _selected = value),
      itemBuilder: (_, index) => Center(
        child: SingleChildScrollView(
          child: SocialVisualMedia(
            key: ValueKey(
              '${widget.postId}:${widget.ephemeralId}:${widget.assetIds[index]}',
            ),
            remote: widget.remote,
            assetId: widget.assetIds[index],
            postId: widget.postId,
            ephemeralId: widget.ephemeralId,
            sourceKind: widget.sourceKind,
            visible: index == _selected,
            autoOpen: true,
          ),
        ),
      ),
    ),
  );
}
