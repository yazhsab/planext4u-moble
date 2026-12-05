import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

import 'admission.dart';
import 'customer_banner.dart';
import 'google_mobile_ads_sdk.dart';
import 'privacy_history.dart';

abstract interface class CustomerAdvertisingRemote {
  Future<PublishedAdPlacement> placement(
    CustomerAdvertisingPlacement placement,
  );
  Future<void> diagnostic(PublishedAdPlacement placement, String event);
}

final class CustomerAdvertisingApi implements CustomerAdvertisingRemote {
  CustomerAdvertisingApi({
    required ApiClient client,
    required String platform,
    required bool Function() isScopeActive,
  }) : _client = client,
       _platform = platform,
       _isScopeActive = isScopeActive {
    if (!const {'Android', 'iOS'}.contains(platform)) {
      throw const FormatException('Unsupported advertising platform.');
    }
  }
  final ApiClient _client;
  final String _platform;
  final bool Function() _isScopeActive;

  void _check() {
    if (!_isScopeActive()) {
      throw const ApiAuthenticationFailure(
        code: 'SESSION_CHANGED',
        message: 'Sign in again to continue.',
        correlationId: 'advertising-session',
      );
    }
  }

  @override
  Future<PublishedAdPlacement> placement(
    CustomerAdvertisingPlacement placement,
  ) async {
    _check();
    final result = await _client.send(
      ApiRequest.get(
        operation: 'advertising.get_placement',
        path: '/v1/advertising/placements/${placement.wireValue}',
        query: {
          'platform': [_platform],
        },
        headers: const {'Cache-Control': 'no-store'},
      ),
      PublishedAdPlacement.fromJson,
    );
    _check();
    final value = result.value;
    if (value.name != placement.wireValue ||
        value.platform != _platform ||
        value.applicationScope != 'CUSTOMER') {
      throw const FormatException(
        'Advertising placement scope does not match.',
      );
    }
    return value;
  }

  @override
  Future<void> diagnostic(PublishedAdPlacement placement, String event) async {
    _check();
    if (!placement.diagnosticsAllowed ||
        placement.admissionToken == null ||
        !const {
          'REQUESTED',
          'LOADED',
          'IMPRESSION',
          'CLICK',
          'LOAD_FAILED',
        }.contains(event)) {
      return;
    }
    // Every retry carries this original admission and event. Neither a callback
    // nor an uncertain response mints another admission or a financial receipt.
    await _client.send(
      ApiRequest.command(
        operation: 'advertising.record_diagnostic',
        method: 'POST',
        path: '/v1/advertising/diagnostics',
        body: {
          'admission_token': placement.admissionToken,
          'event_kind': event,
        },
      ),
      (json) => json,
    );
    _check();
  }
}

/// Scoped customer integration. Creation is lazy: no SDK method is called until
/// a visible placement has fresh server authority and explicit first-party choice.
final class CustomerAdvertisingCoordinator extends ChangeNotifier
    with WidgetsBindingObserver {
  CustomerAdvertisingCoordinator({
    required CustomerAdvertisingRemote remote,
    required ConsentController consent,
    required BootstrapController bootstrap,
    required bool Function() isScopeActive,
    required bool Function() dataSaver,
    CustomerAdsSdk Function()? sdkFactory,
    AdPrivacyHistory? privacyHistory,
    Listenable? appearance,
    DateTime Function()? now,
  }) : _remote = remote,
       _consent = consent,
       _bootstrap = bootstrap,
       _isScopeActive = isScopeActive,
       _dataSaver = dataSaver,
       _sdkFactory = sdkFactory ?? GoogleCustomerAdsSdk.new,
       _history =
           privacyHistory ??
           AdPrivacyHistory(EncryptedAdPrivacyHistoryStore.platform()),
       _ownsHistory = privacyHistory == null,
       _appearance = appearance,
       _now = now ?? DateTime.now {
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _consent.addListener(_consentChanged);
    _bootstrap.addListener(_choicesChanged);
    _appearance?.addListener(_choicesChanged);
    _history.addListener(_historyChanged);
    unawaited(_history.load());
  }
  final CustomerAdvertisingRemote _remote;
  final ConsentController _consent;
  final BootstrapController _bootstrap;
  final bool Function() _isScopeActive, _dataSaver;
  final CustomerAdsSdk Function() _sdkFactory;
  final AdPrivacyHistory _history;
  final bool _ownsHistory;
  final Listenable? _appearance;
  final DateTime Function() _now;
  final routeObserver = RouteObserver<ModalRoute<dynamic>>();
  final _controllers = <CustomerAdsController>{};
  final _conditions = ChangeNotifier();
  int _generation = 0;
  bool _ownChoiceRefresh = false;
  CustomerAdsController? _privacyController;
  Future<void>? _refreshingChoice;
  bool _disposed = false, _foreground = true, _privacyBusy = false;

  bool get allowed =>
      !_disposed &&
      _isScopeActive() &&
      _foreground &&
      !_dataSaver() &&
      !_privacyBusy &&
      _bootstrap.state.status == BootstrapStatus.ready &&
      !_bootstrap.state.isBlocking;
  bool get hasChoice =>
      allowed &&
      !_consent.updating(ConsentPurpose.advertising) &&
      _consent.evidence[ConsentPurpose.advertising]?.granted == true;
  bool hasAdvertisingConsent(String version) =>
      hasChoice && _consent.granted(ConsentPurpose.advertising, version);
  bool get hasAnalyticsConsent {
    if (!allowed ||
        _consent.updating(ConsentPurpose.analytics) ||
        _bootstrap.state.status != BootstrapStatus.ready) {
      return false;
    }
    final policies = _bootstrap.state.config.consentPolicies
        .where((p) => p.purpose == 'ANALYTICS')
        .toList();
    return policies.length == 1 &&
        _consent.granted(
          ConsentPurpose.analytics,
          policies.single.policyVersion,
        );
  }

  Widget buildPlacement(
    BuildContext context,
    CustomerAdvertisingPlacement placement,
  ) => CustomerAdvertisingSlot(
    key: ValueKey('customer-ad-${placement.wireValue}'),
    coordinator: this,
    placement: placement,
  );
  Widget buildPrivacyOptions(BuildContext context) => ListenableBuilder(
    listenable: this,
    builder: (context, _) {
      if (!_isScopeActive()) return const SizedBox.shrink();
      if (_history.failed) {
        return TextButton.icon(
          onPressed: () => _history.load(),
          icon: const Icon(Icons.refresh),
          label: const Text('Retry advertising privacy settings'),
        );
      }
      if (!privacyOptionsRequired) return const SizedBox.shrink();
      return TextButton.icon(
        onPressed: _privacyBusy ? null : showPrivacyOptions,
        icon: const Icon(Icons.privacy_tip_outlined),
        label: const Text('Advertising privacy choices'),
      );
    },
  );

  // A saved participation marker exposes only this explicit privacy action.
  // First-party choice, server policy and fresh UMP still independently gate ads.
  bool get privacyOptionsRequired => !_disposed && _history.participated;

  void _historyChanged() {
    if (_disposed) return;
    if (_history.failed) {
      revoke();
    } else {
      notifyListeners();
    }
  }

  bool get _privacyActionAllowed =>
      !_disposed && _isScopeActive() && _foreground;

  CustomerAdsController attach(bool Function() visible) {
    late final CustomerAdsController controller;
    controller = CustomerAdsController(
      sdk: _sdkFactory(),
      now: _now,
      privacyHistory: _history,
      isPrivacyActionAllowed: () => _privacyActionAllowed,
      hasAdvertisingConsent: (version) =>
          visible() && hasAdvertisingConsent(version),
      hasAnalyticsConsent: () => visible() && hasAnalyticsConsent,
      diagnostic: (placement, event) async {
        if (visible() &&
            hasAnalyticsConsent &&
            hasAdvertisingConsent(placement.advertisingConsentVersion ?? '')) {
          await _remote.diagnostic(placement, event);
        }
      },
    );
    _controllers.add(controller);
    controller.addListener(_controllerChanged);
    return controller;
  }

  void _controllerChanged() {
    if (!_disposed) notifyListeners();
  }

  void detach(CustomerAdsController controller) {
    _controllers.remove(controller);
    controller.removeListener(_controllerChanged);
    controller.revoke();
    controller.dispose();
  }

  Future<PublishedAdPlacement?> fetch(
    CustomerAdvertisingPlacement placement,
  ) async {
    if (!allowed) return null;
    final generation = _generation;
    // Own refresh notifications remove old banners but do not invalidate this
    // very attempt. External writes, policy, route and account changes still do.
    await (_refreshingChoice ??= _refreshChoice());
    if (generation != _generation || !hasChoice) return null;
    final response = await _remote.placement(placement);
    return generation == _generation && allowed ? response : null;
  }

  Future<void> _refreshChoice() async {
    _ownChoiceRefresh = true;
    try {
      await _consent.load();
    } finally {
      _ownChoiceRefresh = false;
      _refreshingChoice = null;
    }
  }

  void _consentChanged() {
    if (_disposed) return;
    if (_ownChoiceRefresh &&
        !_consent.updating(ConsentPurpose.advertising) &&
        !_consent.updating(ConsentPurpose.analytics)) {
      for (final c in _controllers.toList()) {
        c.revoke();
      }
      return;
    }
    revoke();
  }

  void _choicesChanged() {
    if (!_disposed) revoke();
  }

  void revoke() {
    if (_disposed) return;
    _generation++;
    _privacyController?.revoke();
    for (final c in _controllers.toList()) {
      c.revoke();
    }
    _conditions.notifyListeners();
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    revoke();
  }

  Future<void> showPrivacyOptions() async {
    if (_disposed || !_isScopeActive() || _privacyBusy) return;
    if (!_privacyActionAllowed || !_history.participated) return;
    final controller = _privacyController ??= CustomerAdsController(
      sdk: _sdkFactory(),
      hasAdvertisingConsent: (_) => false,
      hasAnalyticsConsent: () => false,
      privacyHistory: _history,
      isPrivacyActionAllowed: () => _privacyActionAllowed,
      now: _now,
    );
    _privacyBusy = true;
    revoke();
    try {
      await controller.showPrivacyOptions();
    } finally {
      _privacyBusy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _consent.removeListener(_consentChanged);
    _bootstrap.removeListener(_choicesChanged);
    _appearance?.removeListener(_choicesChanged);
    for (final c in _controllers.toList()) {
      c.removeListener(_controllerChanged);
      c.dispose();
    }
    _controllers.clear();
    _privacyController?.dispose();
    _privacyController = null;
    _history.removeListener(_historyChanged);
    if (_ownsHistory) _history.dispose();
    _conditions.dispose();
    super.dispose();
  }
}

/// Bounded exposure watcher: native requests also recheck these same predicates
/// after every await/callback. Hidden tabs, covered routes, clipped/offscreen
/// slots, backgrounding and data-saver mode cannot admit or refresh an ad.
final class CustomerAdvertisingSlot extends StatefulWidget {
  const CustomerAdvertisingSlot({
    required this.coordinator,
    required this.placement,
    super.key,
  });
  final CustomerAdvertisingCoordinator coordinator;
  final CustomerAdvertisingPlacement placement;
  @override
  State<CustomerAdvertisingSlot> createState() =>
      _CustomerAdvertisingSlotState();
}

class _CustomerAdvertisingSlotState extends State<CustomerAdvertisingSlot>
    with RouteAware {
  final _bounds = GlobalKey();
  late CustomerAdsController _controller;
  ModalRoute<dynamic>? _route;
  TabController? _tabs;
  Timer? _watcher;
  bool _routeVisible = true,
      _busy = false,
      _wasVisible = false,
      _disposed = false;
  bool _suspended = true,
      _scheduled = false,
      _layoutChanged = false,
      _deferredRevoke = false;
  int _epoch = 0, _width = 0;
  DateTime? _lastAttempt;
  @override
  void initState() {
    super.initState();
    _attach();
    _watcher = Timer.periodic(const Duration(seconds: 1), (_) => _evaluate());
  }

  void _attach() {
    _controller = widget.coordinator.attach(_visible);
    widget.coordinator._conditions.addListener(_conditionsChanged);
  }

  int? get _tabIndex => switch (widget.placement) {
    CustomerAdvertisingPlacement.classifieds => 2,
    CustomerAdvertisingPlacement.serviceDirectory => 0,
    _ => null,
  };
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = ModalRoute.of(context);
    if (next != _route) {
      widget.coordinator.routeObserver.unsubscribe(this);
      _route = next;
      if (next != null) widget.coordinator.routeObserver.subscribe(this, next);
    }
    final tabs = _tabIndex == null
        ? null
        : DefaultTabController.maybeOf(context);
    if (tabs != _tabs) {
      _tabs?.removeListener(_conditionsChanged);
      _tabs?.animation?.removeListener(_conditionsChanged);
      _tabs = tabs;
      _tabs?.addListener(_conditionsChanged);
      _tabs?.animation?.addListener(_conditionsChanged);
    }
    _schedule();
  }

  @override
  void didUpdateWidget(CustomerAdvertisingSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.coordinator != widget.coordinator ||
        oldWidget.placement != widget.placement) {
      oldWidget.coordinator._conditions.removeListener(_conditionsChanged);
      oldWidget.coordinator.routeObserver.unsubscribe(this);
      oldWidget.coordinator.detach(_controller);
      _epoch++;
      _busy = false;
      _lastAttempt = null;
      _attach();
      if (_route != null) {
        widget.coordinator.routeObserver.subscribe(this, _route!);
      }
      _schedule();
    }
  }

  bool _visible() {
    if (!mounted ||
        _disposed ||
        !widget.coordinator.hasChoice ||
        !_routeVisible ||
        _route?.isCurrent == false ||
        _width < 120 ||
        _width > 2048) {
      return false;
    }
    final index = _tabIndex, tabs = _tabs;
    if (index != null &&
        (tabs == null ||
            tabs.index != index ||
            tabs.indexIsChanging ||
            ((tabs.animation?.value ?? tabs.index.toDouble()) - index).abs() >
                .001)) {
      return false;
    }
    final box = _bounds.currentContext?.findRenderObject();
    if (box is! RenderBox ||
        !box.attached ||
        !box.hasSize ||
        box.size.isEmpty) {
      return false;
    }
    try {
      final bounds =
          box.localToGlobal(Offset.zero) &
          Size(box.size.width, math.max(box.size.height, 100));
      var clip = Offset.zero & MediaQuery.sizeOf(context);
      RenderObject child = box;
      RenderObject? parent = box.parent;
      while (parent != null) {
        if (parent is RenderOffstage && parent.offstage) return false;
        if (parent is RenderIndexedStack) {
          if (parent.index == null) return false;
          RenderBox? selected = parent.firstChild;
          for (var i = 0; i < parent.index! && selected != null; i++) {
            selected = parent.childAfter(selected);
          }
          if (selected != child) return false;
        }
        final localClip = parent.describeApproximatePaintClip(child);
        if (localClip != null) {
          clip = clip.intersect(
            MatrixUtils.transformRect(parent.getTransformTo(null), localClip),
          );
        }
        child = parent;
        parent = parent.parent;
      }
      final seen = bounds.intersect(clip);
      return !seen.isEmpty &&
          seen.width * seen.height >= bounds.width * bounds.height * .5;
    } catch (_) {
      return false;
    }
  }

  void _conditionsChanged() {
    if (_disposed) return;
    if (!_visible()) _suspend();
    _schedule();
  }

  void _schedule() {
    if (_scheduled || _disposed) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted || _disposed) return;
      if (_layoutChanged) {
        setState(() => _layoutChanged = false);
        _suspend(force: true);
      }
      if (_deferredRevoke) {
        _deferredRevoke = false;
        _controller.revoke();
      }
      unawaited(_evaluate());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _suspend({bool force = false}) {
    if (_suspended && !force) return;
    _suspended = true;
    _epoch++;
    _busy = false;
    _wasVisible = false;
    _lastAttempt = null;
    if (WidgetsBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      _deferredRevoke = true;
      _schedule();
    } else {
      _controller.revoke();
    }
  }

  Future<void> _evaluate() async {
    if (_disposed || !mounted) return;
    final visible = _visible();
    if (!visible) {
      if (_wasVisible) _suspend();
      return;
    }
    if (_busy) return;
    final now = widget.coordinator._now();
    if (_wasVisible &&
        _lastAttempt != null &&
        now.difference(_lastAttempt!) < const Duration(minutes: 1)) {
      return;
    }
    _wasVisible = true;
    _suspended = false;
    _busy = true;
    _lastAttempt = now;
    final epoch = ++_epoch, coordinator = widget.coordinator, width = _width;
    try {
      final response = await coordinator.fetch(widget.placement);
      if (!mounted ||
          _disposed ||
          epoch != _epoch ||
          !_visible() ||
          width != _width) {
        return;
      }
      await _controller.update(response, width: width);
    } catch (_) {
      if (mounted && !_disposed && epoch == _epoch) _controller.revoke();
    } finally {
      if (epoch == _epoch) _busy = false;
    }
  }

  @override
  void didPushNext() {
    _routeVisible = false;
    _suspend();
  }

  @override
  void didPopNext() {
    _routeVisible = true;
    _schedule();
  }

  @override
  void didPop() {
    _routeVisible = false;
    _suspend();
  }

  @override
  void didPush() {
    _routeVisible = true;
    _schedule();
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    _watcher?.cancel();
    _tabs?.removeListener(_conditionsChanged);
    _tabs?.animation?.removeListener(_conditionsChanged);
    widget.coordinator._conditions.removeListener(_conditionsChanged);
    widget.coordinator.routeObserver.unsubscribe(this);
    widget.coordinator.detach(_controller);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth.isFinite
          ? constraints.maxWidth.floor()
          : 0;
      if (_width != width) {
        _width = width;
        _layoutChanged = true;
        _schedule();
      }
      // One logical pixel lets an unadmitted slot measure actual clipping without
      // reserving a blank advertisement card. No network is admitted by build().
      return SizedBox(
        key: _bounds,
        width: double.infinity,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 1),
          child: _layoutChanged
              ? const SizedBox.shrink()
              : CustomerHomeAdvertisement(
                  controller: _controller,
                  onPrivacyOptions: widget.coordinator.showPrivacyOptions,
                ),
        ),
      );
    },
  );
}
