import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_customer/advertising/admission.dart';
import 'package:planext4u_customer/advertising/runtime.dart';
import 'package:planext4u_customer/advertising/privacy_history.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'admission_test.dart' show FakeSdk, placement;

final class Choices implements ConsentRemote {
  bool granted = true, fail = false;
  Completer<List<ConsentEvidence>>? waiting;
  int reads = 0, revision = 1;
  String adVersion = 'advertising-v1';
  ConsentEvidence evidence(ConsentPurpose purpose, bool yes) => ConsentEvidence(
    evidenceId: 'synthetic-choice',
    purpose: purpose,
    granted: yes,
    policyVersion: purpose == ConsentPurpose.advertising
        ? adVersion
        : 'analytics-v1',
    recordedAt: DateTime.utc(2026, 11, 5),
    version: revision,
  );
  @override
  Future<List<ConsentEvidence>> list() async {
    reads++;
    if (fail) throw StateError('Consent source unavailable');
    return waiting?.future ??
        [
          evidence(ConsentPurpose.advertising, granted),
          evidence(ConsentPurpose.analytics, true),
        ];
  }

  @override
  Future<ConsentEvidence> record({
    required ConsentPurpose purpose,
    required bool granted,
    required String policyVersion,
  }) async {
    this.granted = granted;
    if (purpose == ConsentPurpose.advertising) adVersion = policyVersion;
    revision++;
    return evidence(purpose, granted);
  }
}

final class BootstrapSource implements BootstrapRemote {
  @override
  Future<BootstrapConfig> fetch({
    required MobilePlatform platform,
    required String appVersion,
    required String locale,
  }) async => BootstrapConfig(
    revision: 1,
    publishedAt: DateTime.utc(2026, 11, 5),
    updateGate: UpdateGate.none,
    latestVersion: '1.0.0',
    maintenance: false,
    locale: 'en',
    supportedLocales: const ['en'],
    consentPolicies: const [
      ConsentPolicy(
        purpose: 'ANALYTICS',
        policyVersion: 'analytics-v1',
        required: false,
      ),
      ConsentPolicy(
        purpose: 'ADVERTISING',
        policyVersion: 'advertising-v1',
        required: false,
      ),
    ],
    flags: const {},
    homeSections: const [],
  );
}

final class Remote implements CustomerAdvertisingRemote {
  int calls = 0;
  bool fail = false, off = false;
  Completer<PublishedAdPlacement>? waiting;
  PublishedAdPlacement? output;
  @override
  Future<PublishedAdPlacement> placement(CustomerAdvertisingPlacement p) async {
    calls++;
    if (fail) throw StateError('Placement source unavailable');
    return waiting?.future ??
        output ??
        (off
            ? PublishedAdPlacement(
                enabled: false,
                platform: 'Android',
                applicationScope: 'CUSTOMER',
                name: p.wireValue,
              )
            : runtimePlacement(p));
  }

  @override
  Future<void> diagnostic(PublishedAdPlacement p, String e) async {}
}

PublishedAdPlacement runtimePlacement(CustomerAdvertisingPlacement p) =>
    placement(name: p.wireValue);

final class TrackingSdk extends FakeSdk {
  final widths = <int>[];
  int cancellations = 0;
  Completer<void>? privacyWait;
  @override
  Future<void> showPrivacyOptions({bool Function()? isAllowed}) async {
    await super.showPrivacyOptions(isAllowed: isAllowed);
    await privacyWait?.future;
  }

  @override
  void cancelPendingBanner() {
    cancellations++;
  }

  @override
  Future<CustomerBanner> loadBanner({
    required String adUnitId,
    required int width,
    required bool Function() isAllowed,
    required void Function(String) onEvent,
  }) {
    widths.add(width);
    return super.loadBanner(
      adUnitId: adUnitId,
      width: width,
      isAllowed: isAllowed,
      onEvent: onEvent,
    );
  }
}

final class Fixture {
  Fixture({AdPrivacyHistory? privacyHistory})
    : privacyHistory = privacyHistory ?? AdPrivacyHistory.memory();
  final AdPrivacyHistory privacyHistory;
  final choices = Choices(),
      remote = Remote(),
      sdk = TrackingSdk(),
      appearance = ChangeNotifier();
  late final consent = ConsentController(choices);
  late final bootstrap = BootstrapController(
    remote: BootstrapSource(),
    cache: MemoryBootstrapCache(),
    platform: MobilePlatform.android,
    appVersion: '1.0.0',
    locale: 'en',
  );
  bool active = true, saver = false;
  DateTime now = DateTime.utc(2026, 11, 5);
  late final coordinator = CustomerAdvertisingCoordinator(
    remote: remote,
    consent: consent,
    bootstrap: bootstrap,
    isScopeActive: () => active,
    dataSaver: () => saver,
    sdkFactory: () => sdk,
    privacyHistory: privacyHistory,
    appearance: appearance,
    now: () => now,
  );
  Future<void> initialize() async {
    await consent.load();
    await bootstrap.load();
  }

  Widget app({
    CustomerAdvertisingPlacement slot = CustomerAdvertisingPlacement.home,
    Widget Function(Widget)? wrap,
  }) => MaterialApp(
    navigatorObservers: [coordinator.routeObserver],
    home: Scaffold(
      body: Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: 320,
          child:
              wrap?.call(
                CustomerAdvertisingSlot(
                  coordinator: coordinator,
                  placement: slot,
                ),
              ) ??
              CustomerAdvertisingSlot(
                coordinator: coordinator,
                placement: slot,
              ),
        ),
      ),
    ),
  );
  void dispose() {
    coordinator.dispose();
    privacyHistory.dispose();
    consent.dispose();
    bootstrap.dispose();
    appearance.dispose();
  }
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump();
  }
}

Future<void> close(WidgetTester tester, Fixture f) async {
  await tester.pumpWidget(const SizedBox());
  f.dispose();
  await tester.pump();
}

void main() {
  testWidgets(
    'fresh choice refresh reaches one SDK load without notify recursion',
    (tester) async {
      final f = Fixture();
      await f.initialize();
      await tester.pumpWidget(f.app());
      await settle(tester);
      expect(f.remote.calls, 1);
      expect(f.choices.reads, 2);
      expect(f.sdk.widths, [320]);
      expect(find.text('Advertisement'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester, f);
    },
  );
  testWidgets(
    'declined choice, server off, placement outage and consent outage never call SDK',
    (tester) async {
      for (final state in [
        'declined',
        'off',
        'placement-outage',
        'consent-outage',
      ]) {
        final f = Fixture();
        if (state == 'declined') f.choices.granted = false;
        await f.initialize();
        f.remote.off = state == 'off';
        f.remote.fail = state == 'placement-outage';
        f.choices.fail = state == 'consent-outage';
        await tester.pumpWidget(f.app());
        await settle(tester);
        expect(f.sdk.calls, isEmpty, reason: state);
        expect(find.text('Advertisement'), findsNothing);
        await close(tester, f);
      }
    },
  );
  testWidgets('suspension invalidates old fetch without wedging resumed slot', (
    tester,
  ) async {
    final f = Fixture();
    await f.initialize();
    final old = Completer<PublishedAdPlacement>();
    f.remote.waiting = old;
    await tester.pumpWidget(f.app());
    await settle(tester);
    expect(f.remote.calls, 1);
    f.saver = true;
    f.appearance.notifyListeners();
    await settle(tester);
    f.remote.waiting = null;
    f.saver = false;
    f.appearance.notifyListeners();
    await settle(tester);
    expect(f.remote.calls, 2);
    expect(f.sdk.widths, [320]);
    old.complete(runtimePlacement(CustomerAdvertisingPlacement.home));
    await settle(tester);
    expect(f.sdk.widths, [320]);
    expect(tester.takeException(), isNull);
    await close(tester, f);
  });
  testWidgets(
    'covered routes, background and data saver dispose and fetch new admissions',
    (tester) async {
      final f = Fixture();
      await f.initialize();
      await tester.pumpWidget(f.app());
      await settle(tester);
      final context = tester.element(find.byType(CustomerAdvertisingSlot));
      unawaited(
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Covered route')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(f.sdk.banners.first.disposals, 1);
      Navigator.of(context).pop();
      await tester.pumpAndSettle();
      expect(f.remote.calls, 2);
      f.coordinator.didChangeAppLifecycleState(AppLifecycleState.paused);
      expect(f.sdk.banners.last.disposals, 1);
      f.coordinator.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settle(tester);
      expect(f.remote.calls, 3);
      f.saver = true;
      f.appearance.notifyListeners();
      expect(f.sdk.banners.last.disposals, 1);
      f.saver = false;
      f.appearance.notifyListeners();
      await settle(tester);
      expect(f.remote.calls, 4);
      await close(tester, f);
    },
  );
  testWidgets('tab and clipping visibility fail closed before SDK entry', (
    tester,
  ) async {
    final f = Fixture();
    await f.initialize();
    late TabController tabs;
    await tester.pumpWidget(
      f.app(
        slot: CustomerAdvertisingPlacement.classifieds,
        wrap: (child) => DefaultTabController(
          length: 3,
          initialIndex: 0,
          child: Builder(
            builder: (context) {
              tabs = DefaultTabController.of(context);
              return child;
            },
          ),
        ),
      ),
    );
    await settle(tester);
    expect(f.sdk.calls, isEmpty);
    tabs.index = 2;
    await settle(tester);
    expect(f.sdk.widths, [320]);
    tabs.index = 0;
    await settle(tester);
    expect(f.sdk.banners.single.disposals, 1);
    await close(tester, f);
    final clipped = Fixture();
    await clipped.initialize();
    await tester.pumpWidget(
      clipped.app(
        wrap: (child) => ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: .01,
            child: child,
          ),
        ),
      ),
    );
    await settle(tester);
    expect(clipped.sdk.calls, isEmpty);
    await close(tester, clipped);
  });
  testWidgets('visible refresh is bounded and always fetches a new placement', (
    tester,
  ) async {
    final f = Fixture();
    await f.initialize();
    await tester.pumpWidget(f.app());
    await settle(tester);
    f.now = f.now.add(const Duration(seconds: 59));
    await tester.pump(const Duration(seconds: 59));
    await settle(tester);
    expect(f.remote.calls, 1);
    f.now = f.now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(f.remote.calls, 2);
    expect(f.sdk.widths, [320, 320]);
    expect(f.sdk.banners.first.disposals, 1);
    await close(tester, f);
  });
  testWidgets('published consent version needs a new exact explicit choice', (
    tester,
  ) async {
    final f = Fixture();
    await f.initialize();
    f.remote.output = PublishedAdPlacement(
      enabled: true,
      platform: 'Android',
      applicationScope: 'CUSTOMER',
      name: 'HOME_BANNER',
      policyId: '11111111-1111-4111-8111-111111111111',
      revision: 2,
      appId: 'ca-app-pub-3940256099942544~3347511713',
      adUnitId: 'ca-app-pub-3940256099942544/9214589741',
      format: 'BANNER',
      advertisingConsentVersion: 'advertising-v2',
      validUntil: DateTime.utc(2030),
    );
    await tester.pumpWidget(f.app());
    await settle(tester);
    expect(f.remote.calls, 1);
    expect(f.sdk.calls, isEmpty);
    await f.consent.setConsent(
      purpose: ConsentPurpose.advertising,
      granted: true,
      policyVersion: 'advertising-v2',
    );
    await settle(tester);
    expect(f.sdk.widths, [320]);
    await close(tester, f);
  });
  testWidgets(
    'width changes hide old banner and use exact fresh width after frame',
    (tester) async {
      final f = Fixture();
      await f.initialize();
      double width = 320;
      late StateSetter rebuild;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (_, set) {
                rebuild = set;
                return Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: width,
                    child: CustomerAdvertisingSlot(
                      coordinator: f.coordinator,
                      placement: CustomerAdvertisingPlacement.home,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await settle(tester);
      expect(f.sdk.widths, [320]);
      rebuild(() => width = 400);
      await settle(tester);
      expect(f.sdk.widths, [320, 400]);
      expect(f.sdk.banners.first.disposals, 1);
      expect(tester.takeException(), isNull);
      await close(tester, f);
    },
  );
  testWidgets(
    'withdrawal and detached slot retain explicit provider privacy options only',
    (tester) async {
      final f = Fixture();
      f.sdk.privacyRequired = true;
      await f.initialize();
      await tester.pumpWidget(f.app());
      await settle(tester);
      await f.consent.setConsent(
        purpose: ConsentPurpose.advertising,
        granted: false,
        policyVersion: 'advertising-v1',
      );
      await settle(tester);
      expect(f.sdk.banners.single.disposals, 1);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(builder: f.coordinator.buildPrivacyOptions),
          ),
        ),
      );
      await settle(tester);
      expect(find.text('Advertising privacy choices'), findsOneWidget);
      await tester.tap(find.text('Advertising privacy choices'));
      await settle(tester);
      expect(f.sdk.calls.last, 'privacyForm');
      expect(f.sdk.widths, [320]);
      await close(tester, f);
    },
  );
  testWidgets('scope invalidation and dispose ignore late placement callback', (
    tester,
  ) async {
    final f = Fixture();
    await f.initialize();
    final pending = Completer<PublishedAdPlacement>();
    f.remote.waiting = pending;
    await tester.pumpWidget(f.app());
    await settle(tester);
    f.active = false;
    f.coordinator.revoke();
    await close(tester, f);
    pending.complete(runtimePlacement(CustomerAdvertisingPlacement.home));
    await settle(tester);
    expect(f.sdk.calls, isEmpty);
    expect(tester.takeException(), isNull);
  });
  testWidgets('inline provider privacy form suspends every visible slot', (
    tester,
  ) async {
    final f = Fixture();
    f.sdk.privacyRequired = true;
    f.sdk.privacyWait = Completer<void>();
    await f.initialize();
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [f.coordinator.routeObserver],
        home: Scaffold(
          body: Column(
            children: [
              SizedBox(
                width: 320,
                child: CustomerAdvertisingSlot(
                  coordinator: f.coordinator,
                  placement: CustomerAdvertisingPlacement.home,
                ),
              ),
              SizedBox(
                width: 320,
                child: CustomerAdvertisingSlot(
                  coordinator: f.coordinator,
                  placement: CustomerAdvertisingPlacement.catalog,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await settle(tester);
    expect(f.remote.calls, 2);
    expect(f.sdk.banners, hasLength(2));
    await tester.tap(find.text('Advertising privacy choices').first);
    await settle(tester);
    expect(f.sdk.banners.every((b) => b.disposals == 1), isTrue);
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);
    expect(f.remote.calls, 2);
    expect(f.sdk.calls.where((c) => c == 'privacyForm'), hasLength(1));
    f.sdk.privacyWait!.complete();
    await settle(tester);
    await close(tester, f);
  });
  testWidgets('slot detaches safely after coordinator is disposed first', (
    tester,
  ) async {
    final f = Fixture();
    await f.initialize();
    await tester.pumpWidget(f.app());
    await settle(tester);
    f.coordinator.dispose();
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(f.sdk.banners.single.disposals, 1);
    f.consent.dispose();
    f.bootstrap.dispose();
    f.appearance.dispose();
  });
  testWidgets('keyed Navigator replacement can retain the scoped coordinator', (
    tester,
  ) async {
    final f = Fixture();
    await f.initialize();
    await tester.pumpWidget(
      KeyedSubtree(key: const ValueKey('old-notification'), child: f.app()),
    );
    await settle(tester);
    expect(f.sdk.widths, [320]);
    await tester.pumpWidget(
      KeyedSubtree(key: const ValueKey('new-notification'), child: f.app()),
    );
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(f.sdk.widths, [320, 320]);
    await close(tester, f);
  });
  test(
    'remote binds exact platform and scope and retries original diagnostic token',
    () async {
      final transport = Scripted();
      var active = true;
      final client = ApiClient(
        baseUrl: Uri.parse('https://api.staging.planext4u.net'),
        transport: transport,
        authSession: const Auth(),
        delay: (_, token) async {
          token.throwIfCancelled();
        },
      );
      final api = CustomerAdvertisingApi(
        client: client,
        platform: 'Android',
        isScopeActive: () => active,
      );
      transport.responses.add(
        jsonResponse(200, {
          'enabled': false,
          'platform': 'iOS',
          'application_scope': 'CUSTOMER',
          'placement': 'HOME_BANNER',
          'diagnostics_allowed': false,
          'personalized': false,
        }),
      );
      await expectLater(
        api.placement(CustomerAdvertisingPlacement.home),
        throwsFormatException,
      );
      expect(transport.requests.single.url.queryParameters, {
        'platform': 'Android',
      });
      expect(
        transport.requests.single.url.path,
        '/v1/advertising/placements/HOME_BANNER',
      );
      transport.responses.addAll([
        jsonResponse(503, {
          'error': {
            'code': 'TEMPORARY',
            'message': 'Try again.',
            'correlation_id': 'synthetic',
            'retryable': true,
            'field_errors': [],
            'details': {},
          },
        }),
        jsonResponse(200, {'recorded': true}),
      ]);
      await api.diagnostic(
        placement(diagnostics: true, expiry: DateTime.utc(2030)),
        'LOADED',
      );
      final requests = transport.requests.skip(1).toList();
      expect(requests, hasLength(2));
      expect(utf8.decode(requests[0].body!), utf8.decode(requests[1].body!));
      expect(jsonDecode(utf8.decode(requests[0].body!)), {
        'admission_token': 'opaque-private-admission',
        'event_kind': 'LOADED',
      });
      active = false;
      await expectLater(
        api.placement(CustomerAdvertisingPlacement.home),
        throwsA(isA<ApiAuthenticationFailure>()),
      );
      expect(transport.requests, hasLength(3));
    },
  );
}

final class Auth implements ApiAuthSession {
  const Auth();
  @override
  Future<String?> accessToken() async => 'synthetic-session-token';
  @override
  Future<bool> refresh() async => false;
}

final class Scripted implements ApiTransport {
  final requests = <TransportRequest>[], responses = <TransportResponse>[];
  @override
  Future<TransportResponse> send(
    TransportRequest r, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests.add(r);
    return responses.removeAt(0);
  }
}

TransportResponse jsonResponse(int status, Object json) => TransportResponse(
  statusCode: status,
  headers: const {},
  body: Uint8List.fromList(utf8.encode(jsonEncode(json))),
);
