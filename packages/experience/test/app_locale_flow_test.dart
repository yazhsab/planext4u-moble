import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_core/planext4u_core.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_identity/planext4u_identity.dart';
import 'bootstrap_test.dart' show bootstrapJson;

void main() {
  test(
    'explicit choice wins; system uses supported device list then English',
    () {
      for (final code in planext4uSupportedLocaleCodes) {
        expect(
          resolveAppLocale(
            preferredLanguageCode: code,
            deviceLocales: const [Locale('fr'), Locale('bn')],
          ).languageCode,
          code,
        );
      }
      expect(
        resolveAppLocale(
          deviceLocales: const [Locale('fr'), Locale('ta', 'IN')],
        ).languageCode,
        'ta',
      );
      expect(
        resolveAppLocale(deviceLocales: const [Locale('fr')]).languageCode,
        'en',
      );
      expect(appLocaleLabels.keys.toList(), planext4uSupportedLocaleCodes);
    },
  );
  testWidgets(
    'shared MaterialApp resolution follows device change and preserves explicit choice',
    (tester) async {
      Widget app(String? code) => MaterialApp(
        locale: code == null ? null : Locale(code),
        localeListResolutionCallback: appLocaleListResolution,
        supportedLocales: Planext4uLocalizations.supportedLocales,
        localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
        home: Builder(
          builder: (c) => Text(Planext4uLocalizations.of(c).homeTitle),
        ),
      );
      tester.platformDispatcher.localesTestValue = const [Locale('bn')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await tester.pumpWidget(app(null));
      await tester.pumpAndSettle();
      expect(
        find.text(Planext4uLocalizations(const Locale('bn')).homeTitle),
        findsOneWidget,
      );
      await tester.pumpWidget(app('ta'));
      await tester.pumpAndSettle();
      tester.platformDispatcher.localesTestValue = const [Locale('hi')];
      await tester.pumpAndSettle();
      expect(find.text('முகப்பு'), findsOneWidget);
    },
  );
  test(
    'new language fences late remote and uses distinct requested-language cache',
    () async {
      final remote = _BootstrapRemote();
      final caches = <String, MemoryBootstrapCache>{};
      final c = BootstrapController(
        remote: remote,
        cache: MemoryBootstrapCache(),
        cacheForLocale: (l) => caches.putIfAbsent(l, MemoryBootstrapCache.new),
        platform: MobilePlatform.android,
        appVersion: '1',
        locale: 'en',
      );
      final first = c.load();
      final second = c.setLocale('ta');
      expect(remote.locales, ['en', 'ta']);
      remote.responses[1].complete(_config('ta', 9));
      await second;
      remote.responses[0].complete(_config('en', 8));
      await first;
      expect(c.requestedLocale, 'ta');
      expect(c.state.config.revision, 9);
      expect(caches['en']?.value, isNull);
      expect(caches['ta']?.value?.locale, 'ta');
      await c.setLocale('ta');
      expect(remote.locales, hasLength(2));
      c.dispose();
    },
  );
  test(
    'language outage keeps last known mandatory gates with honest fallback',
    () async {
      final remote = _BootstrapRemote();
      final c = BootstrapController(
        remote: remote,
        cache: MemoryBootstrapCache(),
        cacheForLocale: (_) => MemoryBootstrapCache(),
        platform: MobilePlatform.ios,
        appVersion: '1',
        locale: 'en',
      );
      final first = c.load();
      remote.responses[0].complete(_config('en', 8, maintenance: true));
      await first;
      final second = c.setLocale('ta');
      remote.responses[1].completeError(StateError('offline'));
      await second;
      expect(c.state.status, BootstrapStatus.offline);
      expect(c.state.config.maintenance, isTrue);
      expect(c.state.config.consentPolicies.single.required, isTrue);
      expect(c.languageFallback, isTrue);
      c.dispose();
    },
  );
  test(
    'older target-language cache cannot downgrade known mandatory gates',
    () async {
      final remote = _BootstrapRemote(), old = MemoryBootstrapCache();
      await old.write(_config('ta', 2));
      final c = BootstrapController(
        remote: remote,
        cache: MemoryBootstrapCache(),
        cacheForLocale: (locale) =>
            locale == 'ta' ? old : MemoryBootstrapCache(),
        platform: MobilePlatform.ios,
        appVersion: '1',
        locale: 'en',
      );
      final initial = c.load();
      remote.responses[0].complete(_config('en', 10, maintenance: true));
      await initial;
      final changed = c.setLocale('ta');
      remote.responses[1].completeError(StateError('offline'));
      await changed;
      expect(c.state.config.revision, 10);
      expect(c.state.config.maintenance, isTrue);
      expect(c.languageFallback, isTrue);
      c.dispose();
    },
  );
  test(
    'fresh required gates remain authoritative when cache persistence fails',
    () async {
      final remote = _BootstrapRemote();
      final c = BootstrapController(
        remote: remote,
        cache: _FailingCache(),
        platform: MobilePlatform.ios,
        appVersion: '1',
        locale: 'en',
      );
      final work = c.load();
      remote.responses.single.complete(_config('en', 10, maintenance: true));
      await work;
      expect(c.state.status, BootstrapStatus.ready);
      expect(c.state.config.revision, 10);
      expect(c.state.config.maintenance, isTrue);
      c.dispose();
    },
  );
  test(
    'server content fallback is visible and authored content is not translated',
    () async {
      final remote = _BootstrapRemote();
      final c = BootstrapController(
        remote: remote,
        cache: MemoryBootstrapCache(),
        platform: MobilePlatform.ios,
        appVersion: '1',
        locale: 'gu',
      );
      final work = c.load();
      remote.responses.single.complete(_config('en', 9));
      await work;
      expect(c.requestedLocale, 'gu');
      expect(c.languageFallback, isTrue);
      expect(
        c.state.config.homeSections.single.displayTitle,
        'Local festival offers',
      );
      c.dispose();
    },
  );
  testWidgets(
    'use account language applies saved value only and performs no profile mutation',
    (tester) async {
      final remote = _ProfileRemote();
      final applied = <String>[];
      final c = IdentityProfileController(
        expectedRole: AppRole.customer,
        remote: remote,
        applyAppLocale: (l) async {
          applied.add(l);
          return true;
        },
      );
      await c.load();
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
          supportedLocales: Planext4uLocalizations.supportedLocales,
          home: IdentityProfileScreen(controller: c),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(appLocaleLabels['hi']!).last);
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('use-account-language-in-app'));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(applied, ['ta']);
      expect(remote.updates, 0);
      expect(c.state.current?.profile.locale, 'ta');
      expect(c.appLanguageStatus, AccountLanguageApplyStatus.applied);
      c.dispose();
    },
  );
  test(
    'dispose during explicit apply suppresses late publication and later I/O',
    () async {
      final remote = _ProfileRemote();
      final pending = Completer<bool>();
      final entered = Completer<void>();
      var active = true;
      final c = IdentityProfileController(
        expectedRole: AppRole.customer,
        remote: remote,
        isScopeActive: () => active,
        applyAppLocale: (_) {
          entered.complete();
          return pending.future;
        },
      );
      await c.load();
      final work = c.useAccountLanguageInApp();
      await entered.future;
      active = false;
      c.dispose();
      pending.complete(true);
      await work;
      await c.load();
      await c.useAccountLanguageInApp();
      expect(remote.loads, 2);
    },
  );
  test(
    'saving account preference never implicitly applies it to this app',
    () async {
      final remote = _ProfileRemote();
      final applied = <String>[];
      final c = IdentityProfileController(
        expectedRole: AppRole.customer,
        remote: remote,
        applyAppLocale: (l) async {
          applied.add(l);
          return true;
        },
      );
      await c.load();
      await c.save(
        displayName: 'Synthetic',
        locale: 'hi',
        timeZone: 'Asia/Kolkata',
      );
      expect(remote.updates, 1);
      expect(c.state.current?.profile.locale, 'hi');
      expect(applied, isEmpty);
      c.dispose();
    },
  );
  test(
    'unknown profile update ACK is refreshed before explicit app-language adoption',
    () async {
      final remote = _ProfileRemote()..lostAck = true;
      final applied = <String>[];
      final c = IdentityProfileController(
        expectedRole: AppRole.customer,
        remote: remote,
        applyAppLocale: (code) async {
          applied.add(code);
          return true;
        },
      );
      await c.load();
      await c.save(
        displayName: 'Synthetic',
        locale: 'hi',
        timeZone: 'Asia/Kolkata',
      );
      expect(c.state.status, IdentityProfileStatus.offline);
      expect(c.state.current?.profile.locale, 'ta');
      expect(applied, isEmpty);
      await c.useAccountLanguageInApp();
      expect(applied, ['hi']);
      expect(remote.updates, 1);
      expect(c.state.current?.profile.version, 2);
      c.dispose();
    },
  );
  test(
    'same revision server-clock maintenance survives older locale cache; fresh server can end it',
    () async {
      final remote = _ServerClockBootstrap();
      final caches = <String, MemoryBootstrapCache>{};
      final c = BootstrapController(
        remote: remote,
        cache: MemoryBootstrapCache(),
        cacheForLocale: (l) => caches.putIfAbsent(l, MemoryBootstrapCache.new),
        platform: MobilePlatform.ios,
        appVersion: '1',
        locale: 'ta',
      );
      await c.load();
      expect(c.state.config.maintenance, isFalse);
      remote.now = remote.start;
      await c.setLocale('en');
      expect(c.state.config.maintenance, isTrue);
      remote.offline = true;
      await c.setLocale('ta');
      expect(c.state.config.revision, 10);
      expect(c.state.config.maintenance, isTrue);
      expect(c.state.status, BootstrapStatus.offline);
      remote.offline = false;
      remote.now = remote.end;
      await c.load();
      expect(c.state.config.revision, 10);
      expect(c.state.config.maintenance, isFalse);
      expect(c.state.status, BootstrapStatus.ready);
      c.dispose();
    },
  );
  test(
    'either equal revision candidate retains maintenance and required update on outage',
    () async {
      for (final cachedBlocks in [true, false]) {
        final remote = _BootstrapRemote(), cache = MemoryBootstrapCache();
        BootstrapConfig candidate(String locale, bool blocks) =>
            BootstrapConfig.fromJson({
              ..._config(locale, 10, maintenance: blocks).toJson(),
              'update_gate': blocks ? 'REQUIRED' : 'NONE',
            });
        await cache.write(candidate('ta', cachedBlocks));
        final c = BootstrapController(
          remote: remote,
          cache: MemoryBootstrapCache(),
          cacheForLocale: (l) => l == 'ta' ? cache : MemoryBootstrapCache(),
          platform: MobilePlatform.ios,
          appVersion: '1',
          locale: 'en',
        );
        final first = c.load();
        remote.responses[0].complete(candidate('en', !cachedBlocks));
        await first;
        final second = c.setLocale('ta');
        remote.responses[1].completeError(StateError('offline'));
        await second;
        expect(c.state.config.maintenance, isTrue);
        expect(c.state.config.updateGate, UpdateGate.required);
        c.dispose();
      }
    },
  );
  testWidgets(
    'locale-only refresh and outage retain known maintenance and required-update barriers',
    (tester) async {
      for (final maintenance in [true, false]) {
        final remote = _BootstrapRemote();
        final c = BootstrapController(
          remote: remote,
          cache: MemoryBootstrapCache(),
          platform: MobilePlatform.ios,
          appVersion: '1',
          locale: 'en',
        );
        await tester.pumpWidget(
          MaterialApp(
            home: AnimatedBuilder(
              animation: c,
              builder: (_, _) => BootstrapGateView(
                state: c.state,
                onRetry: c.load,
                child: const Text('PRIVATE CONTENT'),
              ),
            ),
          ),
        );
        expect(find.text('PRIVATE CONTENT'), findsNothing);
        final initial = c.load();
        remote.responses[0].complete(
          BootstrapConfig.fromJson({
            ..._config('en', 10, maintenance: maintenance).toJson(),
            'update_gate': maintenance ? 'NONE' : 'REQUIRED',
          }),
        );
        await initial;
        await tester.pumpAndSettle();
        expect(find.text('PRIVATE CONTENT'), findsNothing);
        final changed = c.setLocale('ta');
        await tester.pump();
        expect(c.state.status, BootstrapStatus.ready);
        expect(find.text('PRIVATE CONTENT'), findsNothing);
        remote.responses[1].completeError(StateError('offline'));
        await changed;
        await tester.pumpAndSettle();
        expect(c.state.status, BootstrapStatus.offline);
        expect(find.text('PRIVATE CONTENT'), findsNothing);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
      }
    },
  );
  test(
    'fresh locale maintenance applies before slow cache persistence',
    () async {
      final remote = _BootstrapRemote();
      final cache = _DelayedWriteCache();
      final c = BootstrapController(
        remote: remote,
        cache: MemoryBootstrapCache(),
        cacheForLocale: (_) => cache,
        platform: MobilePlatform.ios,
        appVersion: '1',
        locale: 'en',
      );
      final initial = c.load();
      remote.responses[0].complete(_config('en', 10));
      await initial;
      cache.block = true;
      final changed = c.setLocale('ta');
      remote.responses[1].complete(_config('ta', 10, maintenance: true));
      await cache.started.future;
      expect(c.state.config.maintenance, isTrue);
      expect(c.state.status, BootstrapStatus.ready);
      cache.release.complete();
      await changed;
      c.dispose();
    },
  );
}

// Matches configcms.Bootstrap's inclusive start/exclusive end without a new revision.
class _ServerClockBootstrap implements BootstrapRemote {
  DateTime now = DateTime.utc(2026, 11, 5, 9);
  final start = DateTime.utc(2026, 11, 5, 10),
      end = DateTime.utc(2026, 11, 5, 11);
  bool offline = false;
  @override
  Future<BootstrapConfig> fetch({
    required MobilePlatform platform,
    required String appVersion,
    required String locale,
  }) async {
    if (offline) throw StateError('offline');
    return BootstrapConfig.fromJson({
      ...bootstrapJson(),
      'locale': locale,
      'revision': 10,
      'maintenance': !now.isBefore(start) && now.isBefore(end),
      'maintenance_until': end.toIso8601String(),
    });
  }
}

BootstrapConfig _config(
  String locale,
  int revision, {
  bool maintenance = false,
}) => BootstrapConfig.fromJson({
  ...bootstrapJson(),
  'locale': locale,
  'revision': revision,
  'maintenance': maintenance,
});

class _BootstrapRemote implements BootstrapRemote {
  final locales = <String>[];
  final responses = <Completer<BootstrapConfig>>[];
  @override
  Future<BootstrapConfig> fetch({
    required MobilePlatform platform,
    required String appVersion,
    required String locale,
  }) {
    locales.add(locale);
    final c = Completer<BootstrapConfig>();
    responses.add(c);
    return c.future;
  }
}

class _ProfileRemote implements IdentityProfileRemote {
  int loads = 0, updates = 0;
  bool lostAck = false;
  IdentityProfile profile = IdentityProfile(
    displayName: 'Synthetic',
    locale: 'ta',
    timeZone: 'Asia/Kolkata',
    version: 1,
    updatedAt: DateTime.utc(2026),
  );
  @override
  Future<CurrentIdentityProfile> current() async {
    loads++;
    return CurrentIdentityProfile(
      identityId: 'synthetic',
      tenantId: 'synthetic',
      country: 'IN',
      roles: {AppRole.customer},
      profile: profile,
    );
  }

  @override
  Future<IdentityProfile> update({
    required IdentityProfile current,
    required String displayName,
    required String locale,
    required String timeZone,
  }) async {
    updates++;
    profile = IdentityProfile(
      displayName: displayName,
      locale: locale,
      timeZone: timeZone,
      version: current.version + 1,
      updatedAt: DateTime.utc(2026, 2),
    );
    if (lostAck) {
      throw const ApiTimeoutFailure(correlationId: 'synthetic-lost-ack');
    }
    return profile;
  }
}

class _FailingCache implements BootstrapCache {
  @override
  Future<BootstrapConfig?> read() async => _config('en', 1);
  @override
  Future<void> write(BootstrapConfig value) async =>
      throw StateError('storage unavailable');
}

class _DelayedWriteCache implements BootstrapCache {
  bool block = false;
  final started = Completer<void>(), release = Completer<void>();
  @override
  Future<BootstrapConfig?> read() async => null;
  @override
  Future<void> write(BootstrapConfig value) async {
    if (block) {
      started.complete();
      await release.future;
    }
  }
}
