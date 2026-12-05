import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const _homeId = '11111111-1111-4111-8111-111111111111';
Map<String, Object?> _home({bool own = false}) => {
  'id': _homeId,
  'revision': 1,
  'title': 'Sunny garden home',
  'property_type': 'HOUSE',
  'purpose': 'SALE',
  'locality': 'Adyar',
  'area_sq_ft': 1600,
  'bedrooms': 3,
  'price': {'amount_minor': 20000000, 'currency': 'INR'},
  'amenities': ['Garden'],
  'kyc_verified': true,
  'plan': 'STANDARD',
  'estimate': {
    'version': 'indicative-v1',
    'amount': {'amount_minor': 21000000, 'currency': 'INR'},
    'price_per_area': {'amount_minor': 13000, 'currency': 'INR'},
  },
  'allowed_actions': own ? ['PUBLISH'] : ['INQUIRE', 'SCHEDULE_VISIT'],
  'media': <Object?>[],
  if (own) 'owner_id': 'owner-001',
  if (own) 'status': 'DRAFT',
  if (own) 'latitude': 13.1,
  if (own) 'longitude': 80.2,
};
Map<String, Object?> _inquiry({
  int revision = 1,
  String status = 'OPEN',
  List<String> actions = const ['ANSWERED', 'CLOSED'],
}) => {
  'id': 'inquiry-001',
  'listing_id': _homeId,
  'listing_title': 'Sunny garden home',
  'revision': revision,
  'message': 'Can we see ownership papers?',
  'status': status,
  'allowed_actions': actions,
};
Map<String, Object?> _valuation({bool available = true}) {
  final now = DateTime.now().toUtc();
  return {
    'availability': available ? 'AVAILABLE' : 'UNAVAILABLE',
    'source': 'MARKET_PROVIDER',
    if (available) ...{
      'version': 'market-evidence-v2',
      'amount': {'amount_minor': 12000000, 'currency': 'INR'},
      'lower_bound': {'amount_minor': 10000000, 'currency': 'INR'},
      'upper_bound': {'amount_minor': 14000000, 'currency': 'INR'},
      'as_of': now.toIso8601String(),
      'expires_at': now.add(const Duration(hours: 1)).toIso8601String(),
      'sample_count': 24,
      'confidence': 'MEDIUM',
    },
  };
}

void main() {
  testWidgets(
    'classified edit preserves existing masked contact when the replacement is blank',
    (tester) async {
      final remote = _OwnerRemote();
      final controller = Phase5Controller(remote: remote);
      final listing = ClassifiedListing.fromJson({
        'id': 'ad-001',
        'revision': 4,
        'owner_id': 'owner-001',
        'category': 'FURNITURE',
        'title': 'Garden dining table',
        'description': 'A cared for wooden dining table',
        'price': {'amount_minor': 150000, 'currency': 'INR'},
        'locality': 'Adyar',
        'status': 'PENDING_REVIEW',
        'plan': 'STANDARD',
        'contact_masked': '******3210',
        'whatsapp_enabled': true,
        'expires_at': '2027-01-01T00:00:00Z',
        'report_count': 3,
        'allowed_actions': ['EDIT', 'WITHDRAW'],
        'media_asset_ids': ['photo-asset-001'],
      });
      await tester.pumpWidget(
        MaterialApp(
          home: ClassifiedPostingWizard(
            controller: controller,
            listing: listing,
          ),
        ),
      );
      for (var index = 0; index < 3; index++) {
        final next = find.byKey(ValueKey('classified-next-$index'));
        await tester.ensureVisible(next);
        await tester.tap(next);
        await tester.pumpAndSettle();
      }
      expect(
        find.text('Leave blank to keep your current masked contact.'),
        findsOneWidget,
      );
      final submit = find.byKey(const ValueKey('submit-classified'));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(remote.savedAd!['contact'], isEmpty);
      expect(remote.savedAd!['media_asset_ids'], ['photo-asset-001']);
      expect(remote.savedAd!.containsKey('status'), isFalse);
      expect(remote.savedAd!.containsKey('report_count'), isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
  test(
    'owner edit and withdrawal commands bind revision, exact facts, and stable ambiguous retry key',
    () async {
      final transport = _Transport([
        _home(own: true),
        {
          ..._home(own: true),
          'status': 'CLOSED',
          'revision': 2,
          'allowed_actions': <String>[],
        },
      ]);
      final api = Phase5Api(_client(transport));
      final listing = HomeListing.fromJson(_home(own: true));
      await api.editHome(listing, const {
        'title': 'Corrected property',
      }, 'owner-edit-wire-key01');
      await api.withdrawHome(listing, 'owner-withdraw-wire01');
      expect(
        transport.requests.first.url.path,
        '/v1/homes/listings/$_homeId/edit',
      );
      expect(transport.requests.first.headers['If-Match'], '"1"');
      expect(jsonDecode(utf8.decode(transport.requests.last.body!)), isEmpty);
      expect(
        transport.requests.last.headers['Idempotency-Key'],
        'owner-withdraw-wire01',
      );
      final remote = _OwnerRemote()..failSave = true;
      final controller = Phase5Controller(remote: remote);
      await controller.loadMarketplace();
      expect(
        await controller.saveOwnedHome(remote.home, const {
          'title': 'Corrected property',
        }),
        isFalse,
      );
      remote.failSave = false;
      expect(
        await controller.saveOwnedHome(remote.home, const {
          'title': 'Corrected property',
        }),
        isTrue,
      );
      expect(remote.commandKeys[0], remote.commandKeys[1]);
      controller.dispose();
    },
  );
  testWidgets(
    'owner can correct a recovered draft and withdraw from the actual workspace',
    (tester) async {
      final remote = _OwnerRemote();
      final controller = Phase5Controller(remote: remote);
      await controller.load();
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerCommunityHubScreen(
            controller: controller,
            initialTab: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('marketplace-my-listings-homes')),
      );
      await tester.pumpAndSettle();
      final edit = find.byKey(const ValueKey('edit-owned-home-$_homeId'));
      await tester.ensureVisible(edit);
      await tester.tap(edit);
      await tester.pumpAndSettle();
      expect(find.text('Edit home'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('home-title')),
        'Corrected garden property',
      );
      final submit = find.byKey(const ValueKey('submit-home'));
      await tester.scrollUntilVisible(
        submit,
        400,
        scrollable: find
            .descendant(
              of: find.byType(HomeListingForm),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(remote.savedInput!['title'], 'Corrected garden property');
      expect(remote.savedInput!['latitude'], 13.1);
      final withdraw = find.byKey(
        const ValueKey('withdraw-owned-home-$_homeId'),
      );
      await tester.ensureVisible(withdraw);
      await tester.tap(withdraw);
      await tester.pumpAndSettle();
      expect(remote.withdrawals, 0);
      await tester.tap(find.widgetWithText(FilledButton, 'Withdraw'));
      await tester.pumpAndSettle();
      expect(remote.withdrawals, 1);
      expect(find.textContaining('CLOSED'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('withdraw-owned-home-$_homeId')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
  test(
    'market valuation requires fresh, scoped evidence and omits unavailable money',
    () {
      final unavailable = HomeEstimate.fromJson(_valuation(available: false));
      expect(unavailable.available, isFalse);
      expect(unavailable.amount, isNull);
      expect(unavailable.pricePerArea, isNull);
      final valid = _valuation();
      expect(HomeEstimate.fromJson(valid).available, isTrue);
      expect(
        HomeEstimate.fromJson({...valid, 'sample_count': 1}).available,
        isFalse,
      );
      expect(
        HomeEstimate.fromJson({
          ...valid,
          'source': 'SYNTHETIC_FIXTURE',
        }).available,
        isFalse,
      );
      expect(
        HomeEstimate.fromJson({
          ...valid,
          'expires_at': DateTime.now()
              .toUtc()
              .subtract(const Duration(seconds: 1))
              .toIso8601String(),
        }).available,
        isFalse,
      );
      expect(
        HomeEstimate.fromJson({
          ...valid,
          'upper_bound': {'amount_minor': 1, 'currency': 'NGN'},
        }).available,
        isFalse,
      );
    },
  );
  test(
    'valuation uses the existing listing estimate route without a client amount',
    () async {
      final transport = _Transport([_valuation()]);
      final estimate = await Phase5Api(
        _client(transport),
      ).homeEstimate(_homeId);
      expect(estimate.available, isTrue);
      expect(estimate.amount!.amountMinor, 12000000);
      expect(
        transport.requests.single.url.path,
        '/v1/homes/listings/$_homeId/valuation',
      );
      expect(transport.requests.single.body, isNull);
    },
  );
  testWidgets(
    'unavailable market estimate can load provider evidence independently of asking price',
    (tester) async {
      final remote = _ValuationRemote();
      final controller = Phase5Controller(remote: remote);
      await controller.load();
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerCommunityHubScreen(
            controller: controller,
            initialTab: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Market estimate unavailable'), findsOneWidget);
      expect(find.textContaining('210000'), findsNothing);
      await tester.tap(find.text('Sunny garden home').first);
      await tester.pumpAndSettle();
      final request = find.byKey(
        const ValueKey('request-home-market-estimate'),
      );
      await tester.ensureVisible(request);
      await tester.tap(request);
      await tester.pumpAndSettle();
      expect(remote.lookups, 1);
      expect(find.textContaining('24 comparable records'), findsOneWidget);
      expect(find.textContaining('medium confidence'), findsOneWidget);
      expect(find.text('Refresh market estimate'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
  test(
    'pending hosted purchase cannot activate a plan and a verified purchase uses a stable activation key',
    () async {
      final remote = _HostedRemote();
      final controller = Phase5Controller(remote: remote);
      final pending = await controller.currentHostedSession(
        kind: 'HOME',
        listingId: _homeId,
        plan: 'FEATURED',
      );
      expect(pending!.canContinue, isTrue);
      expect(pending.verified, isFalse);
      await expectLater(
        controller.applyHostedPlan(pending, 'HOME', _homeId, 'FEATURED'),
        throwsStateError,
      );
      expect(remote.applies, 0);
      remote.captured = true;
      final verified = await controller.refreshHostedSession(pending);
      remote.failApply = true;
      await expectLater(
        controller.applyHostedPlan(verified, 'HOME', _homeId, 'FEATURED'),
        throwsA(isA<ApiTransportFailure>()),
      );
      remote.failApply = false;
      await controller.applyHostedPlan(verified, 'HOME', _homeId, 'FEATURED');
      expect(remote.activationKeys[0], remote.activationKeys[1]);
      controller.dispose();
    },
  );
  test(
    'hosted checkout request never accepts a client price or treats browser return as payment',
    () async {
      final expiry = DateTime.now()
          .toUtc()
          .add(const Duration(minutes: 10))
          .toIso8601String();
      final transport = _Transport([
        {
          'id': 'session-001',
          'status': 'PENDING',
          'continue_url': 'https://checkout.example/pay',
          'expires_at': expiry,
          'price': {'amount_minor': 49900, 'currency': 'INR'},
        },
      ]);
      final api = Phase5Api(_client(transport));
      final session = await api.startPlanPurchase(
        'HOME',
        _homeId,
        'FEATURED',
        'plan-checkout-stable-key',
      );
      expect(session.verified, isFalse);
      expect(session.price!.amountMinor, 49900);
      expect(jsonDecode(utf8.decode(transport.requests.single.body!)), {
        'listing_kind': 'HOME',
        'listing_id': _homeId,
        'plan': 'FEATURED',
      });
      expect(
        () => HostedMarketplaceSession.fromJson({
          'id': 'bad',
          'status': 'PENDING',
          'continue_url': 'http://unsafe.example/pay',
          'expires_at': expiry,
        }),
        throwsFormatException,
      );
    },
  );
  testWidgets(
    'returning from owner verification refreshes the provider and never infers verification from lifecycle',
    (tester) async {
      final remote = _HostedRemote();
      final controller = Phase5Controller(remote: remote);
      await controller.load();
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerCommunityHubScreen(
            controller: controller,
            initialTab: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('marketplace-my-listings-homes')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('marketplace-verify-owner')));
      await tester.pumpAndSettle();
      expect(find.text('Status: PENDING'), findsOneWidget);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(remote.ownerReads, 1);
      expect(find.text('Status: PENDING'), findsOneWidget);
      expect(find.text('Owner identity verified'), findsNothing);
      remote.ownerVerified = true;
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(remote.ownerReads, 2);
      expect(find.text('Owner identity verified'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  test(
    'public listing DTOs decode without exposing owner or invented precise location',
    () {
      final home = HomeListing.fromJson(_home());
      expect(home.ownerId, isEmpty);
      expect(home.status, 'ACTIVE');
      expect(home.media, isEmpty);
      final unavailable = HomeListing.fromJson({
        ..._home(),
        'estimate': null,
        'valuation': _valuation(available: false),
      });
      expect(unavailable.estimate.availability, 'UNAVAILABLE');
      expect(unavailable.estimate.amount, isNull);
      final listing = ClassifiedListing.fromJson({
        'id': 'ad-001',
        'revision': 1,
        'category': 'FURNITURE',
        'title': 'Wooden desk',
        'description': 'A cared-for desk',
        'price': {'amount_minor': 10000, 'currency': 'INR'},
        'locality': 'Adyar',
        'plan': 'STANDARD',
        'contact_masked': '******1234',
        'whatsapp_enabled': true,
        'expires_at': '2027-01-01T10:00:00Z',
        'allowed_actions': ['REVEAL_CONTACT'],
        'media': <Object?>[],
      });
      expect(listing.ownerId, isEmpty);
      expect(listing.status, 'PUBLISHED');
      expect(listing.reportCount, 0);
    },
  );
  test(
    'real contact disclosure and owned pages use actual wire DTO and cursor',
    () async {
      final transport = _Transport([
        {
          'items': [_home(own: true)],
          'next_cursor': 'next-page',
        },
        {'items': <Object?>[]},
        {'listing_id': 'ad-001', 'contact': '+919876543210'},
      ]);
      final api = Phase5Api(_client(transport));
      final owned = await api.ownedHomes();
      expect(owned.single.status, 'DRAFT');
      expect(transport.requests[1].url.queryParameters['cursor'], 'next-page');
      expect(transport.requests.first.url.path, '/v1/homes/owned');
      final contact = await api.revealContact('ad-001', 'PHONE');
      expect(contact.contact, '+919876543210');
      expect(contact.listingId, 'ad-001');
      expect(jsonDecode(utf8.decode(transport.requests.last.body!)), {
        'channel': 'PHONE',
        'consent': true,
      });
    },
  );
  test('activity commands preserve explicit key and source revision', () async {
    final transport = _Transport([
      _inquiry(revision: 2, status: 'ANSWERED', actions: ['CLOSED']),
    ]);
    final api = Phase5Api(_client(transport));
    await api.transitionInquiry(
      HomeInquiry.fromJson(_inquiry()),
      'ANSWERED',
      idempotencyKey: 'owner-answer-command-001',
      response: 'Papers will be available',
    );
    final request = transport.requests.single;
    expect(request.url.path, '/v1/homes/inquiries/inquiry-001/transition');
    expect(request.headers['If-Match'], '"1"');
    expect(request.headers['Idempotency-Key'], 'owner-answer-command-001');
    expect(jsonDecode(utf8.decode(request.body!)), {
      'status': 'ANSWERED',
      'response': 'Papers will be available',
    });
  });
  test(
    'private listing image rejects another asset or unsafe resolve origin',
    () async {
      final expiry = DateTime.now()
          .toUtc()
          .add(const Duration(seconds: 45))
          .toIso8601String();
      final transport = _Transport([
        {
          'asset_id': 'other-asset',
          'url': 'https://private.example/image',
          'content_type': 'image/jpeg',
          'expires_at': expiry,
        },
      ]);
      final api = Phase5Api(_client(transport));
      const image = MarketplaceImage(
        assetId: 'asset-001',
        resolvePath: '/v1/homes/listings/home-001/media/asset-001:resolve',
        altText: 'Home',
      );
      await expectLater(api.resolveListingImage(image), throwsFormatException);
      await expectLater(
        api.resolveListingImage(
          const MarketplaceImage(
            assetId: 'asset-001',
            resolvePath: 'https://attacker.invalid/x',
            altText: 'Home',
          ),
        ),
        throwsFormatException,
      );
      expect(transport.requests, hasLength(1));
    },
  );
  test(
    'owner command ambiguous retry keeps key and invalid self actions submit nothing',
    () async {
      final remote = _Remote()..fail = true;
      final controller = Phase5Controller(remote: remote);
      await controller.loadMarketplace();
      final inquiry = controller.state.homeInquiries.single;
      await controller.transitionInquiry(
        inquiry,
        'ANSWERED',
        response: 'Papers available',
      );
      expect(controller.state.marketplaceError, isNotNull);
      remote.fail = false;
      await controller.transitionInquiry(
        inquiry,
        'ANSWERED',
        response: 'Papers available',
      );
      expect(remote.keys[0], remote.keys[1]);
      expect(controller.state.homeInquiries.single.status, 'ANSWERED');
      await controller.transitionInquiry(
        controller.state.homeInquiries.single,
        'ANSWERED',
        response: 'Cannot answer twice',
      );
      expect(remote.keys, hasLength(2));
      controller.dispose();
    },
  );
  test(
    'late marketplace response cannot overwrite a newer refresh or notify after dispose',
    () async {
      final remote = _Remote();
      final old = Completer<List<HomeListing>>();
      remote.pending = old;
      final controller = Phase5Controller(remote: remote);
      final first = controller.loadMarketplace();
      remote.pending = null;
      await controller.loadMarketplace();
      expect(controller.state.ownedHomes.single.title, 'Sunny garden home');
      controller.dispose();
      old.complete([]);
      await first;
    },
  );
  testWidgets(
    'owner workspace restores drafts and real inquiry actions at large text',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final remote = _Remote();
      final controller = Phase5Controller(remote: remote);
      await controller.load();
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerCommunityHubScreen(
            controller: controller,
            initialTab: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('marketplace-my-listings-homes')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Your saved drafts and published homes'),
        findsOneWidget,
      );
      expect(find.textContaining('DRAFT'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Activity').last);
      await tester.pumpAndSettle();
      expect(find.text('Reply to inquiry'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
}

ApiClient _client(_Transport transport) => ApiClient(
  baseUrl: Uri.parse('https://api.example.test'),
  transport: transport,
  authSession: const _Auth(),
  retryBudget: const ApiRetryBudget(maxAttempts: 1),
);

final class _Auth implements ApiAuthSession {
  const _Auth();
  @override
  Future<String?> accessToken() async => 'customer-token';
  @override
  Future<bool> refresh() async => false;
}

final class _Transport implements ApiTransport {
  _Transport(this.responses);
  final List<Object> responses;
  final requests = <TransportRequest>[];
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests.add(request);
    return TransportResponse(
      statusCode: 200,
      headers: const {'content-type': 'application/json'},
      body: Uint8List.fromList(utf8.encode(jsonEncode(responses.removeAt(0)))),
    );
  }
}

class _Remote implements Phase5Remote, MarketplaceRemote {
  bool fail = false;
  final keys = <String>[];
  Completer<List<HomeListing>>? pending;
  HomeInquiry inquiry = HomeInquiry.fromJson(_inquiry());
  @override
  Future<List<HomeListing>> ownedHomes() async => pending == null
      ? [HomeListing.fromJson(_home(own: true))]
      : await pending!.future;
  @override
  Future<List<ClassifiedListing>> ownedClassifieds() async => [];
  @override
  Future<List<HomeInquiry>> homeInquiries() async => [inquiry];
  @override
  Future<List<HomeVisit>> homeVisits() async => [];
  @override
  Future<HomeInquiry> transitionInquiry(
    HomeInquiry item,
    String status, {
    required String idempotencyKey,
    String response = '',
  }) async {
    keys.add(idempotencyKey);
    if (fail) {
      throw const ApiTransportFailure(correlationId: 'marketplace-timeout');
    }
    return inquiry = HomeInquiry.fromJson(
      _inquiry(revision: 2, status: 'ANSWERED', actions: ['CLOSED']),
    );
  }

  @override
  Future<List<SocialEphemeral>> ephemeral() async => [];
  @override
  Future<List<SocialConversation>> conversations() async => [];
  @override
  Future<List<HomeListing>> homes({
    String query = '',
    String locality = '',
    String propertyType = '',
    String purpose = '',
  }) async => [HomeListing.fromJson(_home())];
  @override
  Future<List<ClassifiedListing>> classifieds({
    String query = '',
    String category = '',
    String locality = '',
  }) async => [];
  @override
  Future<List<EmergencyAssistance>> emergencies() async => [];
  @override
  Future<void> setPresence(String state) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _OwnerRemote extends _Remote implements MarketplaceOwnerRemote {
  HomeListing home = HomeListing.fromJson({
    ..._home(own: true),
    'allowed_actions': ['EDIT', 'WITHDRAW', 'PUBLISH'],
  });
  bool failSave = false;
  final commandKeys = <String>[];
  Map<String, Object?>? savedInput;
  Map<String, Object?>? savedAd;
  int withdrawals = 0;
  @override
  Future<List<HomeListing>> ownedHomes() async => [home];
  @override
  Future<HomeListing> editHome(
    HomeListing listing,
    Map<String, Object?> input,
    String key,
  ) async {
    commandKeys.add(key);
    if (failSave) {
      throw const ApiTransportFailure(correlationId: 'owner-edit-timeout');
    }
    savedInput = input;
    return home = HomeListing.fromJson({
      ..._home(own: true),
      'title': input['title'],
      'revision': 2,
      'allowed_actions': ['EDIT', 'WITHDRAW', 'PUBLISH'],
    });
  }

  @override
  Future<HomeListing> withdrawHome(HomeListing listing, String key) async {
    withdrawals++;
    return home = HomeListing.fromJson({
      ..._home(own: true),
      'title': home.title,
      'revision': 3,
      'status': 'CLOSED',
      'allowed_actions': <String>[],
    });
  }

  @override
  Future<ClassifiedListing> editClassified(
    ClassifiedListing listing,
    Map<String, Object?> input,
    String key,
  ) async {
    savedAd = input;
    return listing;
  }

  @override
  Future<ClassifiedListing> withdrawClassified(
    ClassifiedListing listing,
    String key,
  ) async => throw UnimplementedError();
}

final class _ValuationRemote extends _Remote
    implements MarketplaceValuationRemote {
  int lookups = 0;
  @override
  Future<List<HomeListing>> homes({
    String query = '',
    String locality = '',
    String propertyType = '',
    String purpose = '',
  }) async => [
    HomeListing.fromJson({
      ..._home(),
      'estimate': _valuation(available: false),
    }),
  ];
  @override
  Future<HomeEstimate> homeEstimate(String id) async {
    lookups++;
    return HomeEstimate.fromJson(_valuation());
  }
}

final class _HostedRemote extends _Remote implements HostedMarketplaceRemote {
  bool captured = false, ownerVerified = false, failApply = false;
  int applies = 0, ownerReads = 0;
  final activationKeys = <String>[];
  HostedMarketplaceSession _session(bool verified) => HostedMarketplaceSession(
    id: 'session-001',
    status: verified ? 'VERIFIED' : 'PENDING',
    expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 10)),
    continueUrl: Uri.parse('https://checkout.example/pay'),
    verifiedUntil: verified
        ? DateTime.now().toUtc().add(const Duration(days: 1))
        : null,
    price: const Phase5Money(amountMinor: 49900, currency: 'INR'),
  );
  @override
  Future<HostedMarketplaceSession> currentOwnerVerification() async =>
      _session(ownerVerified);
  @override
  Future<HostedMarketplaceSession> startOwnerVerification(
    String legalName,
    String key,
  ) async => _session(false);
  @override
  Future<HostedMarketplaceSession> refreshOwnerVerification(String id) async {
    ownerReads++;
    return _session(ownerVerified);
  }

  @override
  Future<HostedMarketplaceSession> currentPlanPurchase(
    String kind,
    String id,
    String plan,
  ) async => _session(captured);
  @override
  Future<HostedMarketplaceSession> startPlanPurchase(
    String kind,
    String id,
    String plan,
    String key,
  ) async => _session(captured);
  @override
  Future<HostedMarketplaceSession> refreshPlanPurchase(String id) async =>
      _session(captured);
  @override
  Future<void> applyPurchasedPlan(
    String kind,
    String id,
    String plan,
    String key,
  ) async {
    applies++;
    activationKeys.add(key);
    if (failApply) {
      throw const ApiTransportFailure(correlationId: 'plan-activation-timeout');
    }
  }
}
