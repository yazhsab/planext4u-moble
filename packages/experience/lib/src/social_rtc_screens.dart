import 'dart:async';
import 'package:flutter/material.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'phase5.dart';
import 'social_rtc.dart';

final class SocialPeerCallPage extends StatefulWidget {
  const SocialPeerCallPage({
    required this.controller,
    required this.initialCall,
    required this.peer,
    required this.incoming,
    super.key,
  });
  final Phase5Controller controller;
  final SocialCall initialCall;
  final SocialRtcPeer peer;
  final bool incoming;
  @override
  State<SocialPeerCallPage> createState() => _SocialPeerCallPageState();
}

class _SocialPeerCallPageState extends State<SocialPeerCallPage>
    with WidgetsBindingObserver {
  late final SocialRtcCallController? _session = widget.controller
      .createRtcCall(
        call: widget.initialCall,
        peer: widget.peer,
        incoming: widget.incoming,
      );
  SocialRtcCallController get _call => _session!;
  bool _allowPop = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _session?.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Native permission prompts can briefly make iOS inactive while the app
    // remains visible. Stop capture when the app actually leaves foreground.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      unawaited(_session?.end() ?? Future<void>.value());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session?.removeListener(_changed);
    _session?.dispose();
    if (_session == null) unawaited(widget.peer.close());
    super.dispose();
  }

  Future<void> _end() async {
    await _call.end();
    if (!mounted) return;
    setState(() => _allowPop = true);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    if (_session == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Call unavailable')),
        body: const Center(
          child: Text('End the current call before accepting another.'),
        ),
      );
    }
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) unawaited(_end());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            '${widget.initialCall.kind == 'VIDEO' ? 'Video' : 'Audio'} call',
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Text(
                    widget.incoming && !_call.accepted
                        ? 'Incoming call'
                        : switch (_call.mediaState) {
                            SocialPeerState.preparing => 'Ready to connect',
                            SocialPeerState.connecting => 'Connecting',
                            SocialPeerState.connected => 'Connected',
                            SocialPeerState.failed => 'Connection failed',
                            SocialPeerState.closed => 'Call ended',
                          },
                    key: const ValueKey('social-peer-call-state'),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  if (!_call.accepted)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'Accepting enables your microphone and, for video calls, your camera. Leaving the app stops capture.',
                      ),
                    ),
                  if (_call.busy)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: CircularProgressIndicator(),
                    ),
                  if (_call.accepted && widget.initialCall.kind == 'VIDEO') ...[
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 280,
                      child:
                          widget.peer.remoteVideo ??
                          const Center(child: Text('Waiting for remote video')),
                    ),
                    SizedBox(
                      height: 140,
                      child: widget.peer.localVideo ?? const SizedBox.shrink(),
                    ),
                  ],
                  if (_call.message != null)
                    Semantics(liveRegion: true, child: Text(_call.message!)),
                  const SizedBox(height: 24),
                  if (!_call.accepted && !_call.closed)
                    FilledButton.icon(
                      key: const ValueKey('social-peer-accept'),
                      onPressed: _call.busy ? null : _call.connect,
                      icon: const Icon(Icons.call),
                      label: Text(
                        widget.incoming ? 'Accept call' : 'Connect securely',
                      ),
                    ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const ValueKey('social-peer-end'),
                    onPressed: _end,
                    icon: const Icon(Icons.call_end),
                    label: Text(_call.closed ? 'Close' : 'End call'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Polls only while the authenticated app is foregrounded. It never starts
/// microphone/camera capture; opening and accepting an incoming call is explicit.
final class SocialIncomingCallBanner extends StatefulWidget {
  const SocialIncomingCallBanner({
    required this.controller,
    required this.onOpen,
    required this.child,
    super.key,
  });
  final Phase5Controller controller;
  final Future<void> Function(SocialCall call) onOpen;
  final Widget child;
  @override
  State<SocialIncomingCallBanner> createState() =>
      _SocialIncomingCallBannerState();
}

class _SocialIncomingCallBannerState extends State<SocialIncomingCallBanner>
    with WidgetsBindingObserver {
  Timer? _timer;
  ApiCancellationToken? _request;
  List<SocialCall> _incoming = [];
  bool _opening = false, _declining = false;
  late bool _foreground;
  int _generation = 0;
  int _retrySeconds = 5;

  static const _ringingInterval = Duration(seconds: 3);
  static const _disabledInterval = Duration(minutes: 2);

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    final lifecycle = binding.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    binding.addObserver(this);
    _schedule(Duration.zero);
  }

  @override
  void didUpdateWidget(covariant SocialIncomingCallBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.controller, widget.controller)) return;
    _invalidate();
    _incoming = [];
    _opening = _declining = false;
    _retrySeconds = 5;
    _schedule(Duration.zero);
  }

  void _invalidate() {
    _generation++;
    _timer?.cancel();
    _request?.cancel();
    _request = null;
  }

  bool _current(int generation) =>
      mounted && _foreground && generation == _generation;

  void _schedule(Duration delay) {
    _timer?.cancel();
    if (!_foreground || widget.controller.callRelay == null) return;
    _timer = Timer(delay, () => unawaited(_poll()));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (_foreground == foreground) return;
    _foreground = foreground;
    _invalidate();
    if (_foreground) {
      _retrySeconds = 5;
      _schedule(Duration.zero);
    } else {
      if (mounted) setState(() => _incoming = []);
    }
  }

  Future<void> _poll() async {
    if (_request != null || _opening || _declining || !_foreground) return;
    final controller = widget.controller;
    if (controller.hasActiveRtcCall) {
      if (_incoming.isNotEmpty) setState(() => _incoming = []);
      _schedule(_ringingInterval);
      return;
    }
    final remote = controller.callRelay;
    if (remote == null) return;
    final generation = _generation;
    final request = ApiCancellationToken();
    _request = request;
    Duration? interval;
    try {
      final inbox = await remote.incomingCalls(cancellationToken: request);
      if (!_current(generation)) return;
      _retrySeconds = 5;
      controller.updateCallingAvailability(
        inbox.callingAvailable
            ? SocialCallingAvailability.available
            : SocialCallingAvailability.disabled,
      );
      final now = DateTime.now().toUtc();
      setState(() {
        _incoming = controller.hasActiveRtcCall
            ? []
            : inbox.items
                  .where(
                    (call) =>
                        call.status == 'RINGING' && call.expiresAt.isAfter(now),
                  )
                  .toList();
      });
      interval = inbox.callingAvailable ? _ringingInterval : _disabledInterval;
    } catch (error) {
      if (!_current(generation)) return;
      controller.updateCallingAvailability(
        SocialCallingAvailability.unavailable,
      );
      if (_incoming.isNotEmpty) setState(() => _incoming = []);
      if (error is! ApiAuthenticationFailure &&
          error is! ApiAuthorizationFailure) {
        _retrySeconds = _retrySeconds >= 30 ? 60 : _retrySeconds * 2;
        interval = Duration(seconds: _retrySeconds);
        final retryAfter = error is ApiRateLimitFailure
            ? error.retryAfter
            : null;
        if (retryAfter != null && retryAfter > interval) interval = retryAfter;
      }
    } finally {
      if (identical(_request, request)) _request = null;
      if (_current(generation) && interval != null) _schedule(interval);
    }
  }

  Future<void> _open(SocialCall call) async {
    if (_opening ||
        _declining ||
        !_foreground ||
        !call.expiresAt.isAfter(DateTime.now().toUtc())) {
      return;
    }
    final controller = widget.controller;
    _invalidate();
    setState(() => _opening = true);
    try {
      await widget.onOpen(call);
    } finally {
      if (mounted && identical(widget.controller, controller)) {
        setState(() {
          _opening = false;
          _incoming = [];
        });
        _schedule(Duration.zero);
      }
    }
  }

  Future<void> _decline(SocialCall call) async {
    if (_opening ||
        _declining ||
        !_foreground ||
        !call.expiresAt.isAfter(DateTime.now().toUtc())) {
      return;
    }
    final controller = widget.controller;
    _invalidate();
    setState(() => _declining = true);
    try {
      await controller.callRelay?.sendCallFrame(
        call.id,
        'END',
        '',
        IdempotencyKey.generate(),
      );
      if (mounted && identical(widget.controller, controller)) {
        setState(() => _incoming.removeWhere((item) => item.id == call.id));
      }
    } catch (_) {
      // The next inbox read reconciles an ambiguous decline with server state.
    } finally {
      if (mounted && identical(widget.controller, controller)) {
        setState(() => _declining = false);
        _schedule(_ringingInterval);
      }
    }
  }

  @override
  void dispose() {
    _invalidate();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      widget.child,
      if (_incoming.isNotEmpty && !_opening)
        Positioned(
          top: 0,
          left: 12,
          right: 12,
          child: SafeArea(
            child: Material(
              elevation: 8,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Incoming ${_incoming.first.kind.toLowerCase()} call'),
                    TextButton(
                      onPressed: _declining
                          ? null
                          : () => _decline(_incoming.first),
                      child: const Text('Decline'),
                    ),
                    FilledButton(
                      key: const ValueKey('social-incoming-open'),
                      onPressed: _declining
                          ? null
                          : () => _open(_incoming.first),
                      child: const Text('View call'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
