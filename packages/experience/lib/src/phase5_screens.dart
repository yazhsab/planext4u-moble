import 'dart:async';

import 'package:flutter/material.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart'
    show ApiCancellationToken, ApiFailure, IdempotencyKey;
import 'package:url_launcher/url_launcher.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

import 'phase5.dart';
import 'emergency_services_notice.dart';
import 'customer_advertising.dart';
import 'social_recipients.dart';
import 'social_recipient_screens.dart';
import 'classified_discovery_widgets.dart';
import 'classified_viewer_location_screen.dart';
import 'classified_profile_fields.dart';
import 'social_visual_screens.dart';
import 'social_library.dart';
import 'social_library_screens.dart';
import 'social_rtc.dart';
export 'social_rtc.dart'
    show SocialRtcOfferProvider, SocialRtcOfferProviderFactory;
import 'social_rtc_screens.dart';
import 'voice_playback.dart';
import 'location.dart';
import 'localization.dart';

abstract interface class MarketplaceLinkLauncher {
  Future<bool> open(Uri uri);
}

final class NativeMarketplaceLinkLauncher implements MarketplaceLinkLauncher {
  const NativeMarketplaceLinkLauncher();
  @override
  Future<bool> open(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);
}

Future<void> _openMarketplaceLink(
  BuildContext context,
  MarketplaceLinkLauncher launcher,
  Uri uri,
) async {
  var opened = false;
  try {
    opened = await launcher.open(uri);
  } catch (_) {
    opened = false;
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'The external app could not be opened. You can use the listing details here and retry.',
        ),
      ),
    );
  }
}

final class CustomerCommunityHubScreen extends StatefulWidget {
  const CustomerCommunityHubScreen({
    required this.controller,
    this.initialTab = 0,
    this.advertisementBuilder,
    this.locationPlatform = const GeolocatorDeviceLocation(),
    this.mediaCoordinator,
    this.rtcProviderFactory,
    this.marketplaceLinkLauncher = const NativeMarketplaceLinkLauncher(),
    super.key,
  });
  final CustomerAdvertisementBuilder? advertisementBuilder;
  final Phase5Controller controller;
  final int initialTab;
  final DeviceLocationPlatform locationPlatform;
  final CommunityMediaCoordinator? mediaCoordinator;
  final SocialRtcOfferProviderFactory? rtcProviderFactory;
  final MarketplaceLinkLauncher marketplaceLinkLauncher;
  @override
  State<CustomerCommunityHubScreen> createState() =>
      _CustomerCommunityHubScreenState();
}

class _CustomerCommunityHubScreenState
    extends State<CustomerCommunityHubScreen> {
  String? _shownMessage;
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    if (widget.controller.state.status == Phase5Status.idle) {
      unawaited(widget.controller.load());
    }
  }

  @override
  void didUpdateWidget(CustomerCommunityHubScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    final message = widget.controller.state.message;
    if (message != null && message != _shownMessage) {
      _shownMessage = message;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(message),
              action: SnackBarAction(
                label: 'Dismiss',
                onPressed: widget.controller.clearMessage,
              ),
            ),
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = Planext4uLocalizations.of(context);
    final state = widget.controller.state;
    return DefaultTabController(
      length: 4,
      initialIndex: widget.initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Community'),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelPadding: const EdgeInsets.symmetric(horizontal: 12),
            tabs: [
              const Tab(icon: Icon(Icons.people_alt_outlined), text: 'Socio+'),
              Tab(
                icon: const Icon(Icons.home_work_outlined),
                text: strings.homesTitle,
              ),
              Tab(
                icon: const Icon(Icons.sell_outlined),
                text: strings.classifiedsTitle,
              ),
              Tab(
                icon: const Icon(Icons.emergency_outlined),
                text: strings.emergencyTitle,
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Refresh community',
              onPressed: state.busy ? null : widget.controller.load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: Planext4uReadingPane(
          maxWidth: 1024,
          child: SafeArea(child: _body(state)),
        ),
      ),
    );
  }

  Widget _body(Phase5State state) {
    final Widget? unavailable = switch (state.status) {
      Phase5Status.loading when state.homes.isEmpty => const Center(
        child: Planext4uStatePanel(
          state: Planext4uViewState.loading,
          title: 'Loading community',
          message: 'Fetching privacy-filtered local services.',
        ),
      ),
      Phase5Status.failure when state.homes.isEmpty => Center(
        child: Planext4uStatePanel(
          state: Planext4uViewState.error,
          title: 'Community is unavailable',
          message: state.message ?? 'Try again.',
          actionLabel: 'Retry',
          onAction: widget.controller.load,
        ),
      ),
      _ => null,
    };
    return TabBarView(
      children: [
        unavailable ??
            _SocioPlusTab(
              controller: widget.controller,
              state: state,
              mediaCoordinator: widget.mediaCoordinator,
              rtcProviderFactory: widget.rtcProviderFactory,
            ),
        unavailable ??
            _HomesTab(
              locationPlatform: widget.locationPlatform,
              linkLauncher: widget.marketplaceLinkLauncher,
              controller: widget.controller,
              state: state,
              mediaCoordinator: widget.mediaCoordinator,
            ),
        unavailable ??
            _ClassifiedsTab(
              advertisementBuilder: widget.advertisementBuilder,
              linkLauncher: widget.marketplaceLinkLauncher,
              controller: widget.controller,
              state: state,
              mediaCoordinator: widget.mediaCoordinator,
            ),
        _EmergencyTab(
          controller: widget.controller,
          state: state,
          locationPlatform: widget.locationPlatform,
        ),
      ],
    );
  }
}

final class _SocioPlusTab extends StatelessWidget {
  const _SocioPlusTab({
    required this.controller,
    required this.state,
    this.mediaCoordinator,
    this.rtcProviderFactory,
  });
  final Phase5Controller controller;
  final Phase5State state;
  final CommunityMediaCoordinator? mediaCoordinator;
  final SocialRtcOfferProviderFactory? rtcProviderFactory;
  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: controller.load,
    child: ListView(
      key: const ValueKey('phase5-socio-tab'),
      padding: const EdgeInsets.all(Planext4uSpacing.x4),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Stories, reels & highlights',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton(
              key: const ValueKey('create-story'),
              tooltip: 'Create story or reel',
              onPressed: state.busy ? null : () => _createStory(context),
              icon: const Icon(Icons.add_to_photos_outlined),
            ),
            IconButton(
              key: const ValueKey('create-collection'),
              tooltip: 'Create collection',
              onPressed: state.busy ? null : () => _collection(context),
              icon: const Icon(Icons.collections_bookmark_outlined),
            ),
            if (controller.socialLibrary != null)
              PopupMenuButton<SocialLibraryKind>(
                key: const ValueKey('community-social-library'),
                tooltip: 'Collections and follow requests',
                onSelected: (kind) => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SocialLibraryScreen(
                      remote: controller.socialLibrary!,
                      kind: kind,
                    ),
                  ),
                ),
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: SocialLibraryKind.collections,
                    child: Text('My collections'),
                  ),
                  PopupMenuItem(
                    value: SocialLibraryKind.requests,
                    child: Text('Follow requests'),
                  ),
                ],
              ),
          ],
        ),
        const Text(
          'Media is quarantined and scanned before publication. Expired stories disappear unless highlighted.',
        ),
        const SizedBox(height: Planext4uSpacing.x3),
        if (state.stories.isEmpty)
          const Card(
            child: ListTile(
              leading: Icon(Icons.auto_stories_outlined),
              title: Text('No active stories'),
              subtitle: Text(
                'Ready stories and reels will appear here after safety processing.',
              ),
            ),
          )
        else
          SizedBox(
            height: 126,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: state.stories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final item = state.stories[index];
                return SizedBox(
                  width: 120,
                  child: Card(
                    child: InkWell(
                      onTap:
                          controller.visualMedia == null ||
                              item.mediaAssetId.isEmpty ||
                              item.status != 'PUBLISHED'
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => SocialVisualGallery(
                                  remote: controller.visualMedia!,
                                  ephemeralId: item.id,
                                  sourceKind: item.kind,
                                  assetIds: [item.mediaAssetId],
                                ),
                              ),
                            ),
                      onLongPress: item.allowedActions.contains('HIGHLIGHT')
                          ? () =>
                                controller.setHighlight(item, !item.highlighted)
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              item.kind == 'REEL'
                                  ? Icons.movie_outlined
                                  : Icons.auto_stories_outlined,
                            ),
                            const Spacer(),
                            Text(
                              item.caption.isEmpty ? item.kind : item.caption,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              item.highlighted
                                  ? 'Highlight'
                                  : _remaining(item.expiresAt),
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: Planext4uSpacing.x5),
        Row(
          children: [
            Expanded(
              child: Text(
                'Messages',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            FilledButton.tonalIcon(
              key: const ValueKey('new-message-request'),
              onPressed: state.busy ? null : () => _newConversation(context),
              icon: const Icon(Icons.add_comment_outlined),
              label: const Text('New'),
            ),
          ],
        ),
        const Text(
          'Unknown contacts arrive as requests. Blocking always takes precedence over delivery, presence and calls.',
        ),
        const SizedBox(height: Planext4uSpacing.x2),
        if (state.conversations.isEmpty)
          const Card(
            child: ListTile(
              leading: Icon(Icons.mark_chat_unread_outlined),
              title: Text('No conversations yet'),
              subtitle: Text('Start a request from a community profile.'),
            ),
          )
        else
          for (final conversation in state.conversations)
            Card(
              child: ListTile(
                key: ValueKey('conversation-${conversation.id}'),
                leading: CircleAvatar(
                  child: Icon(
                    conversation.status == 'ACCEPTED'
                        ? Icons.chat_bubble_outline
                        : Icons.mark_chat_unread_outlined,
                  ),
                ),
                title: Text(
                  conversation.status == 'ACCEPTED'
                      ? 'Conversation'
                      : 'Message request',
                ),
                subtitle: Text(
                  conversation.participantIds.join(' • '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CustomerConversationScreen(
                      controller: controller,
                      conversation: conversation,
                      mediaCoordinator: mediaCoordinator,
                      rtcProviderFactory: rtcProviderFactory,
                    ),
                  ),
                ),
              ),
            ),
      ],
    ),
  );
  Future<void> _collection(BuildContext context) async {
    final name = await _textDialog(
      context,
      title: 'New collection',
      label: 'Collection name',
    );
    if (name != null) await controller.createCollection(name);
  }

  Future<void> _createStory(BuildContext context) async {
    final kind = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Choose format'),
        children: [
          SimpleDialogOption(
            key: const ValueKey('create-story-kind'),
            onPressed: () => Navigator.pop(context, 'STORY'),
            child: const ListTile(
              leading: Icon(Icons.auto_stories_outlined),
              title: Text('Story'),
              subtitle: Text('Expires after 24 hours'),
            ),
          ),
          SimpleDialogOption(
            key: const ValueKey('create-reel-kind'),
            onPressed: () => Navigator.pop(context, 'REEL'),
            child: const ListTile(
              leading: Icon(Icons.movie_outlined),
              title: Text('Reel'),
              subtitle: Text('Short safety-scanned video'),
            ),
          ),
        ],
      ),
    );
    if (kind == null || !context.mounted) return;
    final coordinator = mediaCoordinator;
    if (coordinator == null) {
      await _captureFeedback(
        context,
        'Media capture is unavailable until the private upload and moderation provider is configured.',
      );
      return;
    }
    String? asset;
    try {
      asset = await coordinator.captureAndUpload(
        kind == 'STORY'
            ? CommunityMediaKind.storyImage
            : CommunityMediaKind.reelVideo,
      );
    } on CommunityCaptureException catch (error) {
      if (context.mounted) await _captureFeedback(context, error.message);
      return;
    } catch (_) {
      if (context.mounted) {
        await _captureFeedback(
          context,
          'The private media provider is unavailable.',
        );
      }
      return;
    }
    if (!context.mounted) return;
    if (asset == null) {
      await _captureFeedback(context, 'Media capture cancelled.');
      return;
    }
    final caption = await _textDialog(
      context,
      title: 'Add a caption',
      label: 'Caption',
    );
    if (caption == null) return;
    await controller.createStory(assetId: asset, kind: kind, caption: caption);
  }

  Future<void> _newConversation(BuildContext context) async {
    final remote = controller.socialRecipients;
    if (remote == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Recipient search is currently unavailable. Please try again later.',
          ),
        ),
      );
      return;
    }
    final entry = await Navigator.of(context).push<SocialRecipientEntry>(
      MaterialPageRoute(
        builder: (_) => SocialRecipientPickerScreen(remote: remote),
      ),
    );
    if (entry == null || !context.mounted) return;
    final value = await controller.openRecipient(entry);
    if (context.mounted && value != null) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CustomerConversationScreen(
            controller: controller,
            conversation: value,
            mediaCoordinator: mediaCoordinator,
            rtcProviderFactory: rtcProviderFactory,
          ),
        ),
      );
    }
  }
}

final class CustomerConversationScreen extends StatefulWidget {
  const CustomerConversationScreen({
    required this.controller,
    required this.conversation,
    this.mediaCoordinator,
    this.rtcProviderFactory,
    super.key,
  });
  final Phase5Controller controller;
  final SocialConversation conversation;
  final CommunityMediaCoordinator? mediaCoordinator;
  final SocialRtcOfferProviderFactory? rtcProviderFactory;
  @override
  State<CustomerConversationScreen> createState() =>
      _CustomerConversationScreenState();
}

class _CustomerConversationScreenState extends State<CustomerConversationScreen>
    with WidgetsBindingObserver {
  final _body = TextEditingController();
  List<SocialMessage>? _messages;
  Object? _failure;
  Timer? _voiceTimer;
  bool _voiceRecording = false;
  bool _voiceBusy = false;
  int _voiceSeconds = 0;
  String? _voiceMessage;
  String? _pendingVoiceAsset, _pendingVoiceJob;
  String? _callMessage;
  bool _startingCall = false;
  SocialVoicePlaybackController? _voicePlayback;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _voicePlayback = widget.controller.createVoicePlayback();
    _voicePlayback?.addListener(_playbackChanged);
    widget.controller.callingAvailability.addListener(_playbackChanged);
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant CustomerConversationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.callingAvailability.removeListener(_playbackChanged);
      widget.controller.callingAvailability.addListener(_playbackChanged);
      _startingCall = false;
      _callMessage = null;
    }
  }

  void _playbackChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      unawaited(_voicePlayback?.stop());
      if (_voiceRecording || _voiceBusy) {
        _voiceTimer?.cancel();
        _voiceRecording = false;
        unawaited(
          widget.mediaCoordinator?.cancelVoice().catchError((Object _) {}),
        );
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.callingAvailability.removeListener(_playbackChanged);
    _voicePlayback?.removeListener(_playbackChanged);
    _voicePlayback?.dispose();
    _voiceTimer?.cancel();
    if (_voiceRecording || _voiceBusy) {
      unawaited(
        widget.mediaCoordinator?.cancelVoice().catchError((Object _) {}),
      );
    }
    _body.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (widget.conversation.status != 'ACCEPTED') {
      _messages = const [];
      _failure = null;
      if (mounted) setState(() {});
      return;
    }
    try {
      _messages = await widget.controller.messages(widget.conversation.id);
      _failure = null;
    } catch (error) {
      _failure = error;
    }
    if (mounted) setState(() {});
  }

  Future<void> _send() async {
    final value = _body.text.trim();
    if (value.isEmpty) return;
    await widget.controller.sendMessage(widget.conversation.id, value);
    _body.clear();
    await _load();
  }

  Future<void> _toggleVoice() =>
      _voiceRecording ? _finishVoice() : _startVoice();

  Future<void> _startVoice() async {
    final coordinator = widget.mediaCoordinator;
    if (_voiceBusy) return;
    if (_pendingVoiceAsset != null) {
      await _retryPendingVoice();
      return;
    }
    if (coordinator == null) {
      setState(
        () => _voiceMessage =
            'Voice recording requires the configured private media provider.',
      );
      return;
    }
    setState(() {
      _voiceBusy = true;
      _voiceMessage = null;
    });
    try {
      await coordinator.startVoice();
      if (!mounted) {
        await coordinator.cancelVoice();
        return;
      }
      setState(() {
        _voiceRecording = true;
        _voiceSeconds = 0;
      });
      _voiceTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) return;
        setState(() => _voiceSeconds++);
        if (_voiceSeconds >=
            CommunityMediaCoordinator.maxVoiceDuration.inSeconds - 1) {
          timer.cancel();
          unawaited(_finishVoice());
        }
      });
    } on CommunityCaptureException catch (error) {
      if (mounted) setState(() => _voiceMessage = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _voiceMessage = 'The microphone provider is unavailable.',
        );
      }
    } finally {
      if (mounted) setState(() => _voiceBusy = false);
    }
  }

  Future<void> _finishVoice() async {
    final coordinator = widget.mediaCoordinator;
    if (!_voiceRecording || _voiceBusy || coordinator == null) return;
    _voiceTimer?.cancel();
    setState(() {
      _voiceBusy = true;
      _voiceRecording = false;
      _voiceMessage = 'Uploading voice note securely…';
    });
    try {
      final assetId = await coordinator.stopVoiceAndUpload();
      if (!mounted) return;
      if (assetId == null) {
        if (mounted) setState(() => _voiceMessage = 'Voice note cancelled.');
        return;
      }
      _pendingVoiceAsset = assetId;
      await _submitPendingVoice();
    } on CommunityCaptureException catch (error) {
      if (mounted) setState(() => _voiceMessage = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _voiceMessage = 'Voice note could not be sent.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _voiceBusy = false;
          _voiceSeconds = 0;
        });
      }
    }
  }

  Future<void> _submitPendingVoice() async {
    final asset = _pendingVoiceAsset;
    if (asset == null) return;
    _pendingVoiceJob ??= await widget.controller.prepareVoiceMessage(asset);
    if (!mounted) return;
    final job = _pendingVoiceJob;
    if (job == null) {
      setState(() => _voiceMessage = widget.controller.state.message);
      return;
    }
    final result = await widget.controller.submitVoiceMessage(
      widget.conversation.id,
      job,
    );
    if (!mounted) return;
    if (result == null) {
      setState(() => _voiceMessage = widget.controller.state.message);
      return;
    }
    _pendingVoiceAsset = null;
    _pendingVoiceJob = null;
    await _load();
    if (mounted) {
      setState(
        () => _voiceMessage = result.status == 'PENDING_REVIEW'
            ? 'Voice note awaiting safety review.'
            : result.status == 'DELIVERED'
            ? 'Voice note sent.'
            : 'Voice note was not approved.',
      );
    }
  }

  Future<void> _retryPendingVoice() async {
    if (_voiceBusy) return;
    setState(() => _voiceBusy = true);
    try {
      await _submitPendingVoice();
    } finally {
      if (mounted) setState(() => _voiceBusy = false);
    }
  }

  void _discardPendingVoice() {
    widget.controller.discardVoiceDraft(
      widget.conversation.id,
      assetId: _pendingVoiceAsset,
      jobId: _pendingVoiceJob,
    );
    setState(() {
      _pendingVoiceAsset = null;
      _pendingVoiceJob = null;
      _voiceMessage = 'Voice note discarded.';
    });
  }

  Future<void> _cancelVoice() async {
    final coordinator = widget.mediaCoordinator;
    if (!_voiceRecording || _voiceBusy || coordinator == null) return;
    _voiceTimer?.cancel();
    setState(() {
      _voiceBusy = true;
      _voiceRecording = false;
    });
    try {
      await coordinator.cancelVoice();
      if (mounted) setState(() => _voiceMessage = 'Voice note discarded.');
    } catch (_) {
      if (mounted) {
        setState(() => _voiceMessage = 'Voice recording could not be closed.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _voiceBusy = false;
          _voiceSeconds = 0;
        });
      }
    }
  }

  Future<void> _call(String kind) async {
    if (_startingCall || !_canCall(kind)) return;
    final controller = widget.controller;
    final conversation = widget.conversation;
    final providerFactory = widget.rtcProviderFactory!;
    if (controller.hasActiveRtcCall) {
      setState(
        () => _callMessage = 'End the current call before starting another.',
      );
      return;
    }
    setState(() {
      _callMessage = null;
      _startingCall = true;
    });
    try {
      if (_voiceRecording) {
        await _cancelVoice();
        if (_voiceBusy || _voiceRecording) return;
      }
      await _voicePlayback?.stop();
      if (!mounted ||
          !identical(widget.controller, controller) ||
          widget.conversation.id != conversation.id ||
          !_canCall(kind)) {
        return;
      }
      final call = await controller.createCall(conversation.id, kind);
      if (!mounted ||
          !identical(widget.controller, controller) ||
          widget.conversation.id != conversation.id) {
        return;
      }
      if (call == null) {
        setState(() => _callMessage = controller.state.message);
        return;
      }
      SocialRtcOfferProvider provider;
      try {
        provider = providerFactory();
      } catch (_) {
        try {
          await controller.callRelay?.sendCallFrame(
            call.id,
            'END',
            '',
            IdempotencyKey.generate(),
          );
        } catch (_) {
          // The server will expire the call if it cannot acknowledge END.
        }
        if (mounted && identical(widget.controller, controller)) {
          setState(
            () => _callMessage = Planext4uLocalizations.of(
              context,
            ).secureCallingUnavailable,
          );
        }
        return;
      }
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SocialCallScreen(
            controller: controller,
            initialCall: call,
            rtcProvider: provider,
          ),
        ),
      );
    } finally {
      if (mounted && identical(widget.controller, controller)) {
        setState(() => _startingCall = false);
      }
    }
  }

  bool _canCall(String kind) =>
      widget.rtcProviderFactory != null &&
      (widget.controller.callRelay == null ||
          widget.controller.callingAvailability.value ==
              SocialCallingAvailability.available) &&
      widget.conversation.status == 'ACCEPTED' &&
      widget.conversation.allowedActions.contains(
        kind == 'VIDEO' ? 'VIDEO_CALL' : 'AUDIO_CALL',
      );

  bool get _callingUnavailable =>
      widget.conversation.status == 'ACCEPTED' &&
      (widget.rtcProviderFactory == null ||
          widget.controller.callingAvailability.value ==
              SocialCallingAvailability.disabled ||
          widget.controller.callingAvailability.value ==
              SocialCallingAvailability.unavailable);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Conversation'),
      actions: [
        IconButton(
          tooltip: 'Start audio call',
          onPressed: !_startingCall && _canCall('AUDIO')
              ? () => _call('AUDIO')
              : null,
          icon: const Icon(Icons.call_outlined),
        ),
        IconButton(
          tooltip: 'Start video call',
          onPressed: !_startingCall && _canCall('VIDEO')
              ? () => _call('VIDEO')
              : null,
          icon: const Icon(Icons.videocam_outlined),
        ),
      ],
    ),
    body: Planext4uReadingPane(
      maxWidth: 760,
      child: SafeArea(
        child: Column(
          children: [
            if (widget.conversation.status != 'ACCEPTED')
              MaterialBanner(
                content: const Text(
                  'This is a message request. Messaging and calls unlock after acceptance.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Back'),
                  ),
                  if (widget.conversation.allowedActions.contains('ACCEPT'))
                    TextButton(
                      key: const ValueKey('accept-message-request'),
                      onPressed: () async {
                        await widget.controller.acceptConversation(
                          widget.conversation.id,
                        );
                        if (context.mounted) Navigator.pop(context);
                      },
                      child: const Text('Accept'),
                    ),
                ],
              ),
            if (_callMessage != null || _callingUnavailable)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _callMessage ??
                        Planext4uLocalizations.of(
                          context,
                        ).secureCallingUnavailable,
                    key: const ValueKey('social-call-availability'),
                  ),
                ),
              ),
            Expanded(
              child: _messages == null
                  ? Center(
                      child: _failure == null
                          ? const CircularProgressIndicator()
                          : const Text('Messages could not be loaded.'),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _messages!.length,
                      itemBuilder: (context, index) {
                        final item = _messages![index];
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (item.voiceMediaId.isNotEmpty) ...[
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.mic, size: 18),
                                        const Text(' Voice note'),
                                        IconButton(
                                          key: ValueKey(
                                            'voice-play-${item.id}',
                                          ),
                                          tooltip:
                                              _voicePlayback?.messageId ==
                                                      item.id &&
                                                  (_voicePlayback!.playing ||
                                                      _voicePlayback!.loading)
                                              ? 'Stop voice note'
                                              : 'Play voice note',
                                          onPressed:
                                              _voicePlayback == null ||
                                                  item.status != 'DELIVERED'
                                              ? null
                                              : () {
                                                  final playback =
                                                      _voicePlayback!;
                                                  if (playback.messageId ==
                                                          item.id &&
                                                      (playback.playing ||
                                                          playback.loading)) {
                                                    unawaited(playback.stop());
                                                  } else {
                                                    unawaited(
                                                      playback.play(
                                                        widget.conversation.id,
                                                        item.id,
                                                      ),
                                                    );
                                                  }
                                                },
                                          icon: Icon(
                                            _voicePlayback?.messageId ==
                                                        item.id &&
                                                    (_voicePlayback!.playing ||
                                                        _voicePlayback!.loading)
                                                ? Icons.stop_circle_outlined
                                                : Icons.play_arrow,
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (_voicePlayback == null)
                                      const Text(
                                        'Voice playback is unavailable on this device.',
                                      ),
                                    if (_voicePlayback?.message != null)
                                      Text(_voicePlayback!.message!),
                                  ],
                                  if (item.body.isNotEmpty) Text(item.body),
                                  Text(
                                    item.status == 'PENDING_REVIEW'
                                        ? 'Awaiting safety review'
                                        : item.status == 'TOMBSTONED'
                                        ? 'Voice note not approved'
                                        : item.status,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.labelSmall,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('phase5-message-body'),
                      controller: _body,
                      maxLength: 4000,
                      decoration: const InputDecoration(
                        labelText: 'Message',
                        counterText: '',
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('phase5-voice-note'),
                    tooltip: _voiceRecording
                        ? 'Stop and send voice note'
                        : 'Record voice note',
                    onPressed: widget.conversation.status == 'ACCEPTED'
                        ? _toggleVoice
                        : null,
                    icon: _voiceBusy
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            _voiceRecording
                                ? Icons.stop_circle_outlined
                                : Icons.mic_outlined,
                          ),
                  ),
                  IconButton(
                    key: const ValueKey('phase5-send-message'),
                    tooltip: 'Send message',
                    onPressed: widget.conversation.status == 'ACCEPTED'
                        ? _send
                        : null,
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Text(
                'Record uses your microphone for up to 60 seconds. Stopping sends the voice note privately; Cancel discards it.',
              ),
            ),
            if (_voiceRecording || _voiceMessage != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Semantics(
                  liveRegion: true,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _voiceRecording
                              ? 'Recording ${_voiceSeconds}s of ${CommunityMediaCoordinator.maxVoiceDuration.inSeconds}s'
                              : _voiceMessage!,
                        ),
                      ),
                      if (_pendingVoiceAsset != null && !_voiceRecording) ...[
                        TextButton(
                          key: const ValueKey('phase5-retry-voice-note'),
                          onPressed: _voiceBusy ? null : _retryPendingVoice,
                          child: const Text('Retry'),
                        ),
                        TextButton(
                          key: const ValueKey('phase5-discard-pending-voice'),
                          onPressed: _voiceBusy ? null : _discardPendingVoice,
                          child: const Text('Discard'),
                        ),
                      ],
                      if (_voiceRecording)
                        TextButton(
                          key: const ValueKey('phase5-cancel-voice-note'),
                          onPressed: _voiceBusy ? null : _cancelVoice,
                          child: const Text('Discard'),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

final class SocialCallScreen extends StatefulWidget {
  const SocialCallScreen({
    required this.controller,
    required this.initialCall,
    this.rtcProvider,
    this.incoming = false,
    super.key,
  });
  final Phase5Controller controller;
  final SocialCall initialCall;
  final SocialRtcOfferProvider? rtcProvider;
  final bool incoming;
  @override
  State<SocialCallScreen> createState() => _SocialCallScreenState();
}

class _SocialCallScreenState extends State<SocialCallScreen> {
  late SocialCall _call = widget.initialCall;
  bool _busy = false;
  bool _ending = false;
  bool _providerClosed = false;
  bool _offerSent = false;
  bool _allowPop = false;
  String? _providerFailure;
  Completer<void>? _connectCompletion;

  @override
  void dispose() {
    unawaited(_closeProvider());
    super.dispose();
  }

  Future<void> _connect() async {
    if (_busy || _ending || _providerClosed || _offerSent) return;
    final completion = Completer<void>();
    _connectCompletion = completion;
    setState(() => _busy = true);
    try {
      final provider = widget.rtcProvider;
      if (provider == null) {
        throw StateError('Secure calling is unavailable on this build.');
      }
      final payload = await provider.createOffer(_call);
      if (_ending) return;
      if (payload.length < 16 ||
          payload.length > 16 * 1024 ||
          payload.contains('\r') ||
          payload.contains('\n')) {
        throw const FormatException('WebRTC offer is invalid.');
      }
      final next = await widget.controller.signalCall(
        _call.id,
        'OFFER',
        payload: payload,
      );
      if (next == null) {
        throw StateError('The offer was not accepted.');
      }
      if (!mounted) return;
      _call = next;
      _offerSent = true;
      _providerFailure = null;
    } catch (_) {
      await _closeProvider();
      if (!mounted) return;
      _providerFailure = 'Secure calling could not connect. Try again later.';
    } finally {
      if (mounted) setState(() => _busy = false);
      if (!completion.isCompleted) completion.complete();
      if (identical(_connectCompletion, completion)) {
        _connectCompletion = null;
      }
    }
  }

  Future<void> _endCall() async {
    if (_ending || _call.status == 'ENDED') return;
    setState(() => _ending = true);
    // Stop camera and microphone first. Network failure must never keep local
    // capture alive while an END audit signal is retried or rejected.
    await _closeProvider();
    await _connectCompletion?.future;
    final next = await widget.controller.signalCall(_call.id, 'END');
    if (!mounted) return;
    _call = next?.status == 'ENDED' ? next! : _ended(_call);
    setState(() {
      _ending = false;
      _allowPop = true;
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    Navigator.pop(context);
  }

  Future<void> _closeProvider() async {
    if (_providerClosed) return;
    _providerClosed = true;
    try {
      await widget.rtcProvider?.close();
    } catch (_) {
      // Capture has been invalidated locally; END signalling must still run.
    }
  }

  @override
  Widget build(BuildContext context) {
    final peer = widget.rtcProvider;
    if (peer is SocialRtcPeer && widget.controller.callRelay != null) {
      return SocialPeerCallPage(
        controller: widget.controller,
        initialCall: widget.initialCall,
        peer: peer,
        incoming: widget.incoming,
      );
    }
    return PopScope(
      canPop: _allowPop || _call.status == 'ENDED',
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_endCall());
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).colorScheme.inverseSurface,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircleAvatar(
                    radius: 54,
                    child: Icon(
                      _call.kind == 'VIDEO' ? Icons.videocam : Icons.call,
                      size: 48,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    '${_call.kind.toLowerCase()} call',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onInverseSurface,
                    ),
                  ),
                  Text(
                    _call.status,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onInverseSurface,
                    ),
                  ),
                  if (_busy)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: CircularProgressIndicator(),
                    ),
                  if (widget.rtcProvider == null || _providerFailure != null)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        _providerFailure ??
                            'Secure calling is unavailable until the environment-owned WebRTC provider is configured.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onInverseSurface,
                        ),
                      ),
                    ),
                  if (_offerSent && _providerFailure == null)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        'Secure offer sent. Waiting for the other participant.',
                        key: const ValueKey('social-call-offer-sent'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onInverseSurface,
                        ),
                      ),
                    ),
                  const SizedBox(height: 32),
                  if (_call.status == 'RINGING' && !_offerSent)
                    FilledButton.tonalIcon(
                      key: const ValueKey('start-call-signalling'),
                      onPressed:
                          _busy ||
                              _ending ||
                              _providerClosed ||
                              widget.rtcProvider == null
                          ? null
                          : _connect,
                      icon: const Icon(Icons.wifi_calling_3),
                      label: const Text('Connect securely'),
                    ),
                  const SizedBox(height: 12),
                  FloatingActionButton(
                    key: const ValueKey('end-social-call'),
                    backgroundColor: Theme.of(context).colorScheme.error,
                    onPressed: _ending ? null : _endCall,
                    child: _ending
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.call_end),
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

SocialCall _ended(SocialCall value) => SocialCall(
  id: value.id,
  conversationId: value.conversationId,
  kind: value.kind,
  status: 'ENDED',
  signalCount: value.signalCount,
  expiresAt: value.expiresAt,
);

final class _HomesTab extends StatefulWidget {
  const _HomesTab({
    required this.controller,
    required this.state,
    this.mediaCoordinator,
    required this.locationPlatform,
    required this.linkLauncher,
  });
  final CommunityMediaCoordinator? mediaCoordinator;
  final DeviceLocationPlatform locationPlatform;
  final MarketplaceLinkLauncher linkLauncher;
  final Phase5Controller controller;
  final Phase5State state;
  @override
  State<_HomesTab> createState() => _HomesTabState();
}

class _HomesTabState extends State<_HomesTab> {
  final _search = TextEditingController();
  String _purpose = '';
  HomeDiscoveryResult? _nearby;
  @override
  void didUpdateWidget(_HomesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.homes != widget.state.homes) _nearby = null;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = (_nearby?.items ?? widget.state.homes)
        .where(
          (item) =>
              (_search.text.isEmpty ||
                  '${item.title} ${item.locality}'.toLowerCase().contains(
                    _search.text.toLowerCase(),
                  )) &&
              (_purpose.isEmpty || item.purpose == _purpose),
        )
        .toList();
    return ListView(
      key: const ValueKey('phase5-homes-tab'),
      padding: const EdgeInsets.all(16),
      children: [
        const Planext4uPageLead(
          title: 'Find your next home',
          icon: Icons.home_work_outlined,
          illustrationTile: 3,
        ),
        const SizedBox(height: Planext4uSpacing.x2),
        TextField(
          controller: _search,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            labelText: 'Search locality or property',
          ),
        ),
        const SizedBox(height: 8),
        if (widget.controller.supportsHomeDiscovery)
          _HomeGeoSearchPanel(
            controller: widget.controller,
            locationPlatform: widget.locationPlatform,
            query: _search.text,
            purpose: _purpose,
            onResults: (value) => setState(() => _nearby = value),
            onClear: () => setState(() => _nearby = null),
          ),
        const SizedBox(height: 8),
        const SizedBox(height: 8),
        Planext4uSectionPicker<String>(
          choices: const [
            (value: '', label: 'All', icon: Icons.grid_view_rounded),
            (value: 'SALE', label: 'Buy', icon: Icons.home_outlined),
            (value: 'RENT', label: 'Rent', icon: Icons.key_outlined),
          ],
          selected: _purpose,
          onChanged: (value) => setState(() => _purpose = value),
        ),
        const SizedBox(height: 8),
        const SizedBox(height: 12),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.icon(
            key: const ValueKey('post-home'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => HomeListingForm(
                  controller: widget.controller,
                  mediaCoordinator: widget.mediaCoordinator,
                ),
              ),
            ),
            icon: const Icon(Icons.add_home_work_outlined),
            label: const Text('List a home'),
          ),
        ),
        if (widget.controller.supportsMarketplace)
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('marketplace-my-listings-homes'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _MarketplaceWorkspaceScreen(
                      controller: widget.controller,
                      mediaCoordinator: widget.mediaCoordinator,
                      initialView: 'homes',
                    ),
                  ),
                ),
                icon: const Icon(Icons.inventory_2_outlined),
                label: const Text('My listings'),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _MarketplaceWorkspaceScreen(
                      controller: widget.controller,
                      mediaCoordinator: widget.mediaCoordinator,
                      initialView: 'activity',
                    ),
                  ),
                ),
                icon: const Icon(Icons.forum_outlined),
                label: const Text('Inquiries and visits'),
              ),
            ],
          ),
        if (_nearby != null)
          Card(
            child: ListTile(
              title: Text(
                'Within ${_nearby!.radiusKM.toStringAsFixed(0)} km of the approximate search area',
              ),
              subtitle: const Text(
                'Property areas are approximate to 8 km. The list stays available without opening a map.',
              ),
              trailing: IconButton(
                tooltip: 'Open approximate search area map',
                onPressed: () => _openMarketplaceLink(
                  context,
                  widget.linkLauncher,
                  _nearby!.area.mapUri,
                ),
                icon: const Icon(Icons.map_outlined),
              ),
            ),
          ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          const Planext4uStatePanel(
            state: Planext4uViewState.empty,
            emptyIcon: Icons.home_work_outlined,
            title: 'No homes matched',
            message: 'Try another locality or filter.',
          )
        else
          for (final item in filtered)
            _HomeCard(
              item: item,
              controller: widget.controller,
              linkLauncher: widget.linkLauncher,
            ),
      ],
    );
  }
}

final class _HomeCard extends StatelessWidget {
  const _HomeCard({
    required this.item,
    required this.controller,
    this.linkLauncher = const NativeMarketplaceLinkLauncher(),
  });
  final MarketplaceLinkLauncher linkLauncher;
  final HomeListing item;
  final Phase5Controller controller;
  @override
  Widget build(BuildContext context) => Card(
    child: InkWell(
      onTap: () => _details(context),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (item.kycVerified)
                  const Icon(
                    Icons.verified_user,
                    semanticLabel: 'KYC verified',
                    color: Colors.teal,
                  ),
              ],
            ),
            Text(
              '${item.bedrooms} bed • ${item.areaSqFt} sq ft • ${item.propertyType}',
            ),
            Text(item.locality),
            if (item.approximateLocation != null)
              TextButton.icon(
                key: ValueKey('home-area-map-${item.id}'),
                onPressed: () => _openMarketplaceLink(
                  context,
                  linkLauncher,
                  item.approximateLocation!.mapUri,
                ),
                icon: const Icon(Icons.map_outlined),
                label: const Text('Approximate area map'),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.price.display(),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Chip(label: Text(item.plan)),
              ],
            ),
            _HomeMarketEstimate(
              controller: controller,
              listingId: item.id,
              estimate: item.estimate,
            ),
          ],
        ),
      ),
    ),
  );
  Future<void> _details(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: ListView(
          shrinkWrap: true,
          children: [
            Text(item.title, style: Theme.of(context).textTheme.headlineSmall),
            if (item.media.isNotEmpty)
              _ListingGallery(controller: controller, media: item.media),
            Text(item.locality),
            const SizedBox(height: 12),
            ListTile(
              leading: const Icon(Icons.map_outlined),
              title: const Text('Approximate property area'),
              subtitle: const Text(
                'Map areas are approximate to 8 km. Confirm the meeting address privately with the owner.',
              ),
              onTap: item.approximateLocation == null
                  ? null
                  : () => _openMarketplaceLink(
                      context,
                      linkLauncher,
                      item.approximateLocation!.mapUri,
                    ),
              trailing: item.approximateLocation == null
                  ? null
                  : const Icon(Icons.open_in_new),
            ),
            _HomeMarketEstimate(
              controller: controller,
              listingId: item.id,
              estimate: item.estimate,
              canRequest: true,
            ),
            Wrap(
              spacing: 8,
              children: item.amenities
                  .map((item) => Chip(label: Text(item)))
                  .toList(),
            ),
            const SizedBox(height: 12),
            if (item.allowedActions.contains('INQUIRE'))
              FilledButton.icon(
                key: const ValueKey('home-inquiry'),
                onPressed: () async {
                  final message = await _homeInquiryMessage(context);
                  if (message == null || message.trim().length < 4) return;
                  await controller.inquireHome(item.id, message.trim());
                  if (context.mounted &&
                      controller.state.status != Phase5Status.failure) {
                    Navigator.pop(context);
                  }
                },
                icon: const Icon(Icons.chat_outlined),
                label: const Text('Contact owner'),
              ),
            if (item.allowedActions.contains('SCHEDULE_VISIT'))
              OutlinedButton.icon(
                onPressed: () async {
                  final when = await _homeVisitTime(context);
                  if (when == null) return;
                  await controller.scheduleVisit(item.id, when);
                  if (context.mounted &&
                      controller.state.status != Phase5Status.failure) {
                    Navigator.pop(context);
                  }
                },
                icon: const Icon(Icons.calendar_month_outlined),
                label: const Text('Request a visit'),
              ),
            if (item.allowedActions.contains('PUBLISH'))
              FilledButton.icon(
                key: ValueKey('publish-home-${item.id}'),
                onPressed: () async {
                  await controller.publishHome(item);
                  if (context.mounted) Navigator.pop(context);
                },
                icon: const Icon(Icons.publish_outlined),
                label: const Text('Publish listing'),
              ),
            if (item.allowedActions.contains('UPGRADE'))
              OutlinedButton.icon(
                key: ValueKey('upgrade-home-${item.id}'),
                onPressed: () async {
                  if (controller.supportsHostedMarketplace) {
                    await _showMarketplaceHostedFlow(
                      context,
                      controller,
                      kind: 'HOME',
                      listingId: item.id,
                      plan: 'FEATURED',
                    );
                  } else {
                    await controller.upgradeHome(item.id, 'FEATURED');
                  }
                  if (context.mounted &&
                      controller.state.status != Phase5Status.failure) {
                    Navigator.pop(context);
                  }
                },
                icon: const Icon(Icons.workspace_premium_outlined),
                label: const Text('Promote listing'),
              ),
          ],
        ),
      ),
    ),
  );
}

final class HomeListingForm extends StatefulWidget {
  const HomeListingForm({
    required this.controller,
    this.mediaCoordinator,
    this.listing,
    this.locationPlatform = const GeolocatorDeviceLocation(),
    super.key,
  });
  final HomeListing? listing;
  final DeviceLocationPlatform locationPlatform;
  final Phase5Controller controller;
  final CommunityMediaCoordinator? mediaCoordinator;
  @override
  State<HomeListingForm> createState() => _HomeListingFormState();
}

class _HomeListingFormState extends State<HomeListingForm> {
  final _title = TextEditingController(),
      _locality = TextEditingController(),
      _price = TextEditingController(),
      _latitude = TextEditingController(),
      _longitude = TextEditingController(),
      _area = TextEditingController(),
      _bedrooms = TextEditingController(),
      _amenities = TextEditingController();
  final _mediaAssetIds = <String>[];
  bool _mediaBusy = false;
  bool _saving = false;
  bool _locating = false;
  String? _error;
  String _type = 'APARTMENT', _purpose = 'SALE';
  @override
  void initState() {
    super.initState();
    final listing = widget.listing;
    if (listing == null) return;
    _title.text = listing.title;
    _locality.text = listing.locality;
    _price.text = (listing.price.amountMinor / 100).toStringAsFixed(2);
    _latitude.text = listing.latitude.toString();
    _longitude.text = listing.longitude.toString();
    _area.text = listing.areaSqFt.toString();
    _bedrooms.text = listing.bedrooms.toString();
    _amenities.text = listing.amenities.join(', ');
    _type = listing.propertyType;
    _purpose = listing.purpose;
    _mediaAssetIds.addAll(
      listing.media.map((image) => image.assetId).where((id) => id.isNotEmpty),
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _locality.dispose();
    _price.dispose();
    _latitude.dispose();
    _longitude.dispose();
    _area.dispose();
    _bedrooms.dispose();
    _amenities.dispose();
    super.dispose();
  }

  Future<void> _useCurrentLocation() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _error = null;
    });
    try {
      final location = await acquireFreshDeviceLocation(
        widget.locationPlatform,
      );
      if (!mounted) return;
      _latitude.text = location.latitude.toString();
      _longitude.text = location.longitude.toString();
    } on StateError catch (error) {
      if (mounted) setState(() => _error = error.message.toString());
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not obtain location. Enter the property coordinates or retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _submit() async {
    if (_saving || _locating || _mediaBusy) return;
    final price = double.tryParse(_price.text);
    final latitude = double.tryParse(_latitude.text);
    final longitude = double.tryParse(_longitude.text);
    final area = int.tryParse(_area.text);
    final bedrooms = int.tryParse(_bedrooms.text);
    if (_title.text.trim().length < 4 ||
        _locality.text.trim().length < 2 ||
        price == null ||
        !price.isFinite ||
        price <= 0 ||
        latitude == null ||
        !latitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude == null ||
        !longitude.isFinite ||
        longitude < -180 ||
        longitude > 180 ||
        area == null ||
        area < 100 ||
        area > 1000000 ||
        bedrooms == null ||
        bedrooms < 0 ||
        bedrooms > 50) {
      setState(
        () => _error =
            'Enter a title, locality, positive price, area of 100–1,000,000 sq ft, valid coordinates, and 0–50 bedrooms.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final input = <String, Object?>{
        'title': _title.text.trim(),
        'property_type': _type,
        'purpose': _purpose,
        'locality': _locality.text.trim(),
        'latitude': latitude,
        'longitude': longitude,
        'area_sq_ft': area,
        'bedrooms': bedrooms,
        'price': {
          'amount_minor': (price * 100).round(),
          'currency': widget.controller.currency,
        },
        'amenities': _amenities.text
            .split(',')
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .toSet()
            .toList(),
        'media_asset_ids': List<String>.unmodifiable(_mediaAssetIds),
      };
      final saved = widget.listing == null
          ? await (() async {
              await widget.controller.createHome(input);
              return widget.controller.state.status != Phase5Status.failure;
            })()
          : await widget.controller.saveOwnedHome(widget.listing!, input);
      if (!mounted) return;
      if (!saved) {
        setState(
          () => _error =
              widget.controller.state.message ??
              'Could not save the listing. Retry.',
        );
      } else {
        Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _capturePhoto() async {
    final coordinator = widget.mediaCoordinator;
    if (coordinator == null || _mediaBusy || _mediaAssetIds.length >= 10) {
      return;
    }
    setState(() {
      _mediaBusy = true;
      _error = null;
    });
    try {
      final asset = await coordinator.captureAndUpload(
        CommunityMediaKind.homeImage,
      );
      if (mounted && asset != null) setState(() => _mediaAssetIds.add(asset));
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is CommunityCaptureException
              ? error.message
              : 'The photo could not be uploaded. Retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _mediaBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.listing == null ? 'List a home' : 'Edit home'),
    ),
    body: Planext4uReadingPane(
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Card(
              child: ListTile(
                leading: Icon(Icons.verified_user_outlined),
                title: Text('Owner KYC required'),
                subtitle: Text(
                  'The server verifies owner KYC before this draft can be published.',
                ),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const ValueKey('home-capture-photo'),
              onPressed:
                  widget.mediaCoordinator == null || _mediaBusy || _saving
                  ? null
                  : _capturePhoto,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: Text(
                _mediaBusy
                    ? 'Uploading photo…'
                    : 'Add property photo (${_mediaAssetIds.length}/10)',
              ),
            ),
            for (var index = 0; index < _mediaAssetIds.length; index++)
              ListTile(
                title: Text('Private photo ${index + 1}'),
                trailing: IconButton(
                  tooltip: 'Remove photo ${index + 1}',
                  onPressed: _mediaBusy || _saving
                      ? null
                      : () => setState(() => _mediaAssetIds.removeAt(index)),
                  icon: const Icon(Icons.close),
                ),
              ),
            if (widget.mediaCoordinator == null)
              const Text('Photo capture is unavailable on this device.'),
            const SizedBox(height: 22),
            const Planext4uSectionHeader(title: 'Listing details'),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('home-title'),
              controller: _title,
              decoration: const InputDecoration(labelText: 'Listing title'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _locality,
              decoration: const InputDecoration(labelText: 'Locality'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Property type'),
              items: const ['APARTMENT', 'HOUSE', 'VILLA', 'LAND', 'COMMERCIAL']
                  .map(
                    (value) =>
                        DropdownMenuItem(value: value, child: Text(value)),
                  )
                  .toList(),
              onChanged: (value) => setState(() => _type = value!),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField(
              initialValue: _purpose,
              decoration: const InputDecoration(labelText: 'Purpose'),
              items: const ['SALE', 'RENT']
                  .map(
                    (value) =>
                        DropdownMenuItem(value: value, child: Text(value)),
                  )
                  .toList(),
              onChanged: (value) => setState(() => _purpose = value!),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _price,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Price (${widget.controller.currency})',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('home-area'),
              controller: _area,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Area (sq ft)'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('home-bedrooms'),
              controller: _bedrooms,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Bedrooms'),
            ),
            const SizedBox(height: 22),
            const Planext4uSectionHeader(title: 'Property location'),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('home-latitude'),
              controller: _latitude,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: const InputDecoration(labelText: 'Property latitude'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('home-longitude'),
              controller: _longitude,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Property longitude',
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _locating || _saving ? null : _useCurrentLocation,
              icon: const Icon(Icons.my_location),
              label: Text(
                _locating
                    ? 'Getting location…'
                    : 'Use current location for this property',
              ),
            ),
            const Text(
              'Confirm these coordinates identify the property before saving.',
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('home-amenities'),
              controller: _amenities,
              decoration: const InputDecoration(
                labelText: 'Amenities (comma separated)',
              ),
            ),
            if (_error != null)
              Semantics(liveRegion: true, child: Text(_error!)),
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey('submit-home'),
              onPressed: _saving || _locating ? null : _submit,
              child: Text(
                widget.listing == null
                    ? 'Save KYC-gated draft'
                    : 'Save home changes',
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

final class _ClassifiedsTab extends StatefulWidget {
  const _ClassifiedsTab({
    this.advertisementBuilder,
    required this.controller,
    required this.state,
    this.mediaCoordinator,
    required this.linkLauncher,
  });
  final CustomerAdvertisementBuilder? advertisementBuilder;
  final Phase5Controller controller;
  final Phase5State state;
  final CommunityMediaCoordinator? mediaCoordinator;
  final MarketplaceLinkLauncher linkLauncher;
  @override
  State<_ClassifiedsTab> createState() => _ClassifiedsTabState();
}

class _ClassifiedsTabState extends State<_ClassifiedsTab> {
  final _search = TextEditingController();
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filter = widget.controller.classifiedFilter;
    final values = widget.state.classifieds
        .where(
          (item) =>
              _search.text.isEmpty ||
              '${item.title} ${item.category} ${item.locality}'
                  .toLowerCase()
                  .contains(_search.text.toLowerCase()),
        )
        .toList();
    return ListView(
      key: const ValueKey('phase5-classifieds-tab'),
      padding: const EdgeInsets.all(16),
      children: [
        if (widget.advertisementBuilder != null)
          widget.advertisementBuilder!(
            context,
            CustomerAdvertisingPlacement.classifieds,
          ),
        LayoutBuilder(
          builder: (context, constraints) {
            final action = FilledButton.icon(
              key: const ValueKey('post-classified'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ClassifiedPostingWizard(
                    controller: widget.controller,
                    mediaCoordinator: widget.mediaCoordinator,
                    initialCategory: filter.category.isEmpty
                        ? 'USED_GOODS'
                        : filter.category,
                  ),
                ),
              ),
              icon: const Icon(Icons.add),
              label: Text(
                filter.category == 'JOBS'
                    ? 'Post job'
                    : filter.category == 'MATRIMONY'
                    ? 'Create profile'
                    : 'Post ad',
              ),
            );
            const heading = Planext4uSectionHeader(title: 'Local classifieds');
            if (constraints.maxWidth < 320 ||
                MediaQuery.textScalerOf(context).scale(1) >= 1.5) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  heading,
                  const SizedBox(height: Planext4uSpacing.x2),
                  action,
                ],
              );
            }
            return Row(
              children: [
                const Expanded(child: heading),
                const SizedBox(width: Planext4uSpacing.x2),
                action,
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _search,
          textInputAction: TextInputAction.search,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => widget.controller.discoverClassifieds(
            filter.withQuery(_search.text.trim()),
          ),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            labelText: 'Search category, item or locality',
            suffixIcon: IconButton(
              tooltip: 'Search listings',
              onPressed: widget.state.classifiedsLoading
                  ? null
                  : () => widget.controller.discoverClassifieds(
                      filter.withQuery(_search.text.trim()),
                    ),
              icon: const Icon(Icons.arrow_forward),
            ),
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final entry in const {
                '': 'All',
                'JOBS': 'Jobs',
                'MATRIMONY': 'Matrimony',
                'REAL_ESTATE': 'Real estate',
                'FURNITURE': 'Furniture',
                'USED_GOODS': 'Used goods',
              }.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(entry.value),
                    selected: filter.category == entry.key,
                    onSelected: widget.state.classifiedsLoading
                        ? null
                        : (_) => widget.controller.discoverClassifieds(
                            filter
                                .withQuery(_search.text.trim())
                                .withCategory(entry.key),
                          ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (widget.controller.classifiedDiscovery != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('classified-location-filter'),
              onPressed: widget.state.classifiedsLoading ? null : _filters,
              icon: const Icon(Icons.tune),
              label: Text(filter.geographyLabel),
            ),
          ),
        const SizedBox(height: 8),
        if (widget.controller.supportsMarketplace)
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('marketplace-my-listings-classifieds'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _MarketplaceWorkspaceScreen(
                      controller: widget.controller,
                      mediaCoordinator: widget.mediaCoordinator,
                      initialView: 'classifieds',
                    ),
                  ),
                ),
                icon: const Icon(Icons.inventory_2_outlined),
                label: const Text('My listings'),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _MarketplaceWorkspaceScreen(
                      controller: widget.controller,
                      mediaCoordinator: widget.mediaCoordinator,
                      initialView: 'activity',
                    ),
                  ),
                ),
                icon: const Icon(Icons.forum_outlined),
                label: const Text('Inquiries and visits'),
              ),
            ],
          ),
        const SizedBox(height: 12),
        if (widget.controller.classifiedBusiness != null)
          ClassifiedViewerLocationControl(
            remote: widget.controller.classifiedBusiness!,
            addressId: filter.viewerAddressId,
            label: filter.viewerLocationLabel,
            onSelected: (location) => widget.controller.discoverClassifieds(
              filter.withViewerLocation(
                location?.addressId ?? '',
                location?.displayLabel ?? '',
              ),
            ),
          ),
        if (widget.state.classifiedsLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: LinearProgressIndicator(),
          ),
        if (widget.state.classifiedsError != null)
          Planext4uStatePanel(
            state: Planext4uViewState.error,
            title: 'Listings unavailable',
            message: widget.state.classifiedsError!,
            actionLabel: 'Retry listings',
            onAction: () => widget.controller.discoverClassifieds(filter),
          ),
        if (!widget.state.classifiedsLoading &&
            widget.state.classifiedsError == null &&
            values.isEmpty)
          const Planext4uStatePanel(
            state: Planext4uViewState.empty,
            emptyIcon: Icons.sell_outlined,
            title: 'No matching listings',
            message:
                'Try another category or choose a different registered boundary.',
          ),
        const SizedBox(height: 12),
        for (final item in values)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.title,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Chip(
                        label: Text(
                          item.plan == 'STANDARD'
                              ? classifiedLabel(item.category)
                              : 'Featured',
                        ),
                      ),
                    ],
                  ),
                  Text(item.registeredLocation?.display ?? item.locality),
                  if (item.job != null) ...[
                    const SizedBox(height: 6),
                    Text(item.job!.employer),
                    Text(
                      '${classifiedLabel(item.job!.employmentType)} · ${classifiedLabel(item.job!.workMode)} · ${item.job!.minimumExperienceYears} years experience',
                    ),
                  ],
                  if (item.matrimony != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${item.matrimony!.displayName} · ${item.matrimony!.ageYears} years',
                    ),
                    Text(
                      [
                        item.matrimony!.education,
                        item.matrimony!.occupation,
                      ].where((v) => v.isNotEmpty).join(' · '),
                    ),
                  ],
                  if (item.businessListing)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        'Business · ${classifiedLabel(item.vendorTier)}',
                      ),
                    ),
                  Text(
                    item.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (item.media.isNotEmpty)
                    _ListingGallery(
                      key: ValueKey(
                        'classified-media-${item.id}:${filter.viewerAddressId}',
                      ),
                      controller: widget.controller,
                      media: item.media,
                    ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.job?.salaryLabel(item.price.currency) ??
                              (item.matrimony != null
                                  ? 'Private contact by consent'
                                  : item.price.display()),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Text(item.contactMasked),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (item.allowedActions.contains('CONTACT'))
                        TextButton.icon(
                          key: ValueKey('classified-contact-${item.id}'),
                          onPressed: () => _contact(context, item),
                          icon: Icon(
                            item.whatsAppEnabled
                                ? Icons.chat
                                : Icons.phone_outlined,
                          ),
                          label: const Text('Contact'),
                        ),
                      if (item.allowedActions.contains('REPORT'))
                        TextButton.icon(
                          onPressed: () => widget.controller.reportClassified(
                            item.id,
                            expectedViewerAddressId: filter.viewerAddressId,
                          ),
                          icon: const Icon(Icons.flag_outlined),
                          label: const Text('Report'),
                        ),
                      if (item.allowedActions.contains('REPOST'))
                        TextButton.icon(
                          key: ValueKey('repost-classified-${item.id}'),
                          onPressed: () =>
                              widget.controller.repostClassified(item.id),
                          icon: const Icon(Icons.refresh),
                          label: const Text('Repost'),
                        ),
                      if (item.allowedActions.contains('UPGRADE'))
                        TextButton.icon(
                          key: ValueKey('upgrade-classified-${item.id}'),
                          onPressed: () =>
                              widget.controller.supportsHostedMarketplace
                              ? _showMarketplaceHostedFlow(
                                  context,
                                  widget.controller,
                                  kind: 'CLASSIFIED',
                                  listingId: item.id,
                                  plan: 'FEATURED',
                                )
                              : widget.controller.upgradeClassified(
                                  item.id,
                                  'FEATURED',
                                ),
                          icon: const Icon(Icons.workspace_premium_outlined),
                          label: const Text('Feature'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (widget.controller.hasMoreClassifieds)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: OutlinedButton.icon(
              key: const ValueKey('load-more-classifieds'),
              onPressed: widget.controller.loadingMoreClassifieds
                  ? null
                  : widget.controller.loadMoreClassifieds,
              icon: const Icon(Icons.expand_more),
              label: Text(
                widget.controller.loadingMoreClassifieds
                    ? 'Loading listings…'
                    : 'Continue browsing',
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _filters() async {
    final remote = widget.controller.classifiedDiscovery;
    if (remote == null) return;
    final chosen = await showModalBottomSheet<ClassifiedDiscoveryFilter>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => ClassifiedFilterSheet(
        remote: remote,
        filter: widget.controller.classifiedFilter.withQuery(
          _search.text.trim(),
        ),
        currency: widget.controller.currency,
      ),
    );
    if (mounted && chosen != null) {
      await widget.controller.discoverClassifieds(chosen);
    }
  }

  Future<void> _contact(BuildContext context, ClassifiedListing item) async {
    final controller = widget.controller,
        viewerAddressId = widget.controller.classifiedFilter.viewerAddressId;
    final consent = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reveal seller contact?'),
        content: Text(
          'This reveals the seller’s ${item.whatsAppEnabled ? 'WhatsApp' : 'phone'} contact for this listing. Continue only if you want to contact the seller.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('consent-contact'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('I consent'),
          ),
        ],
      ),
    );
    if (consent != true ||
        !context.mounted ||
        !identical(controller, widget.controller) ||
        controller.classifiedFilter.viewerAddressId != viewerAddressId) {
      return;
    }
    final value = await controller.revealContact(
      item.id,
      item.whatsAppEnabled ? 'WHATSAPP' : 'PHONE',
      expectedViewerAddressId: viewerAddressId,
    );
    if (context.mounted &&
        identical(controller, widget.controller) &&
        controller.classifiedFilter.viewerAddressId == viewerAddressId &&
        value?.listingId == item.id &&
        value?.contactRevealed.isNotEmpty == true) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Seller contact'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(value!.contactRevealed),
              const Text(
                'Choose an app below. Opening the dialer or WhatsApp does not send a message.',
              ),
              if (value.telephoneUri != null)
                OutlinedButton.icon(
                  key: const ValueKey('classified-open-dialer'),
                  onPressed: () => _openMarketplaceLink(
                    context,
                    widget.linkLauncher,
                    value.telephoneUri!,
                  ),
                  icon: const Icon(Icons.phone_outlined),
                  label: const Text('Open phone dialer'),
                ),
              if (item.whatsAppEnabled && value.whatsAppUri != null)
                OutlinedButton.icon(
                  key: const ValueKey('classified-open-whatsapp'),
                  onPressed: () => _openMarketplaceLink(
                    context,
                    widget.linkLauncher,
                    value.whatsAppUri!,
                  ),
                  icon: const Icon(Icons.chat_outlined),
                  label: const Text('Open WhatsApp'),
                ),
              if (item.whatsAppEnabled && value.whatsAppUri == null)
                const Text(
                  'WhatsApp needs a phone number with an international country code. The displayed number remains available for a phone call.',
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    }
  }
}

final class ClassifiedPostingWizard extends StatefulWidget {
  const ClassifiedPostingWizard({
    required this.controller,
    this.mediaCoordinator,
    this.listing,
    this.initialCategory = 'ELECTRONICS',
    super.key,
  });
  final Phase5Controller controller;
  final ClassifiedListing? listing;
  final String initialCategory;
  final CommunityMediaCoordinator? mediaCoordinator;
  @override
  State<ClassifiedPostingWizard> createState() =>
      _ClassifiedPostingWizardState();
}

class _ClassifiedPostingWizardState extends State<ClassifiedPostingWizard> {
  int _step = 0;
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _price = TextEditingController();
  final _contact = TextEditingController();
  final _locality = TextEditingController();
  final _mediaAssetIds = <String>[];
  String _category = 'ELECTRONICS';
  bool _whatsApp = false;
  bool _mediaBusy = false;
  bool _submitting = false;
  String? _submissionError;
  String? _mediaMessage;
  late final ClassifiedJobDraft _job;
  late final ClassifiedMatrimonyDraft _matrimony;
  ClassifiedRegistration _registration = const ClassifiedRegistration();

  @override
  void initState() {
    super.initState();
    final listing = widget.listing;
    _category = widget.initialCategory;
    _job = ClassifiedJobDraft(listing?.job);
    _matrimony = ClassifiedMatrimonyDraft(listing?.matrimony);
    final location = listing?.registeredLocation;
    if (location != null) {
      _registration = ClassifiedRegistration(
        cityId: location.cityId,
        cityName: location.cityName,
        neighborhoodId: location.neighborhoodId,
        neighborhoodName: location.neighborhoodName,
      );
    }
    if (listing == null) return;
    _title.text = listing.title;
    _description.text = listing.description;
    _price.text = classifiedAmountInput(listing.price.amountMinor);
    _locality.text = listing.locality;
    _category = listing.category;
    _whatsApp = listing.whatsAppEnabled;
    _mediaAssetIds.addAll(
      listing.media.map((image) => image.assetId).where((id) => id.isNotEmpty),
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _price.dispose();
    _contact.dispose();
    _locality.dispose();
    _job.dispose();
    _matrimony.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || _mediaBusy || widget.controller.state.busy) return;
    final amount = _category == 'JOBS' || _category == 'MATRIMONY'
        ? 0
        : classifiedMinorUnits(_price.text);
    if (_title.text.trim().length < 4 ||
        _description.text.trim().length < 8 ||
        amount == null ||
        amount < 0 ||
        (widget.listing == null || _contact.text.isNotEmpty) &&
            (marketplaceContactNumber(_contact.text) == null ||
                (_whatsApp && !(_contact.text.trim().startsWith('+')))) ||
        _locality.text.trim().length < 2 ||
        widget.controller.classifiedDiscovery != null &&
            _registration.cityId.isEmpty) {
      setState(
        () => _submissionError =
            'Complete the listing details, registered location and phone number. WhatsApp numbers need an international country code.',
      );
      return;
    }
    Map<String, Object?>? job, matrimony;
    try {
      if (_category == 'JOBS') job = _job.toJson();
      if (_category == 'MATRIMONY') matrimony = _matrimony.toJson();
    } on FormatException catch (error) {
      setState(() => _submissionError = error.message);
      return;
    }
    setState(() {
      _submitting = true;
      _submissionError = null;
    });
    try {
      final input = <String, Object?>{
        'category': _category,
        'title': _title.text.trim(),
        'description': _description.text.trim(),
        'price': {
          'amount_minor': amount,
          'currency': widget.controller.currency,
        },
        'locality': _locality.text.trim(),
        'media_asset_ids': List<String>.unmodifiable(_mediaAssetIds),
        'contact': _contact.text.trim(),
        'whatsapp_enabled': _whatsApp,
        if (widget.controller.classifiedDiscovery != null)
          'city_id': _registration.cityId,
        if (widget.controller.classifiedDiscovery != null)
          'neighborhood_id': _registration.neighborhoodId,
        'job': ?job,
        'matrimony': ?matrimony,
      };
      final saved = widget.listing == null
          ? await (() async {
              await widget.controller.createClassified(input);
              return widget.controller.state.status != Phase5Status.failure;
            })()
          : await widget.controller.saveOwnedClassified(widget.listing!, input);
      if (mounted && saved) {
        Navigator.pop(context);
      } else if (mounted) {
        setState(
          () => _submissionError =
              widget.controller.state.message ??
              'The ad could not be submitted. Retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _capturePhoto() async {
    final coordinator = widget.mediaCoordinator;
    if (_mediaBusy || _mediaAssetIds.length >= 5) return;
    if (coordinator == null) {
      setState(
        () => _mediaMessage =
            'Photos are temporarily unavailable on this device. You can continue without them.',
      );
      return;
    }
    setState(() {
      _mediaBusy = true;
      _mediaMessage = null;
    });
    try {
      final assetId = await coordinator.captureAndUpload(
        CommunityMediaKind.classifiedImage,
      );
      if (!mounted) return;
      setState(() {
        if (assetId == null) {
          _mediaMessage = 'Photo capture cancelled.';
        } else if (!_mediaAssetIds.contains(assetId)) {
          _mediaAssetIds.add(assetId);
          _mediaMessage = 'Photo uploaded for safety checks.';
        }
      });
    } on CommunityCaptureException catch (error) {
      if (mounted) setState(() => _mediaMessage = error.message);
    } on StateError {
      if (mounted) {
        setState(
          () => _mediaMessage =
              'The photo could not be uploaded. Please try again.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _mediaMessage =
              'The photo could not be uploaded. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _mediaBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.listing == null
            ? _category == 'JOBS'
                  ? 'Post a job'
                  : _category == 'MATRIMONY'
                  ? 'Create a matrimony profile'
                  : 'Post a classified'
            : 'Edit classified',
      ),
    ),
    body: Planext4uReadingPane(
      child: SafeArea(
        child: Stepper(
          currentStep: _step,
          onStepContinue: _submitting || _mediaBusy
              ? null
              : () {
                  if (_step < 3) {
                    setState(() => _step++);
                  } else {
                    unawaited(_submit());
                  }
                },
          onStepCancel: _step == 0 ? null : () => setState(() => _step--),
          controlsBuilder: (context, details) => Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Row(
              children: [
                FilledButton(
                  key: ValueKey(
                    details.stepIndex == 3
                        ? 'submit-classified'
                        : 'classified-next-${details.stepIndex}',
                  ),
                  onPressed: details.onStepContinue,
                  child: Text(
                    _step == 3
                        ? (widget.listing == null
                              ? 'Submit for review'
                              : 'Save ad changes')
                        : 'Continue',
                  ),
                ),
                const SizedBox(width: 8),
                if (details.onStepCancel != null)
                  TextButton(
                    onPressed: details.onStepCancel,
                    child: const Text('Back'),
                  ),
              ],
            ),
          ),
          steps: [
            Step(
              title: const Text('Category'),
              content: DropdownButtonFormField(
                initialValue: _category,
                items:
                    {
                          if (widget.listing != null) widget.listing!.category,
                          'ELECTRONICS',
                          'JOBS',
                          'MATRIMONY',
                          'REAL_ESTATE',
                          'USED_GOODS',
                          'FURNITURE',
                          'VEHICLES',
                          'SERVICES',
                          'OTHER',
                        }
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(classifiedLabel(value)),
                          ),
                        )
                        .toList(),
                onChanged: (value) => setState(() => _category = value!),
              ),
            ),
            Step(
              title: Text(
                _category == 'JOBS'
                    ? 'Job details'
                    : _category == 'MATRIMONY'
                    ? 'Profile details'
                    : 'Details',
              ),
              content: Column(
                children: [
                  TextField(
                    key: const ValueKey('classified-title'),
                    controller: _title,
                    decoration: const InputDecoration(labelText: 'Title'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('classified-description'),
                    controller: _description,
                    maxLength: 5000,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  if (_category == 'JOBS')
                    ClassifiedJobFields(
                      draft: _job,
                      currency: widget.controller.currency,
                      onChanged: () => setState(() {}),
                    ),
                  if (_category == 'MATRIMONY')
                    ClassifiedMatrimonyFields(
                      draft: _matrimony,
                      onChanged: () => setState(() {}),
                    ),
                ],
              ),
            ),
            Step(
              title: Text(
                _category == 'JOBS' || _category == 'MATRIMONY'
                    ? 'Photos'
                    : 'Price & photos',
              ),
              content: Column(
                children: [
                  if (_category != 'JOBS' && _category != 'MATRIMONY')
                    TextField(
                      key: const ValueKey('classified-price'),
                      controller: _price,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Price (${widget.controller.currency})',
                      ),
                    ),
                  ListTile(
                    leading: const Icon(Icons.add_photo_alternate_outlined),
                    title: Text('${_mediaAssetIds.length} of 5 ad photos'),
                    subtitle: const Text(
                      'Photos are checked before they appear in your listing.',
                    ),
                    trailing: IconButton(
                      key: const ValueKey('capture-classified-photo'),
                      tooltip: 'Capture classified photo',
                      onPressed: _mediaBusy || _mediaAssetIds.length >= 5
                          ? null
                          : _capturePhoto,
                      icon: _mediaBusy
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.add_a_photo_outlined),
                    ),
                  ),
                  for (var index = 0; index < _mediaAssetIds.length; index++)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.lock_outline),
                      title: Text('Private photo ${index + 1}'),
                      trailing: IconButton(
                        key: ValueKey('remove-classified-photo-$index'),
                        tooltip: 'Remove photo ${index + 1}',
                        onPressed: _mediaBusy
                            ? null
                            : () => setState(
                                () => _mediaAssetIds.removeAt(index),
                              ),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                  if (_mediaMessage != null)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _mediaMessage!,
                        key: const ValueKey('classified-media-message'),
                      ),
                    ),
                ],
              ),
            ),
            Step(
              title: const Text('Safe contact'),
              content: Column(
                children: [
                  if (_submissionError != null)
                    Text(
                      _submissionError!,
                      key: const ValueKey('classified-submit-error'),
                    ),
                  TextField(
                    key: const ValueKey('classified-locality'),
                    controller: _locality,
                    decoration: const InputDecoration(labelText: 'Locality'),
                  ),
                  if (widget.controller.classifiedDiscovery != null)
                    ClassifiedRegistrationPicker(
                      remote: widget.controller.classifiedDiscovery!,
                      initialLocation: widget.listing?.registeredLocation,
                      onChanged: (value) {
                        setState(() {
                          _registration = value;
                          if (_locality.text.isEmpty &&
                              value.cityName.isNotEmpty) {
                            _locality.text = value.neighborhoodName.isEmpty
                                ? value.cityName
                                : '${value.neighborhoodName}, ${value.cityName}';
                          }
                        });
                      },
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('classified-contact'),
                    controller: _contact,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'Phone number',
                      helperText: widget.listing == null
                          ? 'Masked until a buyer explicitly consents.'
                          : 'Leave blank to keep your current masked contact.',
                    ),
                  ),
                  SwitchListTile(
                    value: _whatsApp,
                    onChanged: (value) => setState(() => _whatsApp = value),
                    title: const Text('Allow WhatsApp handoff'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

final class _EmergencyTab extends StatefulWidget {
  const _EmergencyTab({
    required this.controller,
    required this.state,
    required this.locationPlatform,
  });
  final DeviceLocationPlatform locationPlatform;
  final Phase5Controller controller;
  final Phase5State state;
  @override
  State<_EmergencyTab> createState() => _EmergencyTabState();
}

class _EmergencyTabState extends State<_EmergencyTab> {
  bool _consent = false;
  bool _locating = false;
  bool _locationError = false;
  bool _descriptionError = false;
  int _requestEpoch = 0;
  final _description = TextEditingController();
  String _category = 'MEDICAL';

  @override
  void didUpdateWidget(_EmergencyTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller) ||
        !identical(oldWidget.locationPlatform, widget.locationPlatform)) {
      _requestEpoch++;
      _consent = _locating = _locationError = _descriptionError = false;
      _category = 'MEDICAL';
      _description.clear();
    }
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _request() async {
    if (!_consent || _locating || widget.controller.state.emergenciesBusy) {
      return;
    }
    final description = _description.text.trim();
    if (!isEmergencyDescriptionValid(description)) {
      setState(() => _descriptionError = true);
      return;
    }
    final owner = widget.controller;
    final category = _category;
    final epoch = ++_requestEpoch;
    bool current() => mounted && epoch == _requestEpoch;
    setState(() {
      _locating = true;
      _locationError = _descriptionError = false;
    });
    try {
      final location = await acquireFreshDeviceLocation(
        widget.locationPlatform,
      );
      if (!mounted ||
          !current() ||
          !_consent ||
          ModalRoute.of(context)?.isCurrent == false ||
          DefaultTabController.of(context).index != 3) {
        return;
      }
      final confirmed = await owner.createEmergency(
        category: category,
        description: description,
        latitude: location.latitude,
        longitude: location.longitude,
        accuracyM: location.accuracyMetres,
        capturedAt: location.capturedAt,
      );
      if (current() && confirmed) {
        _description.clear();
        setState(() => _consent = false);
      }
    } catch (_) {
      if (current()) setState(() => _locationError = true);
    } finally {
      if (current()) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = Planext4uLocalizations.of(context);
    final copy = strings.emergency;
    final state = widget.state;
    final submitting = state.emergencyStatus == Phase5Status.submitting;
    final requests = state.emergencies;
    final notice = switch (state.emergencyNotice) {
      EmergencyRequestNotice.sent => EmergencyText.sent,
      EmergencyRequestNotice.sharingStopped => EmergencyText.sharingStopped,
      EmergencyRequestNotice.requestUnconfirmed => EmergencyText.unconfirmed,
      EmergencyRequestNotice.sharingUnconfirmed =>
        EmergencyText.sharingUnconfirmed,
      null => null,
    };
    return ListView(
      key: const ValueKey('phase5-emergency-tab'),
      padding: const EdgeInsets.all(16),
      children: [
        const EmergencyServicesNotice(),
        const SizedBox(height: Planext4uSpacing.x4),
        Planext4uSectionHeader(title: copy(EmergencyText.assistance)),
        const SizedBox(height: Planext4uSpacing.x3),
        DropdownButtonFormField<String>(
          key: ValueKey(widget.controller),
          initialValue: _category,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: copy(EmergencyText.assistanceType),
          ),
          items: [
            for (final category in [
              'MEDICAL',
              'SAFETY',
              'FIRE',
              'ACCIDENT',
              'OTHER',
            ])
              DropdownMenuItem(
                value: category,
                child: Text(strings.emergencyCategory(category)),
              ),
          ],
          onChanged: _locating
              ? null
              : (value) {
                  if (value != null) setState(() => _category = value);
                },
        ),
        const SizedBox(height: Planext4uSpacing.x3),
        TextField(
          key: const ValueKey('emergency-description'),
          controller: _description,
          readOnly: _locating,
          maxLength: 2000,
          maxLines: 3,
          onChanged: (_) {
            if (_descriptionError) setState(() => _descriptionError = false);
          },
          decoration: InputDecoration(
            labelText: copy(EmergencyText.description),
            errorText: _descriptionError
                ? copy(EmergencyText.descriptionInvalid)
                : null,
            errorMaxLines: 5,
          ),
        ),
        CheckboxListTile(
          key: const ValueKey('emergency-location-consent'),
          value: _consent,
          onChanged: submitting
              ? null
              : (value) => setState(() {
                  _consent = value ?? false;
                  if (!_consent && _locating) {
                    // Re-consent is a new action and cannot revive a previous fix.
                    _requestEpoch++;
                    _locating = false;
                  }
                }),
          title: Text(copy(EmergencyText.consent)),
          subtitle: Text(copy(EmergencyText.locationUse)),
        ),
        if (_locationError)
          Semantics(
            liveRegion: true,
            child: Text(copy(EmergencyText.locationFailed)),
          ),
        FilledButton.icon(
          key: const ValueKey('request-emergency'),
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed:
              _consent &&
                  !_locating &&
                  !state.emergenciesBusy &&
                  state.emergencyNotice !=
                      EmergencyRequestNotice.requestUnconfirmed
              ? _request
              : null,
          icon: const Icon(Icons.sos),
          label: Text(
            copy(
              _locating && !submitting
                  ? EmergencyText.locating
                  : EmergencyText.request,
            ),
          ),
        ),
        if (notice != null)
          Padding(
            padding: const EdgeInsets.only(top: Planext4uSpacing.x3),
            child: Semantics(liveRegion: true, child: Text(copy(notice))),
          ),
        const SizedBox(height: Planext4uSpacing.x5),
        Planext4uSectionHeader(
          title: copy(EmergencyText.myRequests),
          actionLabel: copy(EmergencyText.refresh),
          onAction: state.emergenciesBusy
              ? null
              : widget.controller.loadEmergencies,
        ),
        if (state.emergencyStatus == Phase5Status.loading)
          const LinearProgressIndicator(),
        if (state.emergencyStatus == Phase5Status.failure && notice == null)
          Semantics(
            liveRegion: true,
            child: Text(copy(EmergencyText.requestsUnavailable)),
          )
        else if (state.emergencyStatus == Phase5Status.ready &&
            requests.isEmpty)
          Text(copy(EmergencyText.noRequests)),
        for (final item in requests)
          Card(
            margin: const EdgeInsets.only(top: Planext4uSpacing.x2),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: Planext4uSpacing.x2,
                    runSpacing: Planext4uSpacing.x1,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        strings.emergencyCategory(item.category),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Planext4uStatusPill(
                        label: strings.emergencyStatus(item.status),
                        tone: item.status == 'RESOLVED'
                            ? Planext4uStatusTone.neutral
                            : Planext4uStatusTone.warning,
                      ),
                    ],
                  ),
                  Text(item.description),
                  Text(
                    copy(
                      item.assignedResponder.isEmpty
                          ? EmergencyText.waitingResponder
                          : EmergencyText.assignedResponder,
                    ),
                  ),
                  Text(
                    item.escalationLevel > 0
                        ? copy(
                            EmergencyText.escalation,
                            value: '${item.escalationLevel}',
                          )
                        : copy(
                            EmergencyText.responseTarget,
                            value: formatIndiaTime(context, item.slaDeadline),
                          ),
                  ),
                  Text(
                    item.location == null
                        ? copy(EmergencyText.locationHidden)
                        : copy(
                            EmergencyText.accuracy,
                            value: '${item.location!.accuracyM.round()}',
                          ),
                  ),
                  if (item.locationConsent &&
                      item.allowedActions.contains('REVOKE_LOCATION'))
                    TextButton.icon(
                      key: ValueKey('revoke-location-${item.id}'),
                      onPressed: state.emergenciesBusy
                          ? null
                          : () => widget.controller.revokeEmergencyLocation(
                              item.id,
                            ),
                      icon: const Icon(Icons.location_off_outlined),
                      label: Text(copy(EmergencyText.stopSharing)),
                    ),
                  OutlinedButton.icon(
                    key: ValueKey('open-emergency-${item.id}'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => EmergencyAssistanceScreen(
                          controller: widget.controller,
                          request: item,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.support_agent_outlined),
                    label: Text(copy(EmergencyText.responderChat)),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

final class EmergencyAssistanceScreen extends StatefulWidget {
  const EmergencyAssistanceScreen({
    required this.controller,
    required this.request,
    super.key,
  });
  final Phase5Controller controller;
  final EmergencyAssistance request;
  @override
  State<EmergencyAssistanceScreen> createState() =>
      _EmergencyAssistanceScreenState();
}

class _EmergencyAssistanceScreenState extends State<EmergencyAssistanceScreen> {
  final _body = TextEditingController();
  List<EmergencyMessage>? _messages;
  ({String body, String key})? _pending;
  String? _sendStatus;
  bool _loading = false;
  bool _loadFailed = false;
  bool _sending = false;
  int _scope = 0;
  ApiCancellationToken _cancellation = ApiCancellationToken();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(EmergencyAssistanceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.controller, widget.controller) &&
        oldWidget.request.id == widget.request.id) {
      return;
    }
    _scope++;
    _cancellation.cancel();
    _cancellation = ApiCancellationToken();
    _body.clear();
    _pending = null;
    _messages = null;
    _sendStatus = null;
    _loading = _loadFailed = _sending = false;
    unawaited(_load());
  }

  @override
  void dispose() {
    _cancellation.cancel();
    _body.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading || _sending) return;
    final scope = _scope;
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final messages = await widget.controller.emergencyMessages(
        widget.request.id,
        cancellationToken: _cancellation,
      );
      if (_isCurrent(scope)) setState(() => _messages = messages);
    } catch (_) {
      if (_isCurrent(scope)) setState(() => _loadFailed = true);
    } finally {
      if (_isCurrent(scope)) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    if (_loading || _sending || widget.request.status == 'RESOLVED') return;
    final value = _pending?.body ?? _body.text.trim();
    if (value.isEmpty) return;
    if (value.runes.length > 2000) {
      setState(() => _sendStatus = 'Shorten your update to 2,000 characters.');
      return;
    }
    final scope = _scope;
    final pending = _pending ?? (body: value, key: IdempotencyKey.generate());
    setState(() {
      _pending = pending;
      _sending = true;
      _sendStatus = 'Sending emergency update…';
    });
    try {
      final receipt = await widget.controller.sendEmergencyMessage(
        widget.request.id,
        pending.body,
        idempotencyKey: pending.key,
        cancellationToken: _cancellation,
      );
      if (!_isCurrent(scope)) return;
      _body.clear();
      setState(() {
        _messages = [
          ...?_messages?.where((message) => message.id != receipt.id),
          receipt,
        ];
        _pending = null;
        _sendStatus = 'Emergency update sent.';
      });
    } catch (_) {
      if (_isCurrent(scope)) {
        setState(
          () => _sendStatus =
              'Delivery is unconfirmed. Retry this exact update when connected.',
        );
      }
    } finally {
      if (_isCurrent(scope)) setState(() => _sending = false);
    }
  }

  bool _isCurrent(int scope) =>
      mounted && _scope == scope && ModalRoute.of(context)?.isActive != false;

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Emergency response'),
        actions: [
          IconButton(
            tooltip: 'Refresh responder updates',
            onPressed: _loading || _sending ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Planext4uReadingPane(
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: 1 + (_messages?.length ?? 0),
                  itemBuilder: (context, index) {
                    if (index == 0) return _requestHeader(context);
                    final message = _messages![index - 1];
                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.verified_user_outlined),
                        title: Text(message.body),
                        subtitle: Text(
                          '${message.senderId} · ${message.status}',
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (request.status != 'RESOLVED')
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_sendStatus case final status?)
                        Semantics(liveRegion: true, child: Text(status)),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const ValueKey('emergency-message-body'),
                              controller: _body,
                              readOnly: _pending != null,
                              maxLength: 2000,
                              decoration: const InputDecoration(
                                labelText: 'Update responder',
                                counterText: '',
                              ),
                            ),
                          ),
                          IconButton(
                            key: const ValueKey('send-emergency-message'),
                            tooltip: _pending == null
                                ? 'Send emergency update'
                                : 'Retry emergency update',
                            onPressed: _loading || _sending ? null : _send,
                            icon: Icon(
                              _pending == null ? Icons.send : Icons.refresh,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _requestHeader(BuildContext context) {
    final request = widget.request;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: const CircleAvatar(child: Icon(Icons.sos)),
          title: Text('${request.category} · ${request.status}'),
          subtitle: Text(
            request.assignedResponder.isEmpty
                ? 'Dispatch is finding a verified responder.'
                : 'Verified responder ${request.assignedResponder}',
          ),
          trailing: Badge(label: Text('L${request.escalationLevel}')),
        ),
        if (request.location case final location?)
          Card(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.my_location),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '${location.latitude.toStringAsFixed(4)}, '
                      '${location.longitude.toStringAsFixed(4)} · '
                      'accuracy ±${location.accuracyM.round()} m',
                    ),
                  ),
                ],
              ),
            ),
          ),
        const Divider(),
        if (_loading) const LinearProgressIndicator(),
        if (_loadFailed)
          Semantics(
            liveRegion: true,
            child: const Text(
              'Responder updates could not be loaded. Use Refresh responder updates to retry.',
            ),
          )
        else if (_messages?.isEmpty == true)
          const Text(
            'No responder messages yet. Refresh to check for updates.',
          ),
      ],
    );
  }
}

Future<String?> _textDialog(
  BuildContext context, {
  required String title,
  required String label,
  String initial = '',
}) async {
  final controller = TextEditingController(text: initial);
  final value = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(labelText: label),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, controller.text.trim()),
          child: const Text('Continue'),
        ),
      ],
    ),
  );
  controller.dispose();
  return value?.isEmpty == true ? null : value;
}

String _remaining(DateTime expiry) {
  final duration = expiry.difference(DateTime.now().toUtc());
  if (duration.isNegative) return 'Expired';
  if (duration.inHours > 0) return '${duration.inHours}h left';
  return '${duration.inMinutes}m left';
}

Future<void> _captureFeedback(BuildContext context, String message) =>
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Community media'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );

final class _MarketplaceWorkspaceScreen extends StatefulWidget {
  const _MarketplaceWorkspaceScreen({
    required this.controller,
    this.initialView = 'homes',
    this.mediaCoordinator,
  });
  final Phase5Controller controller;
  final CommunityMediaCoordinator? mediaCoordinator;
  final String initialView;
  @override
  State<_MarketplaceWorkspaceScreen> createState() =>
      _MarketplaceWorkspaceScreenState();
}

class _MarketplaceWorkspaceScreenState
    extends State<_MarketplaceWorkspaceScreen> {
  late String _view = widget.initialView;
  bool _withdrawing = false;
  Future<void> _withdraw({HomeListing? home, ClassifiedListing? ad}) async {
    if (_withdrawing) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Withdraw this listing?'),
        content: const Text(
          'The listing will no longer be public. Existing inquiry and visit records remain available. Withdrawal is permanent; any paid promotion keeps its original deadline.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep listing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Withdraw'),
          ),
        ],
      ),
    );
    if (!mounted || accepted != true) return;
    setState(() => _withdrawing = true);
    try {
      final saved = home != null
          ? await widget.controller.withdrawOwnedHome(home)
          : await widget.controller.withdrawOwnedClassified(ad!);
      if (mounted && !saved) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.controller.state.message ??
                  'Withdrawal could not be saved. Refresh or retry.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _withdrawing = false);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(widget.controller.loadMarketplace());
    });
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (context, _) {
      final state = widget.controller.state;
      return Scaffold(
        appBar: AppBar(
          title: const Text('My marketplace'),
          actions: [
            IconButton(
              tooltip: 'Refresh marketplace',
              onPressed: state.marketplaceLoading
                  ? null
                  : widget.controller.loadMarketplace,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: Planext4uReadingPane(
          maxWidth: 920,
          child: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry in const {
                      'homes': 'Homes',
                      'classifieds': 'My ads',
                      'activity': 'Activity',
                    }.entries)
                      ChoiceChip(
                        label: Text(entry.value),
                        selected: _view == entry.key,
                        onSelected: (_) => setState(() => _view = entry.key),
                      ),
                  ],
                ),
                if (state.marketplaceLoading) const LinearProgressIndicator(),
                if (state.marketplaceError != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(state.marketplaceError!),
                          TextButton(
                            onPressed: state.marketplaceLoading
                                ? null
                                : widget.controller.loadMarketplace,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                if (_view == 'homes') ...[
                  if (widget.controller.supportsHostedMarketplace)
                    OutlinedButton.icon(
                      key: const ValueKey('marketplace-verify-owner'),
                      onPressed: state.marketplaceLoading
                          ? null
                          : () => _showMarketplaceHostedFlow(
                              context,
                              widget.controller,
                            ),
                      icon: const Icon(Icons.verified_user_outlined),
                      label: const Text('Verify owner identity'),
                    ),
                  const Text('Your saved drafts and published homes'),
                  if (!state.marketplaceLoading && state.ownedHomes.isEmpty)
                    const ListTile(
                      title: Text('No owned homes yet'),
                      subtitle: Text(
                        'Create a listing from Homes. Drafts remain here after restart.',
                      ),
                    ),
                  for (final item in state.ownedHomes) ...[
                    ListTile(
                      title: Text(item.title),
                      subtitle: Text(
                        '${item.status.replaceAll('_', ' ')} • ${item.kycVerified ? 'Owner verified' : 'Verification required'}',
                      ),
                    ),
                    _HomeCard(item: item, controller: widget.controller),
                    if (widget.controller.supportsOwnerCommands)
                      Wrap(
                        spacing: 8,
                        children: [
                          if (item.allowedActions.contains('EDIT'))
                            OutlinedButton(
                              key: ValueKey('edit-owned-home-${item.id}'),
                              onPressed: state.busy || _withdrawing
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => HomeListingForm(
                                          controller: widget.controller,
                                          listing: item,
                                          mediaCoordinator:
                                              widget.mediaCoordinator,
                                        ),
                                      ),
                                    ),
                              child: const Text('Edit home'),
                            ),
                          if (item.allowedActions.contains('WITHDRAW'))
                            TextButton(
                              key: ValueKey('withdraw-owned-home-${item.id}'),
                              onPressed: state.busy || _withdrawing
                                  ? null
                                  : () => _withdraw(home: item),
                              child: const Text('Withdraw home'),
                            ),
                        ],
                      ),
                  ],
                ],
                if (_view == 'classifieds') ...[
                  const Text(
                    'Your ads, including pending review and expired ads',
                  ),
                  if (!state.marketplaceLoading &&
                      state.ownedClassifieds.isEmpty)
                    const ListTile(title: Text('No owned ads yet')),
                  for (final item in state.ownedClassifieds)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              item.title,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              '${item.status.replaceAll('_', ' ')} • ${item.price.display()}',
                            ),
                            Text(item.locality),
                            if (widget.controller.supportsOwnerCommands)
                              Wrap(
                                spacing: 8,
                                children: [
                                  if (item.allowedActions.contains('EDIT'))
                                    OutlinedButton(
                                      key: ValueKey('edit-owned-ad-${item.id}'),
                                      onPressed: state.busy || _withdrawing
                                          ? null
                                          : () => Navigator.of(context).push(
                                              MaterialPageRoute<void>(
                                                builder: (_) =>
                                                    ClassifiedPostingWizard(
                                                      controller:
                                                          widget.controller,
                                                      listing: item,
                                                      mediaCoordinator: widget
                                                          .mediaCoordinator,
                                                    ),
                                              ),
                                            ),
                                      child: const Text('Edit ad'),
                                    ),
                                  if (item.allowedActions.contains('WITHDRAW'))
                                    TextButton(
                                      key: ValueKey(
                                        'withdraw-owned-ad-${item.id}',
                                      ),
                                      onPressed: state.busy || _withdrawing
                                          ? null
                                          : () => _withdraw(ad: item),
                                      child: const Text('Withdraw ad'),
                                    ),
                                ],
                              ),
                            if (item.media.isNotEmpty)
                              _ListingGallery(
                                controller: widget.controller,
                                media: item.media,
                              ),
                            if (item.allowedActions.contains('UPGRADE') &&
                                widget.controller.supportsHostedMarketplace)
                              OutlinedButton(
                                onPressed: state.marketplaceLoading
                                    ? null
                                    : () => _showMarketplaceHostedFlow(
                                        context,
                                        widget.controller,
                                        kind: 'CLASSIFIED',
                                        listingId: item.id,
                                        plan: 'FEATURED',
                                      ),
                                child: const Text('Promote ad'),
                              ),
                            if (item.allowedActions.contains('REPOST'))
                              OutlinedButton(
                                onPressed: state.marketplaceLoading
                                    ? null
                                    : () async {
                                        await widget.controller
                                            .repostClassified(item.id);
                                        await widget.controller
                                            .loadMarketplace();
                                      },
                                child: const Text('Repost expired ad'),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
                if (_view == 'activity') ...[
                  Text(
                    'Home inquiries',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (!state.marketplaceLoading && state.homeInquiries.isEmpty)
                    const ListTile(title: Text('No inquiries yet')),
                  for (final item in state.homeInquiries)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              item.listingTitle,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(item.status.replaceAll('_', ' ')),
                            SelectableText(item.message),
                            if (item.response.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              const Text('Owner response'),
                              SelectableText(item.response),
                            ],
                            Wrap(
                              spacing: 8,
                              children: [
                                if (item.allowedActions.contains('ANSWERED'))
                                  TextButton(
                                    onPressed: state.marketplaceLoading
                                        ? null
                                        : () => _replyInquiry(context, item),
                                    child: const Text('Reply to inquiry'),
                                  ),
                                if (item.allowedActions.contains('CLOSED'))
                                  TextButton(
                                    onPressed: state.marketplaceLoading
                                        ? null
                                        : () => widget.controller
                                              .transitionInquiry(
                                                item,
                                                'CLOSED',
                                              ),
                                    child: const Text('Close inquiry'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Text(
                    'Home visits',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (!state.marketplaceLoading && state.homeVisits.isEmpty)
                    const ListTile(title: Text('No visit requests yet')),
                  for (final item in state.homeVisits)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              item.listingTitle,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(item.scheduledAt.toLocal().toString()),
                            Text(item.status.replaceAll('_', ' ')),
                            Wrap(
                              spacing: 8,
                              children: [
                                for (final action in item.allowedActions)
                                  TextButton(
                                    onPressed: state.marketplaceLoading
                                        ? null
                                        : () => widget.controller
                                              .transitionVisit(item, action),
                                    child: Text(switch (action) {
                                      'CONFIRMED' => 'Confirm visit',
                                      'DECLINED' => 'Decline visit',
                                      'CANCELLED' => 'Cancel visit',
                                      'COMPLETED' => 'Mark visited',
                                      _ => action,
                                    }),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
  Future<void> _replyInquiry(BuildContext context, HomeInquiry item) =>
      showDialog<void>(
        context: context,
        builder: (_) =>
            _MarketplaceInquiryReply(controller: widget.controller, item: item),
      );
}

final class _ListingGallery extends StatelessWidget {
  const _ListingGallery({
    required this.controller,
    required this.media,
    super.key,
  });
  final Phase5Controller controller;
  final List<MarketplaceImage> media;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 180,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: media.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (context, index) =>
          _ListingImage(controller: controller, image: media[index]),
    ),
  );
}

final class _ListingImage extends StatefulWidget {
  const _ListingImage({required this.controller, required this.image});
  final Phase5Controller controller;
  final MarketplaceImage image;
  @override
  State<_ListingImage> createState() => _ListingImageState();
}

class _ListingImageState extends State<_ListingImage>
    with WidgetsBindingObserver {
  MarketplaceResolvedImage? _resolved;
  String? _error;
  bool _loading = false;
  Timer? _expiry;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  @override
  void didUpdateWidget(_ListingImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller) ||
        oldWidget.image.assetId != widget.image.assetId ||
        oldWidget.image.resolvePath != widget.image.resolvePath) {
      _clear();
      final controller = widget.controller, image = widget.image;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            identical(controller, widget.controller) &&
            image.assetId == widget.image.assetId &&
            image.resolvePath == widget.image.resolvePath) {
          unawaited(_load());
        }
      });
    }
  }

  Future<void> _load() async {
    if (_loading) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final value = await widget.controller.resolveListingImage(widget.image);
      if (!mounted || generation != _generation) return;
      _expiry?.cancel();
      _expiry = Timer(
        value.expiresAt.difference(DateTime.now().toUtc()),
        () => _clear(),
      );
      setState(() {
        _resolved = value;
        _loading = false;
      });
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() {
          _loading = false;
          _error = 'Photo unavailable';
        });
      }
    }
  }

  void _clear() {
    _generation++;
    _expiry?.cancel();
    final previous = _resolved;
    _resolved = null;
    _loading = false;
    if (previous != null) {
      unawaited(NetworkImage(previous.url.toString()).evict());
    }
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _clear();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _expiry?.cancel();
    _generation++;
    final previous = _resolved;
    if (previous != null) {
      unawaited(NetworkImage(previous.url.toString()).evict());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 250,
    child: _resolved != null
        ? Image.network(
            _resolved!.url.toString(),
            fit: BoxFit.cover,
            semanticLabel: widget.image.altText,
            errorBuilder: (_, _, _) => _retry(),
          )
        : _loading
        ? const Center(child: CircularProgressIndicator())
        : _retry(),
  );
  Widget _retry() => Center(
    child: TextButton.icon(
      onPressed: _load,
      icon: const Icon(Icons.refresh),
      label: Text(_error ?? 'Load photo'),
    ),
  );
}

Future<String?> _homeInquiryMessage(BuildContext context) => showDialog<String>(
  context: context,
  builder: (_) => const _MarketplaceInquiryPrompt(),
);

final class _MarketplaceInquiryPrompt extends StatefulWidget {
  const _MarketplaceInquiryPrompt();
  @override
  State<_MarketplaceInquiryPrompt> createState() =>
      _MarketplaceInquiryPromptState();
}

class _MarketplaceInquiryPromptState extends State<_MarketplaceInquiryPrompt> {
  final _message = TextEditingController();
  String? _error;
  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Contact property owner'),
    content: TextField(
      key: const ValueKey('home-inquiry-message'),
      controller: _message,
      maxLines: 4,
      maxLength: 1000,
      decoration: InputDecoration(labelText: 'Your inquiry', errorText: _error),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (_message.text.trim().length < 4) {
            setState(() => _error = 'Enter at least four characters.');
            return;
          }
          Navigator.pop(context, _message.text.trim());
        },
        child: const Text('Send inquiry'),
      ),
    ],
  );
}

final class _MarketplaceInquiryReply extends StatefulWidget {
  const _MarketplaceInquiryReply({
    required this.controller,
    required this.item,
  });
  final Phase5Controller controller;
  final HomeInquiry item;
  @override
  State<_MarketplaceInquiryReply> createState() =>
      _MarketplaceInquiryReplyState();
}

class _MarketplaceInquiryReplyState extends State<_MarketplaceInquiryReply> {
  final _response = TextEditingController();
  String? _error;
  bool _busy = false;
  @override
  void dispose() {
    _response.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    if (_response.text.trim().length < 4) {
      setState(() => _error = 'Enter at least four characters.');
      return;
    }
    setState(() => _busy = true);
    await widget.controller.transitionInquiry(
      widget.item,
      'ANSWERED',
      response: _response.text.trim(),
    );
    if (!mounted) return;
    if (widget.controller.state.marketplaceError != null) {
      setState(() {
        _busy = false;
        _error = widget.controller.state.marketplaceError;
      });
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Reply to inquiry'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const ValueKey('inquiry-owner-response'),
          controller: _response,
          maxLines: 4,
          maxLength: 2000,
          decoration: const InputDecoration(labelText: 'Message to buyer'),
        ),
        if (_error != null) Text(_error!),
      ],
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _busy ? null : _send,
        child: const Text('Send reply'),
      ),
    ],
  );
}

Future<DateTime?> _homeVisitTime(BuildContext context) async {
  final now = DateTime.now();
  final date = await showDatePicker(
    context: context,
    initialDate: now.add(const Duration(days: 1)),
    firstDate: DateTime(now.year, now.month, now.day),
    lastDate: now.add(const Duration(days: 180)),
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: const TimeOfDay(hour: 10, minute: 0),
  );
  if (time == null || !context.mounted) return null;
  final when = DateTime(
    date.year,
    date.month,
    date.day,
    time.hour,
    time.minute,
  );
  if (!when.isAfter(now.add(const Duration(hours: 1)))) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Choose a visit at least one hour from now.'),
      ),
    );
    return null;
  }
  return when;
}

Future<void> _showMarketplaceHostedFlow(
  BuildContext context,
  Phase5Controller controller, {
  String? kind,
  String? listingId,
  String? plan,
}) => showDialog<void>(
  context: context,
  builder: (_) => _MarketplaceHostedDialog(
    controller: controller,
    kind: kind,
    listingId: listingId,
    plan: plan,
  ),
);

final class _MarketplaceHostedDialog extends StatefulWidget {
  const _MarketplaceHostedDialog({
    required this.controller,
    this.kind,
    this.listingId,
    this.plan,
  });
  final Phase5Controller controller;
  final String? kind, listingId, plan;
  @override
  State<_MarketplaceHostedDialog> createState() =>
      _MarketplaceHostedDialogState();
}

class _MarketplaceHostedDialogState extends State<_MarketplaceHostedDialog>
    with WidgetsBindingObserver {
  final _legalName = TextEditingController();
  HostedMarketplaceSession? _session;
  bool _busy = false, _applied = false;
  String? _error;
  int _generation = 0;
  bool get _owner => widget.kind == null;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_resume());
    });
  }

  @override
  void dispose() {
    _generation++;
    WidgetsBinding.instance.removeObserver(this);
    _legalName.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _session != null &&
        !_busy &&
        !_applied) {
      unawaited(_check());
    }
  }

  String _failure(Object error) => error is ApiFailure
      ? error.message
      : 'The secure provider could not be reached. Retry.';
  Future<void> _resume() async {
    final generation = ++_generation;
    setState(() => _busy = true);
    try {
      final session = await widget.controller.currentHostedSession(
        kind: widget.kind,
        listingId: widget.listingId,
        plan: widget.plan,
      );
      if (!mounted || generation != _generation) return;
      setState(() => _session = session);
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = _failure(error));
      }
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  Future<void> _start() async {
    if (_busy) return;
    if (_owner && _legalName.text.trim().length < 2) {
      setState(() => _error = 'Enter your legal name.');
      return;
    }
    final generation = ++_generation;
    setState(() {
      _busy = true;
      _error = null;
      _applied = false;
    });
    try {
      final session = await widget.controller.startHostedSession(
        legalName: _legalName.text.trim(),
        kind: widget.kind,
        listingId: widget.listingId,
        plan: widget.plan,
      );
      if (!mounted || generation != _generation) return;
      setState(() => _session = session);
      if (session.verified) await _applyVerified(session);
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = _failure(error));
      }
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  Future<void> _check() async {
    final current = _session;
    if (_busy || current == null) return;
    final generation = ++_generation;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final session = await widget.controller.refreshHostedSession(
        current,
        ownerVerification: _owner,
      );
      if (!mounted || generation != _generation) return;
      setState(() => _session = session);
      if (session.verified) await _applyVerified(session);
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = _failure(error));
      }
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  Future<void> _applyVerified(HostedMarketplaceSession session) async {
    if (_owner) {
      await widget.controller.loadMarketplace();
      if (mounted) setState(() => _applied = true);
    } else {
      await widget.controller.applyHostedPlan(
        session,
        widget.kind!,
        widget.listingId!,
        widget.plan!,
      );
      if (mounted) setState(() => _applied = true);
    }
  }

  Future<void> _open() async {
    final current = _session;
    if (current == null || !current.canContinue || _busy) return;
    try {
      final opened = await launchUrl(
        current.continueUrl!,
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        setState(() => _error = 'The secure page could not be opened. Retry.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The secure page could not be opened. Retry.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    final canStart =
        session == null ||
        const {'EXPIRED', 'REJECTED', 'REVOKED'}.contains(session.status);
    return AlertDialog(
      title: Text(
        _owner ? 'Verify owner identity' : 'Purchase listing promotion',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _owner
                  ? 'Complete identity checks on the secure provider page. The app checks the provider result before allowing publication.'
                  : 'The secure provider sets the price. A promotion activates only after the purchase is verified.',
            ),
            if (_owner && canStart)
              TextField(
                key: const ValueKey('marketplace-owner-legal-name'),
                controller: _legalName,
                enabled: !_busy,
                autofillHints: const [AutofillHints.name],
                decoration: const InputDecoration(labelText: 'Legal name'),
                maxLength: 120,
              ),
            if (session != null) ...[
              const SizedBox(height: 12),
              Text(
                _applied
                    ? (_owner
                          ? 'Owner identity verified'
                          : 'Promotion activated')
                    : 'Status: ${session.status.replaceAll('_', ' ')}',
                key: const ValueKey('marketplace-hosted-status'),
              ),
              if (session.price != null)
                Text('Price: ${session.price!.display()}'),
              if (session.verifiedUntil != null)
                Text(
                  'Valid until ${MaterialLocalizations.of(context).formatMediumDate(session.verifiedUntil!.toLocal())}',
                ),
              if (session.status == 'PENDING' && !session.canContinue)
                const Text(
                  'The checkout link has expired. Check the payment result before starting another purchase.',
                ),
            ],
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  key: const ValueKey('marketplace-hosted-error'),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        if (canStart)
          FilledButton(
            onPressed: _busy ? null : _start,
            child: Text(
              _owner ? 'Start verification' : 'Create secure checkout',
            ),
          ),
        if (session?.canContinue == true)
          FilledButton.icon(
            onPressed: _busy ? null : _open,
            icon: const Icon(Icons.open_in_new),
            label: const Text('Open secure page'),
          ),
        if (session != null && !_applied)
          OutlinedButton(
            key: const ValueKey('marketplace-hosted-check'),
            onPressed: _busy ? null : _check,
            child: const Text('Check provider status'),
          ),
      ],
    );
  }
}

final class _HomeMarketEstimate extends StatefulWidget {
  const _HomeMarketEstimate({
    required this.controller,
    required this.listingId,
    required this.estimate,
    this.canRequest = false,
  });
  final Phase5Controller controller;
  final String listingId;
  final HomeEstimate estimate;
  final bool canRequest;
  @override
  State<_HomeMarketEstimate> createState() => _HomeMarketEstimateState();
}

class _HomeMarketEstimateState extends State<_HomeMarketEstimate> {
  late HomeEstimate _estimate = widget.estimate;
  Timer? _expiry;
  bool _loading = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(_HomeMarketEstimate old) {
    super.didUpdateWidget(old);
    if (old.estimate != widget.estimate) {
      _estimate = widget.estimate;
      _schedule();
    }
  }

  void _schedule() {
    _expiry?.cancel();
    final expiry = _estimate.expiresAt;
    if (expiry != null && expiry.isAfter(DateTime.now().toUtc())) {
      _expiry = Timer(expiry.difference(DateTime.now().toUtc()), () {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _expiry?.cancel();
    super.dispose();
  }

  Future<void> _request() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final value = await widget.controller.homeEstimate(widget.listingId);
      if (mounted) {
        setState(() => _estimate = value);
        _schedule();
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'The market estimate could not be loaded. Retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (_estimate.available) ...[
        Text(
          'Market estimate ${_estimate.amount!.display()}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (widget.canRequest &&
            _estimate.lowerBound != null &&
            _estimate.upperBound != null)
          Text(
            'Range ${_estimate.lowerBound!.display()}–${_estimate.upperBound!.display()}',
          ),
        Text(
          'As of ${MaterialLocalizations.of(context).formatMediumDate(_estimate.asOf!.toLocal())} • ${_estimate.sampleCount} comparable records • ${_estimate.confidence.toLowerCase()} confidence',
        ),
        if (widget.canRequest && _estimate.pricePerArea != null)
          Text('${_estimate.pricePerArea!.display()} / sq ft'),
      ] else
        Text(
          _estimate.availability == 'SYNTHETIC'
              ? 'Example estimate uses synthetic data'
              : 'Market estimate unavailable',
          key: const ValueKey('home-estimate-unavailable'),
        ),
      if (_error != null) Text(_error!),
      if (_loading) const LinearProgressIndicator(),
      if (widget.canRequest && widget.controller.supportsValuation)
        TextButton.icon(
          key: const ValueKey('request-home-market-estimate'),
          onPressed: _loading ? null : _request,
          icon: const Icon(Icons.calculate_outlined),
          label: Text(
            _estimate.available
                ? 'Refresh market estimate'
                : 'Request market estimate',
          ),
        ),
    ],
  );
}

final class _HomeGeoSearchPanel extends StatefulWidget {
  const _HomeGeoSearchPanel({
    required this.controller,
    required this.locationPlatform,
    required this.query,
    required this.purpose,
    required this.onResults,
    required this.onClear,
  });
  final Phase5Controller controller;
  final DeviceLocationPlatform locationPlatform;
  final String query, purpose;
  final ValueChanged<HomeDiscoveryResult> onResults;
  final VoidCallback onClear;
  @override
  State<_HomeGeoSearchPanel> createState() => _HomeGeoSearchPanelState();
}

class _HomeGeoSearchPanelState extends State<_HomeGeoSearchPanel> {
  final _latitude = TextEditingController(),
      _longitude = TextEditingController();
  double _radius = 25;
  bool _busy = false;
  int _generation = 0;
  String? _error;
  @override
  void dispose() {
    _generation++;
    _latitude.dispose();
    _longitude.dispose();
    super.dispose();
  }

  Future<void> _search({bool useDevice = false}) async {
    if (_busy) return;
    final generation = ++_generation;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (useDevice) {
        final fix = await acquireFreshDeviceLocation(widget.locationPlatform);
        if (!mounted || generation != _generation) return;
        _latitude.text = fix.latitude.toString();
        _longitude.text = fix.longitude.toString();
      }
      final lat = double.tryParse(_latitude.text.trim()),
          lon = double.tryParse(_longitude.text.trim());
      if (lat == null ||
          lon == null ||
          !lat.isFinite ||
          !lon.isFinite ||
          lat < -90 ||
          lat > 90 ||
          lon < -180 ||
          lon > 180) {
        throw StateError(
          'Enter a valid latitude and longitude, or use your current location.',
        );
      }
      final result = await widget.controller.discoverHomes(
        centerLatitude: lat,
        centerLongitude: lon,
        radiusKM: _radius,
        query: widget.query,
        purpose: widget.purpose,
      );
      if (!mounted || generation != _generation) return;
      widget.onResults(result);
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(
          () => _error = error is StateError
              ? error.message.toString()
              : error is ApiFailure
              ? error.message
              : 'Nearby homes could not be loaded. Retry or use the ordinary list.',
        );
      }
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  void _clear() {
    _generation++;
    setState(() {
      _latitude.clear();
      _longitude.clear();
      _error = null;
      _busy = false;
    });
    widget.onClear();
  }

  @override
  Widget build(BuildContext context) => Card(
    child: ExpansionTile(
      key: const ValueKey('home-nearby-search'),
      leading: const Icon(Icons.location_searching_outlined),
      title: const Text('Search near a location'),
      subtitle: const Text('Optional location sharing • approximate areas'),
      childrenPadding: const EdgeInsets.all(12),
      children: [
        const Text(
          'Use your device location only when you choose the button below, or enter a search center. Results and maps use coarse public areas, not precise property addresses. You can clear the search center at any time.',
        ),
        OutlinedButton.icon(
          key: const ValueKey('home-use-search-location'),
          onPressed: _busy ? null : () => _search(useDevice: true),
          icon: const Icon(Icons.my_location),
          label: const Text('Use my location for home search'),
        ),
        TextField(
          key: const ValueKey('home-search-latitude'),
          controller: _latitude,
          enabled: !_busy,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          decoration: const InputDecoration(
            labelText: 'Search center latitude',
          ),
        ),
        TextField(
          key: const ValueKey('home-search-longitude'),
          controller: _longitude,
          enabled: !_busy,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          decoration: const InputDecoration(
            labelText: 'Search center longitude',
          ),
        ),
        DropdownButtonFormField<double>(
          initialValue: _radius,
          decoration: const InputDecoration(labelText: 'Approximate radius'),
          items: const [10.0, 25.0, 50.0, 100.0, 200.0]
              .map(
                (value) => DropdownMenuItem(
                  value: value,
                  child: Text('${value.toInt()} km'),
                ),
              )
              .toList(),
          onChanged: _busy ? null : (value) => setState(() => _radius = value!),
        ),
        if (_error != null) Semantics(liveRegion: true, child: Text(_error!)),
        if (_busy) const LinearProgressIndicator(),
        Wrap(
          spacing: 8,
          children: [
            FilledButton(
              key: const ValueKey('home-search-area'),
              onPressed: _busy ? null : () => _search(),
              child: const Text('Search this area'),
            ),
            TextButton(
              key: const ValueKey('home-clear-area'),
              onPressed: _clear,
              child: const Text('Clear area filter'),
            ),
          ],
        ),
      ],
    ),
  );
}
